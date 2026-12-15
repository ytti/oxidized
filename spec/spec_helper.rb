require 'simplecov'
SimpleCov.command_name 'Minitest'
SimpleCov.start

require 'minitest/autorun'
require 'mocha/minitest'
require 'tmpdir'
require 'fileutils'

# Oxidized.config loads the configuration on first use. Point it to an empty
# temporary directory, so a test which forgets to set Oxidized.asetus can
# neither read nor create the developer's ~/.config/oxidized.
# This must happen before 'oxidized' is required, as Config::ROOT is set then.
OXIDIZED_TEST_HOME = Dir.mktmpdir('oxidized-spec')
ENV['OXIDIZED_HOME'] = OXIDIZED_TEST_HOME
ENV.delete('OXIDIZED_LOGS')
Minitest.after_run { FileUtils.remove_entry(OXIDIZED_TEST_HOME) }
require 'oxidized'

Oxidized.mgr = Oxidized::Manager.new

# Start every test without a configuration and without a configuration file,
# so a test which forgets to set Oxidized.asetus fails with Oxidized::NoConfig,
# regardless of the test order.
module ResetOxidizedConfig
  def before_setup
    Oxidized.remove_class_variable(:@@asetus) if Oxidized.config_loaded?
    FileUtils.rm_f(File.join(OXIDIZED_TEST_HOME, 'config'))
    super
  end
end
Minitest::Test.include ResetOxidizedConfig

# The default log level is :info; uncomment & adapt to set another log level in the tests
# SemanticLogger.default_level = :debug
SemanticLogger.add_appender(io: $stderr)

def stub_oxidized_ssh
  Oxidized::SSH.any_instance.stubs(:connect).returns(true)
  Oxidized::SSH.any_instance.stubs(:node).returns(@node)
  Oxidized::SSH.any_instance.expects(:cmd).at_least(1).returns("this is a command output\nModel: mx960")
  Oxidized::SSH.any_instance.stubs(:connect_cli).returns(true)
  Oxidized::SSH.any_instance.stubs(:disconnect).returns(true)
  Oxidized::SSH.any_instance.stubs(:disconnect_cli).returns(true)
end

def stub_oxidized_ssh_fail
  Oxidized::SSH.any_instance.stubs(:connect).returns(false)
  Oxidized::SSH.any_instance.stubs(:node).returns(@node)
  Oxidized::SSH.any_instance.expects(:cmd).never
  Oxidized::SSH.any_instance.stubs(:connect_cli).returns(false)
  Oxidized::SSH.any_instance.stubs(:disconnect).returns(false)
  Oxidized::SSH.any_instance.stubs(:disconnect_cli).returns(false)
end
