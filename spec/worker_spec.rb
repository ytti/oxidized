require_relative 'spec_helper'
require 'oxidized/worker'

describe Oxidized::Worker do
  describe '#significant_changes?' do
    before do
      @mock_job = mock('Oxidized::Job')
      @mock_node = mock('Oxidized::Node')
      @mock_output = mock('Oxidized output')
      @mock_model = mock('Oxidized model')

      @mock_job.stubs(:node).returns @mock_node
      @mock_node.stubs(:model).returns @mock_model
      @mock_node.stubs(:name).returns "SW1"
      @mock_node.stubs(:group).returns nil
      @mock_model.stubs(:vars).returns nil

      @old_config =
        "Last configuration change at 00001\n" \
        "NVRAM config last updated at 00001\n" \
        "Configuration Version 0000A\n"
      @mock_output.stubs(:fetch).returns @old_config

      @worker = Oxidized::Worker.allocate
    end
    it 'returns true when output_store_mode is not specified' do
      config =
        "Last configuration change at 00002\n" \
        "NVRAM config last updated at 00002\n" \
        "Configuration Version 0000A\n"

      @mock_job.stubs(:config).returns config
      result = @worker.send(:significant_changes?, @mock_job, @mock_output)
      _(result).must_equal true
    end

    it 'returns true even if config is unchanged when output_store_mode is not specified' do
      @mock_job.stubs(:config).returns @old_config
      result = @worker.send(:significant_changes?, @mock_job, @mock_output)
      _(result).must_equal true
    end

    it 'returns true when output_store_mode=on_significant and significant changes exist' do
      @mock_model.stubs(:vars).with(:output_store_mode).returns 'on_significant'
      outputs = Oxidized::Model::Outputs.new
      outputs << "Last configuration change at 00002\n"
      outputs << "NVRAM config last updated at 00002\n"
      outputs << "Configuration Version 0000B\n"

      significant_config = "Configuration Version 0000B\n"
      @mock_model.expects(:significant_changes).with(outputs.to_cfg).returns significant_config
      @mock_model.expects(:significant_changes).with(@old_config).returns "Configuration Version 0000A\n"

      @mock_job.stubs(:config).returns outputs
      result = @worker.send(:significant_changes?, @mock_job, @mock_output)
      _(result).must_equal true
    end

    it 'returns false when output_store_mode=on_significant and no significant change' do
      @mock_model.stubs(:vars).with(:output_store_mode).returns 'on_significant'
      outputs = Oxidized::Model::Outputs.new
      outputs << "Last configuration change at 00002\n"
      outputs << "NVRAM config last updated at 00002\n"
      outputs << "Configuration Version 0000A\n"
      @mock_job.stubs(:config).returns outputs

      significant_config = "Configuration Version 0000A\n"
      @mock_model.expects(:significant_changes).with(outputs.to_cfg).returns significant_config
      @mock_model.expects(:significant_changes).with(@old_config).returns "Configuration Version 0000A\n"

      result = @worker.send(:significant_changes?, @mock_job, @mock_output)
      _(result).must_equal false
    end

    it 'returns true when output_store_mode=on_significant and the output cannot fetch' do
      @mock_model.stubs(:vars).with(:output_store_mode).returns 'on_significant'
      @mock_output.stubs(:fetch).raises(Oxidized::NotSupported)
      @mock_model.expects(:significant_changes).never
      @mock_job.stubs(:config).returns @old_config
      Oxidized::Worker.logger.expects(:error).with(regexp_matches(/needs an output capable of fetching/))

      result = @worker.send(:significant_changes?, @mock_job, @mock_output)
      _(result).must_equal true
    end

    it 'returns true when output_store_mode=on_significant and no configuration is stored' do
      @mock_model.stubs(:vars).with(:output_store_mode).returns 'on_significant'
      @mock_output.stubs(:fetch).raises(Oxidized::ConfigNotFound)
      @mock_model.expects(:significant_changes).never
      @mock_job.stubs(:config).returns @old_config

      result = @worker.send(:significant_changes?, @mock_job, @mock_output)
      _(result).must_equal true
    end
  end

  describe 'when a reload returns no nodes' do
    before do
      Oxidized.asetus = Asetus.new
      Oxidized.config.threads = 2
      Oxidized.config.use_max_threads = false
      Oxidized.config.interval = 3600
      Oxidized.config.retries = 0
      Oxidized.config.run_once = false
      Oxidized.hooks = stub(node_fail: nil, nodes_done: nil)

      @node = stub(name: 'node1', group: nil, stats: stub(add: nil), retry: 0)
      @node.stubs(:last=)
      @node.stubs(:running=)
      @node.stubs(:retry=)
      @nodes = Oxidized::Nodes.new(nodes: [@node])
      @worker = Oxidized::Worker.new(@nodes)
      @nodes.replace([])
    end

    it 'keeps working' do
      @worker.work
    end

    it 'processes a job of a removed node that ends' do
      job = stub(node: @node, time: 2, status: :no_connection)

      Oxidized::Worker.logger.expects(:warn).with(regexp_matches(/retries exhausted/))
      @worker.send(:process, job)
      @worker.work
    end
  end
end
