require_relative 'spec_helper'
require 'oxidized/config'

describe 'Oxidized::Config' do
  describe '#load' do
    it 'raises Oxidized::NoConfig when no config file is provided' do
      Asetus.any_instance.expects(:load)
      Asetus.any_instance.expects(:create).returns(true)

      err = _(-> { Oxidized::Config.load }).must_raise Oxidized::NoConfig
      # We cannot test if the environment variable OXIDIZED_HOME is properly used.
      # Oxidized::Config uses OXIDIZED_HOME at loading (require 'oxidized/config'),
      # so we have no chance to manipulate it within this test (oxidized/config can
      # have already been required in another test)
      _(err.message).must_match(/^edit .*\/config$/)
    end
  end

  describe 'loading the configuration on first use' do
    before do
      @asetus = Oxidized.asetus if Oxidized.config_loaded?
      Oxidized.remove_class_variable(:@@asetus) if Oxidized.config_loaded?
    end

    after do
      Oxidized.remove_class_variable(:@@asetus) if Oxidized.config_loaded?
      Oxidized.asetus = @asetus if @asetus
    end

    it 'is not loaded until it is used' do
      _(Oxidized.config_loaded?).must_equal false
    end

    it 'loads the configuration when it is first used' do
      Asetus.any_instance.expects(:load)
      Asetus.any_instance.expects(:create).returns(false)

      _(Oxidized.config).must_be_instance_of Asetus::ConfigStruct
      _(Oxidized.config_loaded?).must_equal true
      _(Oxidized.asetus.default.timeout).must_equal 20
    end

    it 'loads the configuration only once' do
      Asetus.any_instance.expects(:load).once
      Asetus.any_instance.expects(:create).once.returns(false)

      Oxidized.config.timeout = 42
      _(Oxidized.config.timeout).must_equal 42
    end

    it 'keeps a configuration which has been set' do
      Oxidized::Config.expects(:load).never
      Oxidized.asetus = Asetus.new(load: false)
      Oxidized.config.timeout = 42

      _(Oxidized.config.timeout).must_equal 42
    end

    it 'leaves the configuration unloaded when loading it fails' do
      Asetus.any_instance.expects(:load)
      Asetus.any_instance.expects(:create).returns(true)

      _(-> { Oxidized.config }).must_raise Oxidized::NoConfig
      _(Oxidized.config_loaded?).must_equal false
    end
  end

  describe '@configfile' do
    it 'returns a path after #load has been called' do
      Asetus.any_instance.expects(:load)
      Asetus.any_instance.expects(:create).returns(false)

      # Set :home_dir to make sure the OXIDIZED_HOME environment variable is not used
      Oxidized::Config.load({ home_dir: '/home/oxidized/.config/oxidized' })
      _(Oxidized::Config.configfile).must_equal('/home/oxidized/.config/oxidized/config')
    end
  end
end
