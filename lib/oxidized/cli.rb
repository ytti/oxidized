require 'semantic_logger'
require_relative 'cli/support'

module Oxidized
  class CLI
    include SemanticLogger::Loggable
    include Support

    require 'slop'
    require 'oxidized'
    require 'English'

    def run
      check_pid
      Process.daemon if @opts[:daemonize]
      write_pid
      begin
        logger.info "Oxidized #{Oxidized::VERSION_FULL} starting, running as pid #{$PROCESS_ID}"
        check_ruby_version
        Oxidized.new
      rescue SourceLoadError => e
        logger.fatal e.message
        exit 1
      rescue StandardError => e
        crash e
        raise
      end
    end

    private

    def initialize
      _args, @opts = parse_opts

      asetus = Config.load(@opts)
      show_exhaustive_config(asetus) if @opts[:show_exhaustive_config]
      Oxidized::Logger.setup

      @pidfile = File.expand_path(Oxidized.config.pid)
    end

    def show_exhaustive_config(asetus)
      puts asetus.to_yaml asetus.cfg
      Kernel.exit
    end

    def check_ruby_version(version = RUBY_VERSION)
      return if Gem::Version.new(version) >= Gem::Version.new('3.2')

      logger.warn(
        "Ruby #{version} is deprecated, support for Ruby 3.0 and 3.1 " \
        'is planned to be removed in June 2028. Please upgrade to Ruby >= 3.2'
      )
    end

    def crash(error)
      logger.fatal "Oxidized crashed, crashfile written in #{Config::CRASH}"
      File.open Config::CRASH, 'w' do |file|
        file.puts '-' * 50
        file.puts Time.now.utc
        file.puts error.message + ' [' + error.class.to_s + ']'
        file.puts '-' * 50
        file.puts error.backtrace
        file.puts '-' * 50
      end
    end

    def parse_opts
      opts = Slop.parse do |opt|
        opt.on '-d', '--debug', 'turn on debugging'
        opt.on '--daemonize', 'Daemonize/fork the process'
        opt.on '--support', 'show support diagnostics and exit'
        opt.string '--home-dir', 'Oxidized home dir', default: nil
        opt.string '--config-file', 'Oxidized config file', default: nil
        opt.on '-h', '--help', 'show usage' do
          puts opt
          exit
        end
        opt.on '--show-exhaustive-config', 'output entire configuration, including defaults'
        opt.on '-v', '--version', 'show version' do
          puts Oxidized::VERSION_FULL
          Kernel.exit
        end
      end

      if opts[:support]
        show_support_details
        Kernel.exit
      end

      [opts.arguments, opts]
    end

    attr_reader :pidfile

    def pidfile?
      !!pidfile
    end

    def write_pid
      return unless pidfile?

      begin
        File.open(pidfile, ::File::CREAT | ::File::EXCL | ::File::WRONLY) { |f| f.write(Process.pid.to_s) }
        at_exit { FileUtils.rm_f(pidfile) }
      rescue Errno::EEXIST
        check_pid
        retry
      end
    end

    def check_pid
      return unless pidfile?

      case pid_status(pidfile)
      when :running, :not_owned
        puts "A server is already running. Check #{pidfile}"
        exit(1)
      when :dead
        File.delete(pidfile)
      end
    end

    def pid_status(pidfile)
      return :exited unless File.exist?(pidfile)

      pid = ::File.read(pidfile).to_i
      return :dead if pid.zero?

      Process.kill(0, pid)
      :running
    rescue Errno::ESRCH
      :dead
    rescue Errno::EPERM
      :not_owned
    end
  end
end
