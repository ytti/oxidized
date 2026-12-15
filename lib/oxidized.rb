require 'fileutils'
require 'refinements'
require 'semantic_logger'

module Oxidized
  class OxidizedError < StandardError; end
  include SemanticLogger::Loggable

  Directory = File.expand_path(File.join(File.dirname(__FILE__), '../'))

  require 'oxidized/version'
  require 'oxidized/redact'
  require 'oxidized/config'
  require 'oxidized/config/vars'
  require 'oxidized/worker'
  require 'oxidized/nodes'
  require 'oxidized/extensions'
  require 'oxidized/manager'
  require 'oxidized/hook'
  require 'oxidized/signals'
  require 'oxidized/core'
  require 'oxidized/logger'

  # loads the configuration on first use if it hasn't been loaded or set yet
  def self.asetus
    Config.load unless config_loaded?
    @@asetus
  end

  def self.asetus=(val)
    @@asetus = val
  end

  def self.config
    asetus.cfg
  end

  # true once the configuration has been loaded or set
  def self.config_loaded?
    class_variable_defined?(:@@asetus)
  end
end
