require_relative 'spec_helper'
require 'oxidized/web'

describe Oxidized::Extensions do
  before do
    Oxidized.asetus = Asetus.new
    Oxidized::Extensions.reset
    @nodes = Oxidized::Nodes.new(nodes: [])
    Oxidized::Extensions::API.attach @nodes
  end

  after do
    Oxidized::Extensions.reset
    Oxidized::Extensions::API.reset
  end

  def configure_extensions(extensions)
    Oxidized.config.extensions = Asetus::ConfigStruct.new(extensions)
  end

  describe '.register and .[]' do
    let(:api) { Oxidized::Extensions::API }

    it 'returns the registered class' do
      klass = Class.new
      Oxidized::Extensions.register('my-extension', klass, api_version: api::VERSION)
      _(Oxidized::Extensions['my-extension']).must_equal klass
    end

    it 'returns nil for an unknown extension' do
      _(Oxidized::Extensions['unknown']).must_be_nil
    end

    it 'requires api_version' do
      _(-> { Oxidized::Extensions.register('my-extension', Class.new) }).must_raise ArgumentError
      _(Oxidized::Extensions['my-extension']).must_be_nil
    end

    it 'rejects an api_version that is not an Integer' do
      err = _(-> { Oxidized::Extensions.register('my-extension', Class.new, api_version: '1') })
            .must_raise Oxidized::OxidizedError
      _(err.message).must_match(/api_version must be an Integer/)
      _(Oxidized::Extensions['my-extension']).must_be_nil
    end

    it 'rejects an api_version newer than supported' do
      err = _(-> { Oxidized::Extensions.register('my-extension', Class.new, api_version: api::VERSION + 1) })
            .must_raise Oxidized::OxidizedError
      _(err.message).must_match(/requires API version #{api::VERSION + 1}.*update Oxidized/)
      _(Oxidized::Extensions['my-extension']).must_be_nil
    end

    describe 'with deprecated and unsupported API versions' do
      # Simulates a future Oxidized supporting the API versions 2 to 4, 2 being deprecated
      before do
        @saved_versions = { VERSION: 4, MIN_VERSION: 2, MIN_RECOMMENDED_VERSION: 3 }.to_h do |const, value|
          [const, replace_api_const(const, value)]
        end
      end

      after do
        @saved_versions.each { |const, value| replace_api_const(const, value) }
      end

      def replace_api_const(const, value)
        old = api.send(:remove_const, const)
        api.const_set(const, value)
        old
      end

      it 'rejects an api_version that is no longer supported' do
        err = _(-> { Oxidized::Extensions.register('my-extension', Class.new, api_version: 1) })
              .must_raise Oxidized::OxidizedError
        _(err.message).must_match(/API version 1, which is no longer supported \(minimum: 2\): update my-extension/)
        _(Oxidized::Extensions['my-extension']).must_be_nil
      end

      it 'warns about a deprecated api_version and registers the extension' do
        klass = Class.new
        Oxidized::Extensions.logger.expects(:warn)
                            .with(regexp_matches(/API version 2, which is deprecated \(current: 4\)/))
        Oxidized::Extensions.register('my-extension', klass, api_version: 2)
        _(Oxidized::Extensions['my-extension']).must_equal klass
      end

      it 'does not warn about a supported api_version older than the current one' do
        Oxidized::Extensions.logger.expects(:warn).never
        Oxidized::Extensions.register('my-extension', Class.new, api_version: 3)
      end
    end
  end

  describe '.load' do
    it 'loads nothing when extensions are not configured' do
      Oxidized::Extensions.expects(:require).never
      Oxidized::Extensions.load
    end

    it 'loads nothing when extensions is nil' do
      Oxidized.config.extensions = nil
      Oxidized::Extensions.expects(:require).never
      Oxidized::Extensions.load
    end

    it 'does not load an extension without configuration' do
      configure_extensions('oxidized-web' => nil)
      Oxidized::Extensions.expects(:require).never
      Oxidized::Extensions.load
    end

    it 'does not load an extension when load = false' do
      configure_extensions('oxidized-web' => { 'load' => false })
      Oxidized::Extensions.expects(:require).never
      Oxidized::Extensions.load
    end

    def expect_registered(name, path)
      extension = mock('extension')
      extension.expects(:run)
      klass = mock('extension class')
      received = nil
      klass.expects(:new).with { |configuration| received = configuration }.returns(extension)
      # The gem registers its class on require
      Oxidized::Extensions.register(name, klass, api_version: Oxidized::Extensions::API::VERSION)
      Oxidized::Extensions.expects(:require).with(path)
      -> { received }
    end

    it 'runs a registered extension with its configuration only, as a Hash' do
      configure_extensions(
        'my-extension' => { 'load' => true, 'port' => 1234, 'vhosts' => ['web'], 'nested' => { 'key' => 'value' } }
      )
      received = expect_registered('my-extension', 'my/extension')

      Oxidized::Extensions.load

      _(received.call).must_equal(
        { 'load' => true, 'port' => 1234, 'vhosts' => ['web'], 'nested' => { 'key' => 'value' } }
      )
    end

    it 'passes a copy of the configuration' do
      configure_extensions('my-extension' => { 'load' => true, 'vhosts' => ['web'] })
      received = expect_registered('my-extension', 'my/extension')

      Oxidized::Extensions.load
      received.call['vhosts'] << 'changed'

      _(Oxidized.config.extensions['my-extension'].vhosts).must_equal ['web']
    end

    describe 'registered oxidized-web with the deprecated "rest" configuration' do
      before do
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/"rest" is deprecated/))
        @received = expect_registered('oxidized-web', 'oxidized/web')
      end

      it 'converts address, port and url prefix to a Hash' do
        Oxidized.config.rest = '127.0.0.1:8888/oxidized'
        Oxidized::Extensions.load

        _(@received.call).must_equal(
          { 'load' => true, 'listen' => '127.0.0.1', 'port' => 8888, 'url_prefix' => 'oxidized' }
        )
      end

      it 'converts an IPv6 address without url prefix' do
        Oxidized.config.rest = '[::1]:8888'
        Oxidized::Extensions.load

        _(@received.call).must_equal({ 'load' => true, 'listen' => '[::1]', 'port' => 8888 })
      end

      it 'converts a port without address' do
        Oxidized.config.rest = '8888'
        Oxidized::Extensions.load

        _(@received.call).must_equal({ 'load' => true, 'listen' => '', 'port' => 8888 })
      end
    end

    describe '"extensions.oxidized-web" and the deprecated "rest"' do
      before do
        Oxidized.config.rest = '127.0.0.1:8888'
      end

      it 'uses "extensions.oxidized-web" when it is loaded' do
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/"rest" is deprecated and ignored/))
        configure_extensions('oxidized-web' => { 'load' => true, 'port' => 9999 })
        received = expect_registered('oxidized-web', 'oxidized/web')

        Oxidized::Extensions.load

        _(received.call).must_equal({ 'load' => true, 'port' => 9999 })
      end

      it 'uses "rest" when "extensions.oxidized-web" has load = false' do
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/"rest" is deprecated. Migrate/))
        configure_extensions('oxidized-web' => { 'load' => false })
        received = expect_registered('oxidized-web', 'oxidized/web')

        Oxidized::Extensions.load

        _(received.call).must_equal({ 'load' => true, 'listen' => '127.0.0.1', 'port' => 8888 })
      end
    end

    it 'raises when the extension is not installed' do
      configure_extensions('my-extension' => { 'load' => true })
      Oxidized::Extensions.expects(:require).with('my/extension').raises(LoadError)

      err = _(-> { Oxidized::Extensions.load }).must_raise Oxidized::OxidizedError
      _(err.message).must_match(/^extension my-extension not found/)
    end

    it 'raises when oxidized-web is not installed' do
      configure_extensions('oxidized-web' => { 'load' => true })
      Oxidized::Extensions.expects(:require).with('oxidized/web').raises(LoadError)

      err = _(-> { Oxidized::Extensions.load }).must_raise Oxidized::OxidizedError
      _(err.message).must_match(/^oxidized-web not found/)
    end

    it 'raises when the extension does not register itself' do
      configure_extensions('my-extension' => { 'load' => true })
      Oxidized::Extensions.expects(:require).with('my/extension')

      err = _(-> { Oxidized::Extensions.load }).must_raise Oxidized::OxidizedError
      _(err.message).must_match(/did not register itself/)
    end

    describe 'oxidized-web without registration (legacy)' do
      before do
        Oxidized::Extensions.expects(:require).with('oxidized/web')
        @web = mock('Oxidized::API::Web')
        @web.expects(:run)
        Oxidized::Extensions.stubs(:web_version).returns('0.19.0')
      end

      it 'passes the nodes and warns about the deprecation' do
        configure_extensions('oxidized-web' => { 'load' => true })
        Oxidized::API::Web.expects(:new).with(@nodes, instance_of(Asetus::ConfigStruct)).returns(@web)
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/update oxidized-web to a version using/))

        Oxidized::Extensions.load
      end

      it 'uses the deprecated "rest" configuration' do
        Oxidized.config.rest = '127.0.0.1:8888'
        Oxidized::API::Web.expects(:new).with(@nodes, '127.0.0.1:8888').returns(@web)
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/"rest" is deprecated/))
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/update oxidized-web/))

        Oxidized::Extensions.load
      end
    end

    describe 'oxidized-web version check' do
      before do
        configure_extensions('oxidized-web' => { 'load' => true })
        Oxidized::Extensions.expects(:require).with('oxidized/web')
        web = mock('Oxidized::API::Web')
        web.expects(:run)
        Oxidized::API::Web.expects(:new).returns(web)
        Oxidized::Extensions.logger.stubs(:warn).with(regexp_matches(/update oxidized-web to a version using/))
      end

      it 'warns when oxidized-web is older than the minimum version' do
        Oxidized::Extensions.stubs(:web_version).returns('0.18.0')
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/oxidized-web 0\.18\.0 is older than 0\.19\.0/))

        Oxidized::Extensions.load
      end

      it 'does not warn when oxidized-web is recent enough' do
        Oxidized::Extensions.stubs(:web_version).returns('0.19.0')
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/is older than/)).never

        Oxidized::Extensions.load
      end

      it 'does not warn when the oxidized-web version is unknown' do
        Oxidized::Extensions.stubs(:web_version).returns(nil)
        Oxidized::Extensions.logger.expects(:warn).with(regexp_matches(/is older than/)).never

        Oxidized::Extensions.load
      end
    end
  end
end
