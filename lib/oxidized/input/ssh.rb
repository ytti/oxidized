require 'timeout'
require_relative 'sshbase'
require_relative 'debugyaml'
require_relative 'debugtext'

module Oxidized
  class SSH < SSHBase
    class NoShell < OxidizedError; end

    RESCUE_FAIL = {
      RuntimeError => :warn
    }.freeze

    # How far to go back in the output already searched, for matches that span
    # several lines or reads
    SEARCH_OVERLAP = 4096

    def self.rescue_fail
      super.merge(RESCUE_FAIL)
    end

    def connect(node) # rubocop:disable Naming/PredicateMethod
      @node        = node
      @output      = String.new(encoding: Encoding::BINARY)
      @pty_options = { term: "vt100" }
      @node.model.cfg['ssh'].each { |cb| instance_exec(&cb) }

      @yaml_debug = DebugYAML.new(Oxidized.config.input.debug, @node, config_name)
      @text_debug = DebugText.new(Oxidized.config.input.debug, @node, config_name)

      logger.debug "Connecting to #{@node.name}"
      @ssh = Net::SSH.start(@node.ip, @node.auth[:username], make_ssh_opts)
      unless @exec
        shell_open @ssh
        begin
          login
        rescue Timeout::Error
          raise PromptUndetect, [@output, 'not matching configured prompt', @node.prompt].join(' ')
        end
      end
      connected?
    end

    def cmd(cmd, expect = node.prompt)
      unless cmd.is_a?(String)
        logger.error "cmd must be a String (#{cmd.class}): #{cmd.inspect} @ #{node.name}"
        raise ArgumentError, "cmd must be a String"
      end
      logger.debug "Sending '#{cmd.dump}' @ #{node.name} with expect: #{expect.inspect}"
      cmd_output = if @exec
                     @yaml_debug&.send_data(cmd)
                     @text_debug&.send_data(cmd)
                     @ssh.exec! cmd
                   else
                     cmd_shell(cmd, expect).gsub("\r\n", "\n")
                   end

      # only logging @exec as cmd_shell is handled in the ssh loop
      @yaml_debug&.receive_data(cmd_output) if @exec
      @text_debug&.receive_data(cmd_output) if @exec

      # Make sure we return a String
      cmd_output.to_s
    end

    def send(data)
      @yaml_debug&.send_data(data)
      @text_debug&.send_data(data)
      @ses.send_data data
    end

    attr_reader :output

    def pty_options(hash)
      @pty_options = @pty_options.merge hash
    end

    private

    # We need a specific disconnect for SSH in shell mode, see issue #3725
    def disconnect
      disconnect_cli
      # if disconnect does not disconnect us, give up after timeout
      Timeout.timeout(@node.timeout) { @ssh.loop }
    rescue Errno::ECONNRESET, Net::SSH::Disconnect, IOError => e
      logger.debug 'The other side closed the connection while ' \
                   "disconnecting, raising #{e.class} with #{e.message}"
    rescue Timeout::Error
      logger.debug "#{@node.name} timed out while disconnecting"
    ensure
      @yaml_debug&.close
      @text_debug&.close
      (@ssh.close rescue true) unless @ssh.closed? # rubocop:disable Style/RedundantParentheses
    end

    def shell_open(ssh)
      @ses = ssh.open_channel do |ch|
        ch.on_data do |_ch, data|
          @yaml_debug&.receive_data(data)
          @text_debug&.receive_data(data)
          # A new object means that an expect has changed the output
          start = @output.equal?(@searched_output) ? search_start(@output.bytesize) : 0
          @searched_output = @output
          @output = @node.model.expects(@output << data, start)
        end
        ch.request_pty(@pty_options) do |_ch, success_pty|
          raise NoShell, "Can't get PTY" unless success_pty

          ch.send_channel_request 'shell' do |_ch, success_shell|
            raise NoShell, "Can't get shell" unless success_shell
          end
        end
      end
    end

    def exec(state = nil)
      return nil if vars(:ssh_no_exec)

      state.nil? ? @exec : (@exec = state)
    end

    def cmd_shell(cmd, expect_re)
      @output = String.new(encoding: Encoding::BINARY)

      @yaml_debug&.send_data(cmd + newline)
      @text_debug&.send_data(cmd + newline)
      @ses.send_data cmd + newline
      @ses.process
      expect expect_re if expect_re
      @output
    end

    def expect(*regexps)
      regexps = [regexps].flatten
      logger.debug "Expecting #{regexps.inspect} at #{node.name}"
      searched = nil
      searched_size = 0
      Timeout.timeout(@node.timeout) do
        @ssh.loop(0.1) do
          sleep 0.1 unless receiving?
          start = @output.equal?(searched) ? search_start(searched_size) : 0
          searched = @output
          searched_size = @output.bytesize
          match = regexps.find { |regexp| @output.match?(regexp, start) }
          return match if match

          true
        end
      end
    end

    # An incomplete SSH packet in the buffer means that more data is on its way
    def receiving?
      @ssh.transport.socket.available.positive?
    end

    # Start of the line to search from when the first size bytes were searched
    def search_start(size)
      return 0 if size <= SEARCH_OVERLAP

      (@output.rindex("\n", size - SEARCH_OVERLAP) || -1) + 1
    end
  end
end
