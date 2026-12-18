require_relative 'spec_helper'

describe Oxidized::Node do
  before(:each) do
    Oxidized.asetus = Asetus.new
    Oxidized.config.timelimit = 300

    Oxidized::Node.any_instance.stubs(:resolve_repo)
    Oxidized::Node.any_instance.stubs(:resolve_output)
    @node = Oxidized::Node.new(name:     'example.com',
                               input:    'ssh',
                               output:   'git',
                               model:    'junos',
                               username: 'alma',
                               password: 'armud',
                               prompt:   'test_prompt',
                               timeout:  42)
  end

  describe '#new' do
    it 'should resolve input' do
      _(@node.input[0].to_s.split('::')[1]).must_equal 'SSH'
    end
    it 'should resolve model' do
      _(@node.model.class).must_equal JunOS
    end
    it 'should resolve username' do
      _(@node.username).must_equal 'alma'
    end
    it 'should resolve password' do
      _(@node.password).must_equal 'armud'
    end
    it 'should require prompt' do
      _(@node.prompt).must_equal 'test_prompt'
    end
    it 'should resolve timeout, from node source' do
      _(@node.timeout).must_equal 42
    end
    it 'should remove the prefix length from ip' do
      node = Oxidized::Node.new(name: 'rtr01', ip: '192.0.2.1/24', model: 'junos')
      _(node.ip).must_equal '192.0.2.1'
    end
    it 'should normalize an empty group to nil' do
      node = Oxidized::Node.new(name: 'sw2', ip: '192.0.2.2', model: 'junos', group: '')
      _(node.group).must_be_nil
      _(node.serialize[:full_name]).must_equal 'sw2'
    end
  end

  describe '#run' do
    it 'should fetch the configuration' do
      stub_oxidized_ssh

      status, = @node.run
      _(status).must_equal :success
    end
    it 'clears the error of the previous run' do
      stub_oxidized_ssh
      @node.err_type = 'Timeout::Error'
      @node.err_reason = 'timeout'

      @node.run
      _(@node.err_type).must_be_nil
      _(@node.err_reason).must_be_nil
    end
    it 'should record the success' do
      stub_oxidized_ssh

      before_successes = @node.stats.successes
      j = Oxidized::Job.new @node
      j.join
      @node.stats.add j
      after_successes = @node.stats.successes
      successes = after_successes - before_successes
      _(successes).must_equal 1
    end
    it 'should record a failure' do
      stub_oxidized_ssh_fail

      before_fails = @node.stats.failures
      j = Oxidized::Job.new @node
      j.join
      @node.stats.add j
      after_fails = @node.stats.failures
      fails = after_fails - before_fails
      _(fails).must_equal 1
    end

    it 'should warn when no suitable input has been found' do
      node = Oxidized::Node.new(name:     'example.com',
                                input:    'http',
                                output:   'git',
                                model:    'junos',
                                username: 'alma',
                                password: 'armud',
                                prompt:   'test_prompt')
      JunOS.logger.expects(:error)
           .with("Needs one of [:telnet, :ssh] to be configured")
      status, = node.run
      _(status).must_equal :fail
    end

    it 'should expand ~ in the crash directory' do
      Dir.mktmpdir do |dir|
        home = Dir.home
        ENV['HOME'] = dir
        Oxidized.config.crash.directory = '~/crashes'
        Oxidized::SSH.any_instance.stubs(:connect).raises(StandardError, 'crash')
        Oxidized::Node.logger.expects(:error).at_least_once

        @node.run

        assert_path_exists File.join(dir, 'crashes', @node.ip)
      ensure
        ENV['HOME'] = home
      end
    end
  end

  describe '#repo' do
    before do
      Oxidized.config.output.default = 'git'
      Oxidized::Node.any_instance.unstub(:resolve_repo)
    end

    let(:group) { nil }
    let(:node) do
      Oxidized::Node.new(
        ip: '127.0.0.1', group: group, model: 'junos'
      )
    end

    it 'when there are no groups' do
      Oxidized.config.output.git.repo = '/tmp/repository.git'
      _(node.repo).must_equal '/tmp/repository.git'
    end

    describe 'when there are groups' do
      let(:group) { 'ggrroouupp' }

      before do
        Oxidized.config.output.git.single_repo = single_repo
      end

      describe 'with only one repository' do
        let(:single_repo) { true }

        before do
          Oxidized.config.output.git.repo = '/tmp/repository.git'
        end

        it 'should use the correct remote' do
          _(node.repo).must_equal '/tmp/repository.git'
        end
      end

      describe 'with more than one repository' do
        let(:single_repo) { nil }

        before do
          Oxidized.config.output.git.repo.ggrroouupp = '/tmp/ggrroouupp.git'
        end

        it 'should use the correct remote' do
          _(node.repo).must_equal '/tmp/ggrroouupp.git'
        end
      end
    end
  end

  describe '#resolve_key test hierarchy' do
    let(:group) { 'test_group' }
    let(:model) { 'junos' }
    let(:node) do
      Oxidized::Node.new(
        ip: '127.0.0.1', group: group, model: model
      )
    end

    describe 'create node with different usernames defined on each level' do
      it 'should use global username if set' do
        Oxidized.config.username = "global_username"
        _(node.username).must_equal "global_username"
      end
      it 'should prefer model username over global one' do
        Oxidized.config.username = "global_username"
        Oxidized.config.models[model].username = "model_username"
        _(node.username).must_equal "model_username"
      end
      it 'should prefer group username over model one' do
        Oxidized.config.username = "global_username"
        Oxidized.config.models[model].username = "model_username"
        Oxidized.config.groups[group].username = "group_username"
        _(node.username).must_equal "group_username"
      end
      it 'should prefer model username group setting over normal group one' do
        Oxidized.config.username = "global_username"
        Oxidized.config.models[model].username = "model_username"
        Oxidized.config.groups[group].username = "group_username"
        Oxidized.config.groups[group].models[model].username = "group_model_username"
        _(node.username).must_equal "group_model_username"
      end
      it 'should prefer node username over everything else' do
        Oxidized.config.username = "global_username"
        Oxidized.config.models[model].username = "model_username"
        Oxidized.config.groups[group].username = "group_username"
        Oxidized.config.groups[group].models[model].username = "group_model_username"
        node = Oxidized::Node.new(ip: '127.0.0.1', group: group, model: model, username: "node_username")
        _(node.username).must_equal "node_username"
      end
    end

    describe 'credentials as lists' do
      def node_with(opts)
        Oxidized::Node.new({ ip: '127.0.0.1', group: group, model: model }.merge(opts))
      end

      it 'pairs a string username and password' do
        node = node_with(username: 'alma', password: 'armud')
        _(node.credentials).must_equal [%w[alma armud]]
        _(node.username).must_equal 'alma'
        _(node.password).must_equal 'armud'
      end

      it 'pairs lists by position' do
        node = node_with(username: %w[alma backup], password: %w[armud pass2])
        _(node.credentials).must_equal [%w[alma armud], %w[backup pass2]]
        _(node.username).must_equal 'alma'
        _(node.password).must_equal 'armud'
      end

      it 'resolves lists from the configuration' do
        Oxidized.config.groups[group].username = %w[alma Alma]
        Oxidized.config.groups[group].password = %w[armud armud]
        _(node_with({}).credentials).must_equal [%w[alma armud], %w[Alma armud]]
      end

      it 'rejects lists of different lengths' do
        err = _ { node_with(username: %w[a b c], password: %w[p1 p2]) }.must_raise Oxidized::InvalidCredentials
        _(err.message).wont_match(/p1|p2/)
        _ { node_with(username: 'admin', password: %w[p1 p2]) }.must_raise Oxidized::InvalidCredentials
      end

      it 'uses the credentials of auth_index as username and password' do
        node = node_with(username: %w[alma backup], password: %w[armud pass2])
        node.auth_index = 1
        _([node.username, node.password]).must_equal %w[backup pass2]
        node.auth_index = nil
        _([node.username, node.password]).must_equal %w[alma armud]
        _(node.serialize[:auth_index]).must_be_nil
      end

      it 'rejects empty lists' do
        err = _ { node_with(username: [], password: []) }.must_raise Oxidized::InvalidCredentials
        _(err.message).must_equal 'username and password are empty lists'
      end

      it 'replaces the credentials with credentials=' do
        node = node_with(username: %w[alma backup], password: %w[armud pass2])
        node.auth_index = 1
        node.credentials = [%w[cli clipass]]
        _(node.credentials).must_equal [%w[cli clipass]]
        _(node.auth_index).must_be_nil
        _([node.username, node.password]).must_equal %w[cli clipass]
      end

      it 'rejects credentials= without a list of pairs' do
        node = node_with(username: 'alma', password: 'armud')
        [[], %w[cli clipass], [%w[cli]], nil].each do |pairs|
          _ { node.credentials = pairs }.must_raise Oxidized::InvalidCredentials
        end
        _(node.credentials).must_equal [%w[alma armud]]
      end

      it 'reads the deprecated auth[:username] and auth[:password] with a warning once' do
        node = node_with(username: %w[alma backup], password: %w[armud pass2])
        node.auth_index = 1
        logger = Oxidized::Node::Auth.logger
        logger.expects(:warn).with(regexp_matches(/auth\[:username\] is deprecated.*node_spec/)).once
        logger.expects(:warn).with(regexp_matches(/auth\[:password\] is deprecated/)).once
        2.times do
          _(node.auth[:username]).must_equal 'backup'
          _(node.auth[:password]).must_equal 'pass2'
        end
        _(node.auth[:usernames]).must_equal %w[alma backup]
      end

      it 'sets the deprecated auth[:username] and auth[:password] as a single pair' do
        node = node_with(username: %w[alma backup], password: %w[armud pass2])
        Oxidized::Node::Auth.logger.stubs(:warn)
        node.auth[:username] = 'cli'
        _(node.credentials).must_equal [%w[cli armud]]
        node.auth[:password] = 'clipass'
        _(node.credentials).must_equal [%w[cli clipass]]
      end

      it 'keeps unset credentials as nil' do
        node = node_with(username: nil, password: nil)
        _(node.username).must_be_nil
        _(node.credentials).must_equal [[nil, nil]]
      end

      it 'does not log a list of passwords' do
        Oxidized::Node.logger.stubs(:debug)
        Oxidized::Node.logger.expects(:debug).with(regexp_matches(/secret[12]/)).never
        node_with(username: %w[alma backup], password: %w[secret1 secret2])
      end
    end

    it 'should not log the password' do
      Oxidized::Node.logger.stubs(:debug)
      Oxidized::Node.logger.expects(:debug).with(
        "setting node key 'password' to value '[REDACTED]' from node"
      )
      Oxidized::Node.logger.expects(:debug).with(regexp_matches(/node_password/)).never
      node = Oxidized::Node.new(ip: '127.0.0.1', group: group, model: model, password: "node_password")
      _(node.password).must_equal "node_password"
    end
  end

  describe '#resolve_input' do
    it 'resolves input.default without whitespaces' do
      Oxidized.config.input.default = 'ssh,telnet,ftp'

      input_classes = @node.send(:resolve_input, {})
      _(input_classes[0]).must_equal Oxidized::SSH
      _(input_classes[1]).must_equal Oxidized::Telnet
      _(input_classes[2]).must_equal Oxidized::FTP
    end

    it 'resolves input.default with whitespaces' do
      Oxidized.config.input.default = "ssh  , \ttelnet, ftp ,scp"

      input_classes = @node.send(:resolve_input, {})
      _(input_classes[0]).must_equal Oxidized::SSH
      _(input_classes[1]).must_equal Oxidized::Telnet
      _(input_classes[2]).must_equal Oxidized::FTP
      _(input_classes[3]).must_equal Oxidized::SCP
    end
  end
end
