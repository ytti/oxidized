require_relative 'spec_helper'

describe Oxidized::Nodes do
  before(:each) do
    Resolv.any_instance.stubs(:getaddress)
    Oxidized.asetus = Asetus.new

    opts = {
      input:    'ssh',
      output:   'git',
      model:    'junos',
      username: 'alma',
      password: 'armud',
      prompt:   'test_prompt'
    }

    Oxidized::Node.any_instance.stubs(:resolve_repo)
    Oxidized::Node.any_instance.stubs(:resolve_output)
    @nodes_org = %w[ltt-pe1.hel kes2-rr1.tku tor-peer1.oul
                    hal-p2.tre sav-gr1-sw1.kuo psl-sec-pe1.hel].map { |e| Oxidized::Node.new(opts.merge(name: e)) }
    @node = @nodes_org.delete_at(0)
    @nodes = Oxidized::Nodes.new(nodes: @nodes_org.dup)
  end

  describe '#node_want?' do
    it 'wants every node when node_want is nil' do
      _(@nodes.node_want?(nil, { name: 'router1' })).must_equal true
    end

    it 'matches the node name' do
      _(@nodes.node_want?('router1', { name: 'router1' })).must_equal true
      _(@nodes.node_want?('router2', { name: 'router1' })).must_equal false
    end

    it 'does not match partial node names' do
      _(@nodes.node_want?('router10', { name: 'router1' })).must_equal false
      _(@nodes.node_want?('router1', { name: 'router10' })).must_equal false
      _(@nodes.node_want?('router1.example.com', { name: 'router1' })).must_equal false
    end

    it 'does not interpret the node name as a regexp' do
      _(@nodes.node_want?('router1', { name: 'r.uter1' })).must_equal false
    end

    it 'matches an IP address used as node name' do
      _(@nodes.node_want?('10.0.0.1', { name: '10.0.0.1' })).must_equal true
      _(@nodes.node_want?('10.0.0.10', { name: '10.0.0.1' })).must_equal false
    end

    it 'matches the IP address of the node' do
      node = { name: 'router1', ip: '10.0.0.1' }
      _(@nodes.node_want?('10.0.0.1', node)).must_equal true
      _(@nodes.node_want?('10.0.0.2', node)).must_equal false
    end
  end

  describe '#put' do
    it 'adds node to top of queue' do
      @nodes.put @node
      _(@nodes).must_equal [@node] + @nodes_org
    end
  end

  describe '#get' do
    it 'returns node from top of queue' do
      _(@nodes.get).must_equal @nodes_org.first
    end
    it 'moves node from top to bottom' do
      @nodes.get
      _(@nodes.last).must_equal @nodes_org.first
    end
    it 'does not change node count' do
      before = @nodes.size
      @nodes.get
      _(before).must_equal @nodes.size
    end
  end

  describe '#next' do
    before(:each) do
      Oxidized::Nodes.logger.expects(:info)
                     .with('Add node sav-gr1-sw1.kuo to running jobs')
    end
    it 'moves node to top of queue' do
      node = @nodes[3]
      @nodes.next node.name
      _(@nodes.first).must_equal node
    end
    it 'does not change node count' do
      before = @nodes.size
      @nodes.next @nodes[3].name
      _(before).must_equal @nodes.size
    end
  end

  describe '#update_nodes' do
    it 'keeps the state of the last run of existing nodes' do
      old = @nodes[1]
      old.last = Oxidized::Node::JobStruct.new(Time.now - 10, Time.now, :no_connection, 10)
      old.err_type = 'Net::SSH::ConnectionTimeout'
      old.err_reason = 'timeout'
      old.auth_index = 1

      opts = { input: 'ssh', output: 'git', model: 'junos',
               username: 'alma', password: 'armud', prompt: 'test_prompt' }
      fresh = @nodes.map { |n| Oxidized::Node.new(opts.merge(name: n.name)) }
      @nodes.send(:update_nodes, fresh)
      node = @nodes.find { |n| n.name == old.name }

      _(node).wont_be_same_as old
      _(node.stats).must_be_same_as old.stats
      _(node.last).must_equal old.last
      _(node.err_type).must_equal 'Net::SSH::ConnectionTimeout'
      _(node.err_reason).must_equal 'timeout'
      _(node.auth_index).must_equal 1
    end
  end
end
