module Oxidized
  # Registry and loader for extensions such as oxidized-web.
  #
  # An extension gem registers its class on require, with the version of
  # Extensions::API it was written for:
  #   Oxidized::Extensions.register('oxidized-web', Oxidized::API::Web, api_version: 1)
  # The class is created with its configuration as a Hash
  # (klass.new(configuration)), then #run is called. Everything else goes
  # through Extensions::API.
  module Extensions
    include SemanticLogger::Loggable

    MIN_WEB_VERSION = '0.19.0'.freeze

    @registry = {}
    @loaded = []

    class << self
      # Raises OxidizedError when api_version is not supported, and logs a
      # warning when it is deprecated
      def register(name, klass, api_version:)
        check_api_version(name.to_s, api_version)
        @registry[name.to_s] = klass
      end

      # @return [Class, nil] the class registered under name
      def [](name)
        @registry[name.to_s]
      end

      # Loads and runs the extensions enabled in the configuration
      def load
        configurations.each do |name, configuration|
          require_extension name
          @loaded << run_extension(name, configuration)
        end
      end

      # For specs
      def reset
        @registry = {}
        @loaded = []
      end

      private

      def check_api_version(name, api_version)
        unless api_version.is_a?(Integer)
          raise OxidizedError, "extension #{name}: api_version must be an Integer, got #{api_version.inspect}"
        end

        if api_version > API::VERSION
          raise OxidizedError,
                "extension #{name} requires API version #{api_version}, Oxidized #{Oxidized::VERSION} " \
                "supports up to #{API::VERSION}: update Oxidized"
        elsif api_version < API::MIN_VERSION
          raise OxidizedError,
                "extension #{name} uses API version #{api_version}, which is no longer supported " \
                "(minimum: #{API::MIN_VERSION}): update #{name}"
        elsif api_version < API::MIN_RECOMMENDED_VERSION
          logger.warn(
            "extension #{name} uses API version #{api_version}, which is deprecated " \
            "(current: #{API::VERSION}): update #{name}"
          )
        end
      end

      def configurations
        configurations = {}
        extensions = Oxidized.config.extensions
        extensions&.each do |name, configuration|
          configurations[name.to_s] = configuration if configuration.is_a?(Asetus::ConfigStruct) && configuration.load?
        end

        rest_configuration_for(configurations) if Oxidized.config.has_key? 'rest'
        configurations
      end

      # The deprecated "rest" is only used when "extensions.oxidized-web" is
      # not loaded (the default configuration contains it with load: false)
      def rest_configuration_for(configurations)
        if configurations.has_key?('oxidized-web')
          logger.warn(
            'configuration: "rest" is deprecated and ignored, as ' \
            '"extensions.oxidized-web" is loaded. Remove "rest" from the configuration'
          )
        else
          logger.warn(
            'configuration: "rest" is deprecated. Migrate to ' \
            '"extensions.oxidized-web" and remove "rest" from the configuration'
          )
          configurations['oxidized-web'] = Oxidized.config.rest
        end
      end

      def require_extension(name)
        require name.tr('-', '/')
      rescue LoadError
        raise OxidizedError, extension_not_found(name)
      end

      def extension_not_found(name)
        if name == 'oxidized-web'
          'oxidized-web not found: install it or disable it by removing ' \
            '"rest" and "extensions.oxidized-web" from your configuration'
        else
          "extension #{name} not found: install it or disable it by " \
            "removing \"extensions.#{name}\" from your configuration"
        end
      end

      def run_extension(name, configuration)
        if (klass = self[name])
          extension = klass.new(configuration_hash(configuration))
        elsif name == 'oxidized-web'
          extension = legacy_web(configuration)
        else
          raise OxidizedError, "extension #{name} did not register itself with Oxidized::Extensions.register"
        end
        extension.run
        extension
      end

      # A deep copy, so that the extension cannot change Oxidized.config.
      # It runs once per extension at startup, so Marshal is fast enough.
      def configuration_hash(configuration)
        return rest_configuration(configuration) if configuration.is_a?(String)

        Marshal.load(Marshal.dump(configuration._asetus_to_hash))
      end

      # Deprecated "rest: 127.0.0.1:8888/prefix", parsed as oxidized-web <= 0.19.0 does
      def rest_configuration(rest)
        listen, url_prefix = rest.split('/', 2)
        addr, _, port = listen.rpartition(':')
        configuration = { 'load' => true, 'port' => port.to_i }
        # without address, oxidized-web uses its default
        configuration['listen'] = addr unless addr.empty?
        configuration['url_prefix'] = url_prefix if url_prefix
        configuration
      end

      # oxidized-web <= 0.19.0 does not register itself, needs Nodes and
      # Asetus::ConfigStruct (or the "rest" String) as configuration
      def legacy_web(configuration)
        logger.warn(
          'oxidized-web receives the internal node list, this is deprecated: ' \
          'update oxidized-web to a version using Oxidized::Extensions::API'
        )
        web = Oxidized::API::Web.new API.legacy_nodes, configuration
        check_web_version
        web
      end

      # WEB_VERSION is defined by oxidized/web/webapp, loaded by API::Web.new.
      # Extracted from check_web_version so that specs can stub it.
      def web_version
        Oxidized::API::WEB_VERSION if defined?(Oxidized::API::WEB_VERSION)
      end

      def check_web_version
        version = web_version
        return if version.nil? || Gem::Version.new(version) >= Gem::Version.new(MIN_WEB_VERSION)

        logger.warn(
          "oxidized-web #{version} is older than #{MIN_WEB_VERSION}: Please update oxidized-web"
        )
      end
    end
  end
end

require 'oxidized/extensions/api'
