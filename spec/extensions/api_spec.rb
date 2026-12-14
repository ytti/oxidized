require_relative '../spec_helper'
require_relative '../output/git_helper'

describe Oxidized::Extensions::API do
  include GitHelper

  let(:api) { Oxidized::Extensions::API }

  before do
    Resolv.any_instance.stubs(:getaddress)
    Oxidized.asetus = Asetus.new
    Oxidized.config.output.default = 'git'
    Oxidized.config.output.git.single_repo = true
    @repo_path = File.join(@tmpdir, 'oxidized.git')
    Oxidized.config.output.git.repo = @repo_path
    @repo = init_repo(@repo_path)

    opts = { model: 'junos', group: 'grp', username: 'alma', password: 'armud' }
    @node1 = Oxidized::Node.new(opts.merge(name: 'node1', ip: '192.0.2.1'))
    @node2 = Oxidized::Node.new(opts.merge(name: 'node2', ip: '192.0.2.2'))
    @nodes = Oxidized::Nodes.new(nodes: [@node1, @node2])
    api.attach @nodes
  end

  after do
    api.reset
  end

  it 'raises before attach' do
    api.reset
    err = _(-> { api.nodes }).must_raise Oxidized::OxidizedError
    _(err.message).must_equal 'API not attached'
  end

  describe '.nodes and .node' do
    it 'returns the serialized nodes' do
      _(api.nodes.map { |n| n[:full_name] }).must_equal %w[grp/node1 grp/node2]
    end

    it 'returns a deep copy' do
      api.nodes.first[:vars][:injected] = true
      api.node('node1')[:name] << '-modified'
      _(@node1.vars).wont_include :injected
      _(@node1.name).must_equal 'node1'
    end

    it 'finds a node by name or IP address' do
      _(api.node('node2')[:ip]).must_equal '192.0.2.2'
      _(api.node('192.0.2.2')[:name]).must_equal 'node2'
    end

    it 'raises NodeNotFound for an unknown node' do
      _(-> { api.node('unknown') }).must_raise Oxidized::NodeNotFound
    end
  end

  describe '.node_stats' do
    it 'returns counters, history and mtimes as plain data' do
      job = stub(status: :success, start: Time.at(1), end: Time.at(2), time: 1)
      @node1.stats.add job
      @node1.modified

      stats = api.node_stats
      _(stats.map { |s| [s[:group], s[:name]] }).must_equal [%w[grp node1], %w[grp node2]]
      first = stats.first
      _(first[:counter]).must_equal({ success: 1 })
      _(first[:history][:success].first[:end]).must_equal Time.at(2)
      _(first[:mtimes].last).must_be_kind_of Time
    end

    it 'returns a deep copy' do
      job = stub(status: :success, start: Time.at(1), end: Time.at(2), time: 1)
      @node1.stats.add job

      history = api.node_stats.first[:history][:success]
      history << {}
      # Modifies the Time object itself, not only the reference in the hash
      history.first[:end].utc

      counter = api.node_stats.first[:counter]
      counter[:success] += 1
      counter[:no_connection] = 5

      first = api.node_stats.first
      first[:name] << '-changed'
      first[:group] << '-changed'

      _(@node1.name).must_equal 'node1'
      _(@node1.group).must_equal 'grp'
      _(@node1.stats.get_counter).must_equal({ success: 1 })
      stored = @node1.stats.get(:success)
      _(stored.size).must_equal 1
      _(stored.first[:end].utc?).must_equal false
    end
  end

  describe 'configurations, versions and diffs' do
    before do
      @oid1 = commit_files(@repo, { 'grp/node1' => "a\n" }, message: 'first')
      @oid2 = commit_files(@repo, { 'grp/node1' => "b\n" }, message: 'second')
    end

    it 'fetches the configuration' do
      _(api.stored_config('node1')).must_equal "b\n"
    end

    it 'raises NodeNotFound for an unknown node' do
      _(-> { api.stored_config('unknown') }).must_raise Oxidized::NodeNotFound
      _(-> { api.stored_config('node1', group: 'other') }).must_raise Oxidized::NodeNotFound
      _(-> { api.stored_config('node1', group: nil) }).must_raise Oxidized::NodeNotFound
    end

    it 'selects the node without group with group nil' do
      opts = { model: 'junos', username: 'alma', password: 'armud' }
      @nodes.push Oxidized::Node.new(opts.merge(name: 'node3', ip: '192.0.2.3'))
      @nodes.push Oxidized::Node.new(opts.merge(name: 'node3', ip: '192.0.2.13', group: 'grp'))
      commit_files(@repo, { 'node3' => "no group\n", 'grp/node3' => "grp\n" })

      _(api.stored_config('node3', group: nil)).must_equal "no group\n"
      _(api.stored_config('node3', group: 'grp')).must_equal "grp\n"
      _(-> { api.stored_config('node3') }).must_raise Oxidized::AmbiguousNode
    end

    it 'raises ConfigNotFound for a node without stored configuration' do
      _(-> { api.stored_config('node2') }).must_raise Oxidized::ConfigNotFound
    end

    it 'returns the versions as a copy of the git cache' do
      versions = api.stored_versions('node1', group: 'grp')
      _(versions.map { |v| v[:message] }).must_equal %w[second first]
      versions.first[:message] << 'modified'
      _(api.stored_versions('node1').first[:message]).must_equal 'second'
    end

    it 'fetches a version' do
      _(api.stored_config_version('node1', @oid1)).must_equal "a\n"
      _(-> { api.stored_config_version('node1', 'deadbeef' * 5) }).must_raise Oxidized::VersionNotFound
    end

    it 'returns a diff' do
      _(api.stored_diff('node1', @oid2)[:stat]).must_equal [1, 1]
      _(api.stored_diff('node1', @oid2, @oid1, group: 'grp')[:stat]).must_equal [1, 1]
      _(-> { api.stored_diff('node1', 'deadbeef' * 5) }).must_raise Oxidized::VersionNotFound
    end

    it 'does not hold the lock during output I/O' do
      Oxidized::Output::Git.any_instance.expects(:fetch).with do
        _(@nodes.instance_variable_get(:@mutex).owned?).must_equal false
      end.returns("b\n")
      api.stored_config('node1')
    end

    it 'raises NotSupported when the output does not support the method' do
      output = Class.new(Oxidized::Output::Output) { define_method(:fetch) { |*| 'cfg' } }
      @node1.stubs(:output).returns(output)
      _(api.stored_config('node1')).must_equal 'cfg'
      _(-> { api.stored_versions('node1') }).must_raise Oxidized::NotSupported
      _(-> { api.stored_diff('node1', @oid2) }).must_raise Oxidized::NotSupported
    end
  end

  describe '.trigger_backup' do
    it 'passes the options to Nodes#next' do
      opt = { 'user' => 'u', 'email' => 'e', 'msg' => 'm', 'from' => 'f' }
      @nodes.expects(:next).with('node2', opt, group: 'grp')
      api.trigger_backup('node2', group: 'grp', user: 'u', email: 'e', msg: 'm', from: 'f')
    end

    it 'moves the node to the head of the queue' do
      Oxidized::Nodes.logger.expects(:info).with('Add node grp/node2 to running jobs')
      api.trigger_backup('192.0.2.2')
      _(@nodes.first).must_equal @node2
    end

    it 'raises NodeNotFound for an unknown node' do
      _(-> { api.trigger_backup('unknown') }).must_raise Oxidized::NodeNotFound
    end
  end

  describe '.reload_source' do
    it 'reloads the nodes' do
      # .with = without arguments
      @nodes.expects(:load).with
      api.reload_source
    end
  end

  describe 'a node name in several groups' do
    before do
      Oxidized.config.output.git.single_repo = false
      @repo_b = init_repo(File.join(@tmpdir, 'site-b.git'))
      opts = { model: 'junos', group: 'site-b', username: 'alma', password: 'armud' }
      @node1b = Oxidized::Node.new(opts.merge(name: 'node1', ip: '192.0.2.11'))
      @nodes.push @node1b
      commit_files(@repo, { 'node1' => "site a\n" })
      @oid_b = commit_files(@repo_b, { 'node1' => "site b\n" })
    end

    it 'raises AmbiguousNode without group' do
      err = _(-> { api.stored_config('node1') }).must_raise Oxidized::AmbiguousNode
      _(err.message).must_equal %('node1' matches several nodes (grp/node1, site-b/node1), specify the name and group)
      _(-> { api.node('node1') }).must_raise Oxidized::AmbiguousNode
      _(-> { api.stored_versions('node1') }).must_raise Oxidized::AmbiguousNode
    end

    it 'selects the node with the group' do
      _(api.node('node1', group: 'site-b')[:ip]).must_equal '192.0.2.11'
      _(api.stored_config('node1', group: 'grp')).must_equal "site a\n"
      _(api.stored_config('node1', group: 'site-b')).must_equal "site b\n"
      _(api.stored_config_version('node1', @oid_b, group: 'site-b')).must_equal "site b\n"
      _(api.stored_versions('node1', group: 'site-b').map { |v| v[:oid] }).must_equal [@oid_b]
    end

    it 'does not need the group for a unique IP address' do
      _(api.stored_config('192.0.2.11')).must_equal "site b\n"
    end

    it 'returns the stats of both nodes' do
      _(api.node_stats.map { |s| [s[:group], s[:name]] }).must_equal [%w[grp node1], %w[grp node2], %w[site-b node1]]
    end

    it 'queues every node with this name without group' do
      Oxidized::Nodes.logger.expects(:info).with('Add node site-b/node1 to running jobs')
      Oxidized::Nodes.logger.expects(:info).with('Add node grp/node1 to running jobs')
      api.trigger_backup('node1')
      _(@nodes.first(2)).must_equal [@node1, @node1b]
    end

    it 'queues only the node of the group' do
      Oxidized::Nodes.logger.expects(:info).with('Add node site-b/node1 to running jobs')
      api.trigger_backup('node1', group: 'site-b')
      _(@nodes.first).must_equal @node1b
      _(@nodes.last).must_equal @node2
    end
  end
end
