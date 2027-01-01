require_relative '../spec_helper'
require 'oxidized/input/ssh'

describe Oxidized::SSH do
  before(:each) do
    Oxidized.asetus = Asetus.new
    Oxidized.config.timeout = 30
    Oxidized.config.input.ssh.secure = true
    Oxidized::Node.any_instance.stubs(:resolve_repo)
    Oxidized::Node.any_instance.stubs(:resolve_input)
    Oxidized::Node.any_instance.stubs(:resolve_output)
    Resolv.any_instance.stubs(:getaddress).with('example.com').returns('192.0.2.2')
  end

  describe "#connect" do
    it "should use proxy command when proxy host given and connect by ip if resolve_dns is true" do
      Oxidized.config.resolve_dns = true
      @node = Oxidized::Node.new(name:     'example.com',
                                 input:    'ssh',
                                 output:   'git',
                                 model:    'junos',
                                 username: 'alma',
                                 password: 'armud',
                                 vars:     { "ssh_proxy" => 'test.com' })

      ssh = Oxidized::SSH.new

      model = mock
      model.expects(:cfg).returns('ssh' => [])
      @node.expects(:model).returns(model).at_least_once

      proxy = mock
      Net::SSH::Proxy::Command.expects(:new).with("ssh test.com -W [%h]:%p").returns(proxy)
      ssh_options = {
        port:                            22,
        verify_host_key:                 Oxidized.config.input.ssh.secure ? :always : :never,
        append_all_supported_algorithms: true,
        keepalive:                       true,
        forward_agent:                   false,
        password:                        'armud',
        timeout:                         Oxidized.config.timeout,
        number_of_password_prompts:      0,
        auth_methods:                    %w[none publickey password],
        proxy:                           proxy,
        logger:                          anything
      }
      Net::SSH.expects(:start).with('192.0.2.2', 'alma', ssh_options)

      ssh.instance_variable_set("@exec", true)
      ssh.connect(@node)
    end

    it "should use proxy command when proxy host given and connect by name if resolve_dns is false" do
      Oxidized.config.resolve_dns = false
      @node = Oxidized::Node.new(name:     'example.com',
                                 input:    'ssh',
                                 output:   'git',
                                 model:    'junos',
                                 username: 'alma',
                                 password: 'armud',
                                 vars:     { "ssh_proxy" => 'test.com' })

      ssh = Oxidized::SSH.new

      model = mock
      model.expects(:cfg).returns('ssh' => [])
      @node.expects(:model).returns(model).at_least_once

      proxy = mock
      Net::SSH::Proxy::Command.expects(:new).with("ssh test.com -W [%h]:%p").returns(proxy)
      ssh_options = {
        port:                            22,
        verify_host_key:                 Oxidized.config.input.ssh.secure ? :always : :never,
        append_all_supported_algorithms: true,
        keepalive:                       true,
        forward_agent:                   false,
        password:                        'armud',
        timeout:                         Oxidized.config.timeout,
        number_of_password_prompts:      0,
        auth_methods:                    %w[none publickey password],
        proxy:                           proxy,
        logger:                          anything
      }
      Net::SSH.expects(:start).with('example.com', 'alma', ssh_options)

      ssh.instance_variable_set("@exec", true)
      ssh.connect(@node)
    end
  end

  describe "reading the output of a shell" do
    before(:each) do
      @model_class = Class.new(Oxidized::Model) do
        prompt(/^router# $/)
        expect(/^--More--$/) { |data, re| data.sub(re, '') }
        expect(/^first\nsecond$/) { |data, re| data.sub(re, 'joined') }
      end
      @model = @model_class.new
      @ssh = Oxidized::SSH.new
      @ssh.instance_variable_set("@node", stub(model: @model, timeout: 5, name: 'router'))
      @ssh.instance_variable_set("@output", String.new(encoding: Encoding::BINARY))

      channel = stub(request_pty: nil)
      channel.define_singleton_method(:on_data) { |&block| @on_data = block }
      channel.define_singleton_method(:receive) { |data| @on_data.call(self, data) }
      session = stub
      session.stubs(:open_channel).yields(channel).returns(channel)
      @ssh.__send__(:shell_open, session)
      @channel = channel
      @lines = "interface configuration\n" * 1000
    end

    # Runs #expect, which receives one element of reads before each check
    def expect_with(reads, regexp, available: 0)
      session = stub(transport: stub(socket: stub(available: available)))
      channel = @channel
      session.define_singleton_method(:loop) do |_wait, &block|
        reads.each do |data|
          channel.receive(data)
          block.call
        end
      end
      @ssh.instance_variable_set("@ssh", session)
      @ssh.__send__(:expect, regexp)
    end

    it "only searches the end of the output again" do
      @ssh.stubs(:sleep)
      starts = []
      @model.define_singleton_method(:expects) do |data, start = 0|
        starts << (data.bytesize - start)
        super(data, start)
      end
      expect_with([@lines] * 10, @model_class.prompt)
      _(starts.max).must_be :<, @lines.bytesize + 5000
      _(@ssh.output).must_equal @lines * 10
    end

    it "finds a prompt split over two reads" do
      @ssh.stubs(:sleep)
      prompt = @model_class.prompt
      _(expect_with([@lines, "rou", "ter# "], prompt)).must_equal prompt
    end

    it "runs an expect matching several lines split over two reads" do
      @ssh.stubs(:sleep)
      expect_with([@lines, "first\nsec", "ond"], @model_class.prompt)
      _(@ssh.output).must_equal "#{@lines}joined"
    end

    it "searches the whole output again after an expect has changed it" do
      @ssh.stubs(:sleep)
      # Only the first match of each expect is replaced per read
      expect_with(["--More--\n--More--\n#{@lines}", "end\n"], @model_class.prompt)
      _(@ssh.output).must_equal "\n\n#{@lines}end\n"
    end

    it "pauses between reads" do
      @ssh.expects(:sleep).with(0.1).twice
      expect_with([@lines, @lines], @model_class.prompt)
    end

    it "does not pause while a packet is incomplete" do
      @ssh.expects(:sleep).never
      expect_with([@lines, @lines], @model_class.prompt, available: 100)
    end
  end

  describe "#make_ssh_opts" do
    before(:each) do
      @node = Oxidized::Node.new(name:  'example.com',
                                 input: 'ssh',
                                 model: 'junos')
      @ssh = Oxidized::SSH.new
      @ssh.instance_variable_set("@node", @node)
    end

    it "uses ssh_minimum_dh_bits for minimum_dh_bits" do
      @node.vars["ssh_minimum_dh_bits"] = '1024'
      _(@ssh.make_ssh_opts[:minimum_dh_bits]).must_equal 1024
    end

    it "does not set minimum_dh_bits without ssh_minimum_dh_bits" do
      _(@ssh.make_ssh_opts).wont_include :minimum_dh_bits
    end

    it "rejects a ssh_minimum_dh_bits that is not an integer" do
      @node.vars["ssh_minimum_dh_bits"] = '1024bits'
      err = _ { @ssh.make_ssh_opts }.must_raise Oxidized::SSHBase::InvalidVariable
      _(err.message).must_equal 'invalid ssh_minimum_dh_bits: "1024bits"'
    end

    it "does not set proxy with an empty ssh_proxy" do
      @node.vars["ssh_proxy"] = ''
      _(@ssh.make_ssh_opts).wont_include :proxy
    end

    it "does not set proxy without ssh_proxy" do
      _(@ssh.make_ssh_opts).wont_include :proxy
    end
  end

  describe "#make_ssh_proxy_command" do
    it "keeps user@host and the port unchanged" do
      ssh = Oxidized::SSH.new
      Net::SSH::Proxy::Command.expects(:new).with("ssh -p 2222 user@test.com -W [%h]:%p")
      ssh.make_ssh_proxy_command('user@test.com', 2222, true)
    end

    it "accepts the proxy port as a string" do
      ssh = Oxidized::SSH.new
      Net::SSH::Proxy::Command.expects(:new).with("ssh -p 2222 test.com -W [%h]:%p")
      ssh.make_ssh_proxy_command('test.com', '2222', true)
    end

    it "accepts IPv4 and IPv6 addresses as proxy host" do
      ssh = Oxidized::SSH.new
      Net::SSH::Proxy::Command.expects(:new).with("ssh user@192.0.2.1 -W [%h]:%p")
      Net::SSH::Proxy::Command.expects(:new).with("ssh 2001:db8::1 -W [%h]:%p")
      ssh.make_ssh_proxy_command('user@192.0.2.1', nil, true)
      ssh.make_ssh_proxy_command('2001:db8::1', nil, true)
    end

    it "escapes % in an IPv6 zone ID for net-ssh" do
      ssh = Oxidized::SSH.new
      Net::SSH::Proxy::Command.expects(:new).with("ssh fe80::1%%eth0 -W [%h]:%p")
      ssh.make_ssh_proxy_command('fe80::1%eth0', nil, true)
    end

    it "rejects a proxy host that is not [user@]hostname or IP address" do
      ssh = Oxidized::SSH.new
      Net::SSH::Proxy::Command.expects(:new).never
      ['test.com$(id)', 'test.com;id', 'test.com id', 'u$(id)@test.com', '@test.com',
       'a@b@test.com', '-test.com', 'test-.com', 'test..com', "test.com\nid"].each do |host|
        _ { ssh.make_ssh_proxy_command(host, nil, true) }.must_raise Oxidized::SSHBase::InvalidVariable
      end
    end

    it "rejects a proxy port that is not an integer" do
      ssh = Oxidized::SSH.new
      Net::SSH::Proxy::Command.expects(:new).never
      err = _ { ssh.make_ssh_proxy_command('test.com', '22;id', true) }.must_raise Oxidized::SSHBase::InvalidVariable
      _(err.message).must_equal 'invalid ssh_proxy_port: "22;id"'
    end

    it "rejects a proxy host starting with '-'" do
      ssh = Oxidized::SSH.new
      Net::SSH::Proxy::Command.expects(:new).never
      _ { ssh.make_ssh_proxy_command('-oProxyCommand=id', nil, true) }.must_raise Oxidized::SSHBase::InvalidVariable
    end
  end

  describe ".rescue_fail" do
    it "returns RESCUE_FAIL from Oxidized::Input" do
      result = Oxidized::SSH.rescue_fail

      _(result[Errno::ECONNREFUSED]).must_equal :debug
      _(result[IOError]).must_equal :warn
      _(result[Timeout::Error]).must_equal :warn
      _(result[Errno::ECONNRESET]).must_equal :warn
    end
    it "returns its own RESCUE_FAIL" do
      result = Oxidized::SSH.rescue_fail

      # Check that SSH-specific exceptions are included
      _(result[Net::SSH::Disconnect]).must_equal :debug
      _(result[RuntimeError]).must_equal :warn
      _(result[Net::SSH::AuthenticationFailed]).must_equal :warn
      _(result[Oxidized::SSHBase::InvalidVariable]).must_equal :warn
    end
  end
  describe '#config_name' do
    it "returns the configuration name" do
      ssh = Oxidized::SSH.new
      _(ssh.config_name).must_equal 'ssh'
    end
  end

  describe '#cmd' do
    before(:each) do
      @ssh = Oxidized::SSH.new
      @node = Oxidized::Node.new(name:     'test.example.com',
                                 input:    'ssh',
                                 output:   'git',
                                 model:    'junos',
                                 username: 'admin',
                                 password: 'password')
      @ssh.instance_variable_set("@node", @node)
    end

    it "accepts a String command" do
      @ssh.instance_variable_set("@exec", true)
      mock_ssh = mock('Net::SSH')
      @ssh.instance_variable_set("@ssh", mock_ssh)

      mock_ssh.expects(:exec!).with("show version").returns("version output")

      result = @ssh.cmd("show version")
      _(result).must_equal "version output"
    end

    it "logs an error and raises ArgumentError when cmd is not a String" do
      @ssh.logger.expects(:error).with(
        'cmd must be a String (NilClass): nil @ test.example.com'
      )
      _(proc { @ssh.cmd(nil) }).must_raise ArgumentError
      @ssh.logger.expects(:error).with(
        'cmd must be a String (Integer): 123 @ test.example.com'
      )
      _(proc { @ssh.cmd(123) }).must_raise ArgumentError
    end
  end

  describe '#login' do
    before(:each) do
      @ssh = Oxidized::SSH.new
      @prompt = /^switch\#$/
      @password_prompt = /^Password:/
      @ssh.instance_variable_set(:@password, @password_prompt)
    end

    it "sends a configured credential" do
      node = mock("Oxidized::Node")
      node.stubs(name: 'switch.example.com', prompt: @prompt, auth: { password: 'secret' })
      @ssh.instance_variable_set(:@node, node)
      @ssh.expects(:expect).with([@prompt, @password_prompt]).returns(@password_prompt)
      @ssh.expects(:cmd).with('secret', nil)
      @ssh.expects(:expect).with([@prompt]).returns(@prompt)

      @ssh.login
    end

    it "logs an error and raises ArgumentError when a credential is missing" do
      node = mock("Oxidized::Node")
      node.stubs(name: 'switch.example.com', prompt: @prompt, auth: { password: nil })
      @ssh.instance_variable_set(:@node, node)
      @ssh.expects(:expect).with([@prompt, @password_prompt]).returns(@password_prompt)
      @ssh.logger.expects(:error).with('Missing password for CLI login at switch.example.com')
      @ssh.expects(:cmd).never

      error = _(proc { @ssh.login }).must_raise ArgumentError
      _(error.message).must_equal 'missing password for CLI login'
    end
  end
end
