require_relative 'spec_helper'
require 'oxidized/core'

describe Oxidized::Core do
  before do
    Oxidized.asetus = Asetus.new

    Oxidized::Manager.expects(:new)
    Oxidized.stubs(:mgr=)

    Oxidized::HookManager.expects(:from_config)
    Oxidized.stubs(:hooks=)

    @mock_nodes = mock('Oxidized::Nodes')
    @mock_nodes.expects(:empty?).returns(false)
    Oxidized::Nodes.expects(:new).returns(@mock_nodes)

    Oxidized::Worker.expects(:new)
    Oxidized::Signals.expects(:register_signal)
  end

  describe '#initialize' do
    it 'attaches the extension API to the nodes and loads the extensions' do
      load_extensions = sequence('load extensions')
      Oxidized::Extensions::API.expects(:attach).with(@mock_nodes).in_sequence(load_extensions)
      Oxidized::Extensions.expects(:load).with.in_sequence(load_extensions)
      Oxidized::Core.any_instance.expects(:run).in_sequence(load_extensions)

      Oxidized::Core.new(nil)
    end
  end
end
