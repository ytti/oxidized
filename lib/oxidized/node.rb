module Oxidized
  require 'resolv'
  require_relative 'node/stats'
  require_relative 'node/auth'
  class MethodNotFound < OxidizedError; end
  class ModelNotFound  < OxidizedError; end
  class InvalidCredentials < OxidizedError; end

  class Node
    include SemanticLogger::Loggable

    attr_reader :name, :ip, :model, :input, :output, :group, :auth, :prompt, :timeout, :vars, :last, :repo
    attr_accessor :running, :user, :email, :msg, :from, :stats, :retry, :err_type, :err_reason, :nexted, :auth_index
    alias running? running
    alias nexted? nexted

    # opt is a hash with the node parameters given in the source (:name, :group, :ip...)
    def initialize(opt)
      logger.debug 'resolving DNS for %s...' % opt[:name]
      # remove the prefix if an IP Address is provided with one as IPAddr converts it to a network address.
      ip_addr, = opt[:ip].to_s.split("/")
      logger.debug 'IPADDR %s' % ip_addr.to_s
      @name = opt[:name]
      @ip = IPAddr.new(ip_addr).to_s rescue nil
      @ip ||= Resolv.new.getaddress(@name) if Oxidized.config.resolve_dns?
      @ip ||= @name
      # Sources such as csv give "" for an empty group column
      @group = opt[:group] unless opt[:group].to_s.empty?
      @model = resolve_model opt
      @input = resolve_input opt
      @output = resolve_output opt
      @auth = resolve_auth opt
      @prompt = resolve_prompt opt
      @timeout = resolve_timeout opt
      @vars = opt[:vars] || {}
      @stats = Stats.new
      @retry = 0
      @repo = resolve_repo opt
      @err_type = nil
      @err_reason = nil
      @nexted = false
      @auth_index = nil

      # model instance needs to access node instance
      @model.node = self
    end

    def run
      # state of the previous run
      @auth_index = nil
      @err_type = nil
      @err_reason = nil
      status = :fail
      config = Oxidized::Model::Outputs.new
      input_sequence = @model.class.input_sequence(@input)

      input_sequence.each do |sequence|
        status = :fail
        sequence_config = nil
        sequence.each do |input|
          @model.input = input = input.new
          if (sequence_config = run_input(input))
            logger.debug "#{input.class.name} ran for #{name} successfully"
            status = :success
            break
          else
            logger.debug "#{input.class.name} failed for #{name}"
            status = :no_connection
          end
        end
        if status == :success
          config.merge! sequence_config
        else
          config = nil
          break
        end
      end

      @model.input = nil
      [status, config]
    end

    def run_input(input)
      rescue_fail = input.class.rescue_fail
      begin
        input.connect(self) && input.get
      rescue *rescue_fail.keys => err
        resc = ''
        unless (level = rescue_fail[err.class])
          resc  = err.class.ancestors.find { |e| rescue_fail.has_key?(e) }
          level = rescue_fail[resc]
          resc  = " (rescued #{resc})"
        end
        logger.send(level, '%s raised %s%s with msg "%s"' % [ip, err.class, resc, err.message])
        @err_type = err.class.to_s
        @err_reason = err.message.to_s
        false
      rescue StandardError => e
        # Send a message in debug mode in case we are not able to create a crashfile
        logger.error "#{ip} raised #{e.class} with msg #{e.message}, creating crashfile"
        unless Oxidized.config.crash.directory?
          logger.error "Cannot create crashfile for exception", e
          return false
        end

        crashdir  = File.expand_path(Oxidized.config.crash.directory)
        crashfile = Oxidized.config.crash.hostnames? ? name : ip.to_s
        FileUtils.mkdir_p(crashdir) unless File.directory?(crashdir)

        File.open File.join(crashdir, crashfile), 'w' do |fh|
          fh.puts Time.now.utc
          fh.puts e.message + ' [' + e.class.to_s + ']'
          fh.puts '-' * 50
          fh.puts e.backtrace
        end
        logger.error '%s raised %s with msg "%s", %s saved' % [ip, e.class, e.message, crashfile]
        @err_type = e.class.to_s
        @err_reason = e.message.to_s
        false
      end
    end

    def serialize
      h = {
        name:       @name,
        full_name:  @name,
        ip:         @ip,
        group:      @group,
        model:      @model.class.to_s,
        last:       nil,
        vars:       @vars,
        mtime:      @stats.mtime,
        # position of the credentials of the last SSH/SCP login of the last run
        auth_index: @auth_index
      }
      h[:full_name] = [@group, @name].join('/') if @group
      if @last
        h[:last] = {
          start:  @last.start,
          end:    @last.end,
          status: @last.status,
          time:   @last.time
        }
      end
      h
    end

    # Username and password of the credentials that logged in (auth_index),
    # the first ones before a login, e.g. for models that send the password
    # themselves (enable, sudo)
    def username
      @auth[:usernames][@auth_index || 0]
    end

    def password
      @auth[:passwords][@auth_index || 0]
    end

    # @return [Array] the [username, password] pairs, in the order they are tried
    def credentials
      @auth[:usernames].zip(@auth[:passwords])
    end

    # Replaces the configured credentials, e.g. with those of a command line
    # @param pairs [Array] [username, password] pairs, in the order to try them
    def credentials=(pairs)
      unless pairs.is_a?(Array) && pairs.all? { |pair| pair.is_a?(Array) && pair.size == 2 }
        raise InvalidCredentials, 'credentials must be a list of [username, password] pairs'
      end

      @auth = build_auth(*pairs.transpose)
      @auth_index = nil
    end

    JobStruct = Struct.new(:start, :end, :status, :time)
    def last=(job)
      if job
        @last = JobStruct.new(job.start, job.end, job.status, job.time)
      else
        @last = nil
      end
    end

    def reset
      @user = @email = @msg = @from = nil
      @retry = 0
    end

    def modified
      @stats.update_mtime
    end

    private

    def resolve_prompt(opt)
      opt[:prompt] || @model.prompt || Oxidized.config.prompt
    end

    def resolve_timeout(opt)
      resolve_key :timeout, opt, Oxidized.config.timeout
    end

    def resolve_auth(opt)
      # username and password are a string or a list, paired by position
      build_auth([resolve_key(:username, opt)].flatten, [resolve_key(:password, opt)].flatten)
    end

    def build_auth(usernames = [], passwords = [])
      unless usernames.size == passwords.size
        raise InvalidCredentials, "#{usernames.size} usernames and #{passwords.size} passwords cannot be paired"
      end
      raise InvalidCredentials, 'username and password are empty lists' if usernames.empty?

      Auth.new(self, usernames, passwords)
    end

    def resolve_input(opt)
      inputs = resolve_key :input, opt, Oxidized.config.input.default
      inputs.split(',').map do |input|
        input.strip!
        unless Oxidized.mgr.input[input]
          Oxidized.mgr.add_input(input) || raise(MethodNotFound, "#{input} not found for node #{ip}")
        end

        Oxidized.mgr.input[input]
      end
    end

    def resolve_output(opt)
      output = resolve_key :output, opt, Oxidized.config.output.default
      unless Oxidized.mgr.output[output]
        Oxidized.mgr.add_output(output) || raise(MethodNotFound,
                                                 "#{output} not found for node #{ip}")
      end

      Oxidized.mgr.output[output]
    end

    def resolve_model(opt)
      model = resolve_key :model, opt
      unless Oxidized.mgr.model[model]
        logger.debug "Loading model #{model.inspect}"
        Oxidized.mgr.add_model(model) || raise(ModelNotFound, "#{model} not found for node #{ip}")
      end
      Oxidized.mgr.model[model].new
    end

    def resolve_repo(opt)
      type = git_type opt
      return nil unless type

      remote_repo = Oxidized.config.output.send(type).repo
      if remote_repo.is_a?(::String)
        if Oxidized.config.output.send(type).single_repo? || @group.nil?
          remote_repo
        else
          File.join(File.dirname(remote_repo), @group + '.git')
        end
      else
        remote_repo[@group]
      end
    end

    def resolve_key(key, opt, global = nil)
      # resolve key: the priority is as follows:
      # node -> group specific model -> group -> model -> global passed -> global
      # where node has the highest priority (= if defined, overwrites other values)
      key_sym = key.to_sym
      key_str = key.to_s
      model_name = @model.class.name.to_s.downcase
      logger.debug "resolving node key '#{key}', with passed global value of '#{Redact.value(key, global)}' " \
                   "and node value '#{Redact.value(key, opt[key_sym])}'"

      # Node
      if opt[key_sym]
        value = opt[key_sym]
        logger.debug "setting node key '#{key}' to value '#{Redact.value(key, value)}' from node"

      # Group specific model
      elsif Oxidized.config.groups.has_key?(@group) &&
            Oxidized.config.groups[@group].models.has_key?(model_name) &&
            Oxidized.config.groups[@group].models[model_name].has_key?(key_str)
        value = Oxidized.config.groups[@group].models[model_name][key_str]
        logger.debug "setting node key '#{key}' to value '#{Redact.value(key, value)}' from model in group"

      # Group
      elsif Oxidized.config.groups.has_key?(@group) && Oxidized.config.groups[@group].has_key?(key_str)
        value = Oxidized.config.groups[@group][key_str]
        logger.debug "setting node key '#{key}' to value '#{Redact.value(key, value)}' from group"

      # Model
      elsif Oxidized.config.models.has_key?(model_name) && Oxidized.config.models[model_name].has_key?(key_str)
        value = Oxidized.config.models[model_name][key_str]
        logger.debug "setting node key '#{key}' to value '#{Redact.value(key, value)}' from model"

      # Global passed
      elsif global
        value = global
        logger.debug "setting node key '#{key}' to value '#{Redact.value(key, value)}' from passed global value"

      # Global
      elsif Oxidized.config.has_key?(key_str)
        value = Oxidized.config[key_str]
        logger.debug "setting node key '#{key}' to value '#{Redact.value(key, value)}' from global"
      end
      value
    end

    def git_type(opt)
      type = opt[:output] || Oxidized.config.output.default
      return nil unless type[0..2] == "git"

      type
    end
  end
end
