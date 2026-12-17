require_relative 'spec_helper'
require_relative 'output/git_helper'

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

    it 'does not keep the credentials position when the credentials changed' do
      opts = { input: 'ssh', output: 'git', model: 'junos', prompt: 'test_prompt' }
      old = Oxidized::Node.new(opts.merge(name: 'sw1', username: %w[a b], password: %w[p1 p2]))
      old.auth_index = 1
      @nodes.replace([old])

      fresh = Oxidized::Node.new(opts.merge(name: 'sw1', username: %w[c d], password: %w[p3 p4]))
      @nodes.send(:update_nodes, [fresh])

      _(fresh.auth_index).must_be_nil
      _(fresh.auth[:username]).must_equal 'c'
    end
  end

  describe 'a node name in several groups' do
    before do
      opts = { input: 'ssh', output: 'git', model: 'junos' }
      @site_a = Oxidized::Node.new(opts.merge(name: 'sw1', group: 'site-a'))
      @site_b = Oxidized::Node.new(opts.merge(name: 'sw1', group: 'site-b'))
      @nodes = Oxidized::Nodes.new(nodes: [@site_a, @nodes_org.first, @site_b])
      Oxidized::Nodes.logger.stubs(:info)
    end

    it '#find_node raises AmbiguousNode without group' do
      _(-> { @nodes.find_node('sw1') }).must_raise Oxidized::AmbiguousNode
      _(@nodes.find_node('sw1', 'site-b')).must_be_same_as @site_b
      _(-> { @nodes.find_node('sw1', 'site-c') }).must_raise Oxidized::NodeNotFound
      _(-> { @nodes.find_node('sw1', nil) }).must_raise Oxidized::NodeNotFound
    end

    it '#find_node selects the node without group with group nil' do
      no_group = Oxidized::Node.new(name: 'sw1', input: 'ssh', output: 'git', model: 'junos')
      @nodes.push no_group
      _(@nodes.find_node('sw1', nil)).must_be_same_as no_group
      _(-> { @nodes.find_node('sw1', :any) }).must_raise Oxidized::AmbiguousNode
    end

    it '#find_node raises AmbiguousNode for an IP address shared in a group' do
      opts = { input: 'ssh', output: 'git', model: 'junos', group: 'site-a', ip: '192.0.2.1' }
      @nodes.push Oxidized::Node.new(opts.merge(name: 'r1'))
      @nodes.push Oxidized::Node.new(opts.merge(name: 'r2'))
      err = _(-> { @nodes.find_node('192.0.2.1', 'site-a') }).must_raise Oxidized::AmbiguousNode
      _(err.message).must_equal "'192.0.2.1' matches several nodes (site-a/r1, site-a/r2), specify the name and group"
    end

    it '#find_node prefers the node name over the IP address of another node' do
      opts = { input: 'ssh', output: 'git', model: 'junos', group: 'site-a' }
      by_name = Oxidized::Node.new(opts.merge(name: '192.0.2.1', ip: '192.0.2.9'))
      by_ip = Oxidized::Node.new(opts.merge(name: 'r1', ip: '192.0.2.1'))
      @nodes.push by_ip, by_name
      _(@nodes.find_node('192.0.2.1')).must_be_same_as by_name
      _(@nodes.find_node('192.0.2.1', 'site-a')).must_be_same_as by_name
      _(@nodes.find_index('192.0.2.1')).must_equal @nodes.index(by_name)

      @nodes.push Oxidized::Node.new(opts.merge(name: 'r2', ip: '192.0.2.9'))
      _(-> { @nodes.find_node('192.0.2.9') }).must_raise Oxidized::AmbiguousNode
    end

    it '#next moves only the node named like the IP address of another node' do
      opts = { input: 'ssh', output: 'git', model: 'junos', group: 'site-a' }
      by_name = Oxidized::Node.new(opts.merge(name: '192.0.2.1', ip: '192.0.2.9'))
      by_ip = Oxidized::Node.new(opts.merge(name: 'r1', ip: '192.0.2.1'))
      @nodes.push by_ip, by_name
      @nodes.next '192.0.2.1'
      _(@nodes.first).must_be_same_as by_name
      _(@nodes.last).must_be_same_as by_ip
    end

    it '#next moves only the node without group with group nil' do
      no_group = Oxidized::Node.new(name: 'sw1', input: 'ssh', output: 'git', model: 'junos')
      @nodes.push no_group
      @nodes.next 'sw1', {}, group: nil
      _(@nodes.first).must_be_same_as no_group
    end

    it '#next moves every node with this name without group' do
      @nodes.next 'sw1'
      _(@nodes).must_equal [@site_a, @site_b, @nodes_org.first]
    end

    it '#next logs the group of each node' do
      seq = sequence('log')
      Oxidized::Nodes.logger.expects(:info).with('Add node site-b/sw1 to running jobs').in_sequence(seq)
      Oxidized::Nodes.logger.expects(:info).with('Add node site-a/sw1 to running jobs').in_sequence(seq)
      @nodes.next 'sw1'
    end

    it '#next moves only the node of the group' do
      @nodes.next 'sw1', {}, group: 'site-b'
      _(@nodes).must_equal [@site_b, @site_a, @nodes_org.first]
    end

    it '#next skips running nodes' do
      @site_b.running = true
      @nodes.next 'sw1'
      _(@nodes).must_equal [@site_a, @nodes_org.first, @site_b]
    end

    it '#next raises NodeNotFound for an unknown node' do
      _(-> { @nodes.next 'unknown' }).must_raise Oxidized::NodeNotFound
    end
  end

  describe '#load' do
    before(:each) do
      Oxidized.config.source.default = 'http'
      source = mock('source')
      source.stubs(:load).raises(Errno::ECONNREFUSED, 'connect(2) for "localhost" port 8000')
      source_class = mock('source_class')
      source_class.stubs(:new).returns(source)
      mgr = mock('mgr')
      mgr.stubs(:add_source).returns(true)
      mgr.stubs(:source).returns({ 'http' => source_class })
      Oxidized.stubs(:mgr).returns(mgr)
    end

    it 'keeps the current nodes when the source fails on reload' do
      Oxidized::Nodes.logger.expects(:info).with('Loading nodes')
      Oxidized::Nodes.logger.expects(:error).with(
        "Unable to load nodes from source 'http', keeping the current 5 nodes: " \
        'Connection refused - connect(2) for "localhost" port 8000 [Errno::ECONNREFUSED]'
      )
      @nodes.load
      _(@nodes).must_equal @nodes_org
    end

    it 'raises SourceLoadError when the source fails on initial load' do
      Oxidized::Nodes.logger.expects(:info).with('Loading nodes')
      err = _(-> { Oxidized::Nodes.new }).must_raise Oxidized::SourceLoadError
      _(err.message).must_equal "Unable to load nodes from source 'http': Connection refused - " \
                                'connect(2) for "localhost" port 8000 [Errno::ECONNREFUSED]'
    end
  end

  describe '#update_nodes' do
    before do
      @opts = { input: 'ssh', output: 'git', model: 'junos', username: 'alma', password: 'armud' }
    end

    def node(name, group = nil, ip: nil)
      Oxidized::Node.new(@opts.merge(name: name, group: group, ip: ip))
    end

    def with_history(node, minutes_ago)
      time = Time.now - (minutes_ago * 60)
      node.last = Oxidized::Node::JobStruct.new(time, time, :success, 1)
      node
    end

    it 'copies last and stats from the node with the same name and group' do
      old = [with_history(node('r1'), 1), with_history(node('r1', 'site-b'), 2)]
      @nodes.replace(old)
      new = [node('r1', 'site-b'), node('r1')]
      @nodes.send(:update_nodes, new)

      _(new[0].last).must_equal old[1].last
      _(new[0].stats).must_be_same_as old[1].stats
      _(new[1].last).must_equal old[0].last
      _(new[1].stats).must_be_same_as old[0].stats
    end

    it 'does not copy last and stats when the group changed' do
      old = with_history(node('r2', 'site-a'), 1)
      @nodes.replace([old])
      new = node('r2', 'site-b')
      @nodes.send(:update_nodes, [new])

      _(new.last).must_be_nil
      _(new.stats).wont_be_same_as old.stats
    end

    it 'does not share last and stats when a name is added to another group' do
      old = with_history(node('r2', 'site-a'), 1)
      @nodes.replace([old])
      new = [node('r2', 'site-a'), node('r2', 'site-c')]
      @nodes.send(:update_nodes, new)

      _(new[0].stats).must_be_same_as old.stats
      _(new[1].last).must_be_nil
      _(new[1].stats).wont_be_same_as old.stats
    end

    it 'does not match the name of a new node with the IP address of an old node' do
      old = with_history(node('r1', ip: '192.0.2.1'), 1)
      @nodes.replace([old])
      new = node('192.0.2.1')
      @nodes.send(:update_nodes, [new])

      _(new.last).must_be_nil
      _(new.stats).wont_be_same_as old.stats
    end
  end

  describe 'deprecated methods for oxidized-web <= 0.19.0' do
    include GitHelper

    before do
      Oxidized::Node.any_instance.unstub(:resolve_output)
      Oxidized::Node.any_instance.unstub(:resolve_repo)
      Oxidized.config.output.git.single_repo = true
      repo_path = File.join(@tmpdir, 'oxidized.git')
      Oxidized.config.output.git.repo = repo_path
      repo = init_repo(repo_path)
      @oid = commit_files(repo, { 'node1' => "cfg\n" })

      opts = { model: 'junos', output: 'git', username: 'alma', password: 'armud' }
      @nodes = Oxidized::Nodes.new(nodes: %w[node1 node2].map { |n| Oxidized::Node.new(opts.merge(name: n)) })
      Oxidized::Extensions::API.attach @nodes
    end

    after do
      Oxidized::Extensions::API.reset
    end

    it 'raises NodeNotFound for an unknown node, as before' do
      _(-> { @nodes.show('unknown') }).must_raise Oxidized::NodeNotFound
      _(-> { @nodes.fetch('unknown', nil) }).must_raise Oxidized::NodeNotFound
      _(-> { @nodes.version('unknown', nil) }).must_raise Oxidized::NodeNotFound
      _(-> { @nodes.get_version('unknown', nil, @oid) }).must_raise Oxidized::NodeNotFound
      _(-> { @nodes.get_diff('unknown', nil, @oid, nil) }).must_raise Oxidized::NodeNotFound
    end

    it 'returns the data of the API' do
      _(@nodes.show('node1')[:name]).must_equal 'node1'
      _(@nodes.fetch('node1', nil)).must_equal "cfg\n"
      _(@nodes.version('node1', nil).first[:oid]).must_equal @oid
      _(@nodes.get_version('node1', nil, @oid)).must_equal "cfg\n"
      _(@nodes.get_diff('node1', nil, @oid, nil)[:stat]).must_equal [1, 0]
    end

    it 'returns the former error strings' do
      _(@nodes.fetch('node2', nil)).must_equal 'node not found'
      _(@nodes.get_version('node1', nil, 'deadbeef' * 5)).must_equal 'version not found'
      _(@nodes.get_diff('node1', nil, 'deadbeef' * 5, nil)).must_equal 'no diffs'
    end

    it 'selects the node with the group, or the node without group with group nil' do
      Oxidized.config.output.git.single_repo = true
      opts = { model: 'junos', output: 'git', username: 'alma', password: 'armud' }
      @nodes.push Oxidized::Node.new(opts.merge(name: 'node1', group: 'site-b'))
      repo = Rugged::Repository.new(Oxidized.config.output.git.repo)
      commit_files(repo, { 'site-b/node1' => "site b\n" })

      _(@nodes.fetch('node1', 'site-b')).must_equal "site b\n"
      _(@nodes.fetch('node1', nil)).must_equal "cfg\n"
    end

    it 'selects any group with group nil when no node without group exists' do
      Oxidized.config.output.git.single_repo = true
      opts = { model: 'junos', output: 'git', username: 'alma', password: 'armud' }
      @nodes.push Oxidized::Node.new(opts.merge(name: 'node5', group: 'site-a'))
      repo = Rugged::Repository.new(Oxidized.config.output.git.repo)
      commit_files(repo, { 'site-a/node5' => "site a\n" })

      _(@nodes.fetch('node5', nil)).must_equal "site a\n"

      @nodes.push Oxidized::Node.new(opts.merge(name: 'node5', group: 'site-b'))
      _(-> { @nodes.fetch('node5', nil) }).must_raise Oxidized::NodeNotFound
    end

    it 'returns node not found for a missing configuration in the file output' do
      require 'oxidized/output/file'
      Dir.mktmpdir do |temp_dir|
        Oxidized.config.output.file.directory = File.join(temp_dir, 'configs')
        node = Oxidized::Node.new(model: 'junos', output: 'file', name: 'node3')
        @nodes.put node

        _(@nodes.fetch('node3', nil)).must_equal 'node not found'
        _(@nodes.version('node3', nil)).must_equal []
        _(@nodes.get_version('node3', nil, @oid)).must_equal 'not supported'
      end
    end

    it 'raises NotSupported for an output without versions other than file, as before' do
      require 'oxidized/output/http'
      Oxidized.config.output.http.url = 'http://localhost/web-api/oxidized'
      @nodes.put Oxidized::Node.new(model: 'junos', output: 'http', name: 'node4')

      _(-> { @nodes.version('node4', nil) }).must_raise Oxidized::NotSupported
      _(-> { @nodes.get_version('node4', nil, @oid) }).must_raise Oxidized::NotSupported
    end
  end
end
