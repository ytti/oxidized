module Oxidized
  class DebugYAML
    include SemanticLogger::Loggable

    def initialize(config_debug, node, input_name)
      return unless config_debug == true ||
                    (config_debug.is_a?(String) && config_debug.downcase.include?('yaml'))

      @log = File.open(logfile(node, input_name), 'w')

      @partial_line = false
      @pending_newline = false
      @first_line = true
      @commands_started = false

      @log.puts '---'
      @log.puts 'init_prompt: |-'
      @log.flush
    end

    # Separate method to ease unit tests
    def logfile(node, input_name)
      timestamp = Time.now.strftime('%Y%m%d-%H%M%S')
      file = Oxidized::Config::LOG + "/#{node&.ip}-#{input_name}-#{timestamp}.yaml"
      logger.debug "Writing YAML Simulation to #{file}"
      file
    end

    def send_data(data)
      return unless @log

      write_pending_newline
      @log.puts
      @log.puts 'commands:' unless @commands_started
      @log.puts "  - #{data.dump}: |-"
      @first_line = true
      @partial_line = false
      @commands_started = true
      @log.flush
    end

    def receive_data(data)
      return unless @log
      return if data.empty?

      lines = data.split("\n", -1)

      if @pending_newline
        @log.write "\n"
        @pending_newline = false
      end

      # A trailing newline is only written once we know if more data follows
      # (see #write_pending_newline), so drop the empty element after it
      if data.end_with?("\n")
        lines.pop
        @pending_newline = true
      end

      lines.each_with_index do |line, idx|
        is_last = idx == lines.length - 1
        # Escape line and strip surrounding double quotes
        line = line.dump[1..-2]
        if @first_line
          # Make sure the leading space of the first line (if present)
          # is coded with \0x20 or YAML block scalars won't work
          line.sub!(/^ /, '\x20')
          @first_line = false
        end

        # Make sure trailing white spaces are coded with \0x20
        line.gsub!(/ $/, '\x20')

        output = @partial_line ? line : ('      ' + line)
        @partial_line = false

        @log.write output
        @log.write "\n" unless is_last
      end

      @partial_line = !@pending_newline

      @log.flush
    end

    def close
      return unless @log

      write_pending_newline
      @log.close
    end

    private

    # The block scalar (|-) strips a trailing newline, so we code it as \n
    # at the end of the last line
    def write_pending_newline
      return unless @pending_newline

      @log.write '\n'
      @pending_newline = false
    end
  end
end
