module Oxidized
  require 'net/ssh'
  require 'net/ssh/proxy/command'
  require 'resolv'
  require 'timeout'

  class SSHBase < Input
    class InvalidVariable < OxidizedError; end

    RESCUE_FAIL = {
      Net::SSH::Disconnect           => :debug,
      Net::SSH::ConnectionTimeout    => :debug,
      Net::SSH::AuthenticationFailed => :warn,
      Net::SSH::HostKeyError         => :warn,
      Net::SSH::UnsupportedKeyType   => :warn,
      InvalidVariable                => :warn
    }.freeze

    PROXY_USER = /\A[A-Za-z0-9._][A-Za-z0-9._-]*\z/
    # RFC 1123
    HOST_LABEL = /[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?/
    # Short hostname or FQDN, without trailing dot
    HOSTNAME   = /\A(?=.{1,253}\z)#{HOST_LABEL}(?:\.#{HOST_LABEL})*\z/

    def self.rescue_fail
      super.merge(RESCUE_FAIL)
    end

    def connect(node) # rubocop:disable Naming/PredicateMethod
      @node = node
      @node.model.cfg[config_name].each { |cb| instance_exec(&cb) }
      logger.debug "Connecting to #{@node.name}"
      @ssh = ssh_start
      connected?
    end

    # Tries the next credentials only when the previous ones are rejected
    def ssh_start
      credentials = @node.credentials
      order = credentials_order(credentials.size)
      order.each_with_index do |i, attempt|
        username, password = credentials[i]
        ssh = Net::SSH.start(@node.ip, username, make_ssh_opts(password))
        @node.auth_index = i
        logger.debug "#{@node.name}: logged in with user '#{username}' (#{i + 1}/#{credentials.size})" if i.positive?
        return ssh
      rescue Net::SSH::AuthenticationFailed
        raise if attempt == order.size - 1

        following = order[attempt + 1]
        logger.warn "#{@node.name}: authentication failed for user '#{username}', " \
                    "trying user '#{credentials[following][0]}' (#{following + 1}/#{credentials.size})"
      end
    end

    # A later login in the same run (e.g. SSH then SCP) starts with the
    # credentials that already logged in
    def credentials_order(size)
      order = (0...size).to_a
      index = @node.auth_index
      order.unshift(order.delete(index)) if index && order.include?(index)
      order
    end

    def connected?
      @ssh && (not @ssh.closed?)
    end

    def make_ssh_opts(password)
      ssh_opts = {
        number_of_password_prompts:      0,
        keepalive:                       vars(:ssh_no_keepalive) ? false : true,
        verify_host_key:                 must_secure? ? :always : :never,
        append_all_supported_algorithms: true,
        password:                        password,
        timeout:                         @node.timeout,
        port:                            (vars(:ssh_port) || 22).to_i,
        forward_agent:                   false
      }

      auth_methods = vars(:auth_methods) || %w[none publickey password]
      ssh_opts[:auth_methods] = auth_methods
      logger.debug "AUTH METHODS::#{auth_methods}"

      proxy = make_ssh_proxy_command(vars(:ssh_proxy), vars(:ssh_proxy_port), must_secure?)
      # net-ssh 8 raises ArgumentError on nil option values
      ssh_opts[:proxy]             = proxy                                      if proxy
      ssh_opts[:keys]              = [vars(:ssh_keys)].flatten                  if vars(:ssh_keys)
      ssh_opts[:kex]               = vars(:ssh_kex).split(/,\s*/)               if vars(:ssh_kex)
      ssh_opts[:encryption]        = vars(:ssh_encryption).split(/,\s*/)        if vars(:ssh_encryption)
      ssh_opts[:host_key]          = vars(:ssh_host_key).split(/,\s*/)          if vars(:ssh_host_key)
      ssh_opts[:hmac]              = vars(:ssh_hmac).split(/,\s*/)              if vars(:ssh_hmac)
      ssh_opts[:pubkey_algorithms] = vars(:ssh_pubkey_algorithms).split(/,\s*/) if vars(:ssh_pubkey_algorithms)
      if vars(:ssh_minimum_dh_bits)
        ssh_opts[:minimum_dh_bits] = integer_var(:ssh_minimum_dh_bits, vars(:ssh_minimum_dh_bits))
      end

      # Use our logger for Net::SSH
      ssh_logger = SemanticLogger[Net::SSH]
      config_debug = Oxidized.config.input.debug
      if config_debug == true ||
         (config_debug.is_a?(String) && config_debug.downcase.include?('library'))
        ssh_logger.level = :debug
      else
        ssh_logger.level = :fatal
      end
      ssh_opts[:logger] = ssh_logger

      ssh_opts
    end

    def must_secure?
      Oxidized.config.input[config_name].secure? == true
    end

    def make_ssh_proxy_command(proxy_host, proxy_port, secure)
      return nil unless !proxy_host.nil? && !proxy_host.empty?
      raise InvalidVariable, "invalid ssh_proxy: #{proxy_host.inspect}" unless valid_proxy_host?(proxy_host)

      proxy_command =  "ssh "
      proxy_command += "-o StrictHostKeyChecking=no " unless secure
      proxy_command += "-p #{integer_var(:ssh_proxy_port, proxy_port)} " if proxy_port
      # net-ssh substitutes %h, %p... in the command, % may be in an IPv6 zone ID
      proxy_command += "#{proxy_host.gsub('%', '%%')} -W [%h]:%p"
      Net::SSH::Proxy::Command.new(proxy_command)
    end

    # [user@]host, where host is a hostname, an IPv4 or an IPv6 address
    def valid_proxy_host?(proxy_host)
      user, separator, host = proxy_host.rpartition('@')
      return false unless separator.empty? || user.match?(PROXY_USER)

      host.match?(HOSTNAME) ||
        host.match?(Resolv::IPv4::Regex) ||
        host.match?(Resolv::IPv6::Regex)
    end

    def integer_var(name, value)
      Integer(value.to_s, 10)
    rescue ArgumentError
      raise InvalidVariable, "invalid #{name}: #{value.inspect}"
    end

    def disconnect
      disconnect_cli
      Timeout.timeout(@node.timeout) do
        @ssh.close
      end
    rescue Errno::ECONNRESET, Net::SSH::Disconnect, IOError => e
      logger.debug 'The other side closed the connection while ' \
                   "disconnecting, raising #{e.class} with #{e.message}"
    rescue Timeout::Error
      logger.debug "#{@node.name} timed out while disconnecting"
    end

    # Methods to implement in subclasses
    def cmd(**_args)
      raise NotImplementedError, "Subclasses must implement cmd"
    end
  end
end
