require_relative '../spec_helper'
require "oxidized/input/http"
require "oxidized/input/scp"
require "oxidized/model/raritan"

describe 'Model raritan' do
  before(:each) do
    Oxidized.asetus = Asetus.new

    Oxidized::Node.any_instance.stubs(:resolve_repo)
    Oxidized::Node.any_instance.stubs(:resolve_output)
    Oxidized::SCP.any_instance.stubs(:connect).returns(true)
    Oxidized::SCP.any_instance.stubs(:connect_cli).returns(true)
    Oxidized::SCP.any_instance.stubs(:disconnect).returns(true)
    Oxidized::SCP.any_instance.stubs(:disconnect_cli).returns(true)
  end

  def run_node(vars = {})
    node = Oxidized::Node.new(name:     'example.com',
                              input:    'scp',
                              output:   'file',
                              model:    'raritan',
                              username: 'alma',
                              password: 'armud',
                              vars:     vars)
    Oxidized::SCP.any_instance.stubs(:node).returns(node)
    Oxidized::SCP.any_instance.expects(:cmd).with("/raw_config.txt").returns(RARITAN_CONFIG.dup)
    node.run
  end

  it "fetches the raw configuration with scp" do
    status, result = run_node

    _(status).must_equal :success
    _(result.to_cfg).must_equal RARITAN_STORED
  end

  describe "with http" do
    before(:each) do
      Oxidized.config.input.http.ssl_verify = false
      @node = Oxidized::Node.new(name:     'example.com',
                                 input:    'http',
                                 output:   'file',
                                 model:    'raritan',
                                 username: 'alma',
                                 password: 'armud')
    end

    def expect_request(code, body)
      response = stub(code: code, body: body)
      response.stubs(:[]).with('www-authenticate').returns('basic realm=""')
      Oxidized::HTTP.any_instance.expects(:make_request).at_least_once.with do |uri, *|
        uri.to_s == "https://example.com/cgi-bin/raw_config_download.cgi"
      end.returns(response)
    end

    it "fetches the raw configuration" do
      expect_request('200', RARITAN_CONFIG.dup)

      status, result = @node.run

      _(status).must_equal :success
      _(result.to_cfg).must_equal RARITAN_STORED
    end

    it "does not store an error page as configuration" do
      expect_request('401', "<html>\n  <head><title>401 Unauthorized</title></head>\n</html>\n")
      Oxidized::Node.logger.stubs(:error)

      status, = @node.run

      _(status).wont_equal :success
    end
  end

  it "hides secrets" do
    status, result = run_node({ "remove_secret" => true })

    _(status).must_equal :success
    _(result.to_cfg).must_equal RARITAN_WITHOUT_SECRETS
  end
end

# Excerpt with key names from a PX3-5464R and fabricated values. The encrypted
# and multi-line values follow the syntax documented by Raritan.
RARITAN_STORED = <<~HEREDOC.freeze
  pdu.name=pdu1
  pdu.sensor[I0Current].thresholds.up_warn=16
  snmp.read_community=fake1
  snmp.v12c_enabled=1
  snmp.write_community=
  #OLD/INVALID# users[0].org=
  #OLD/INVALID# users[0].old_password=fake2
  users[0].needPasswordChange=0
  users[0].pwd_hash=fake3
  users[0].snmp_v3.auth_phrase=encrypted:ZmFrZTQ=
  users[0].snmp_v3.use_pw_as_auth_phrase=1
  example.setting=encrypted:ZmFrZTU=
  example.shared_secret<<EOF
  fake6
  fake7
  EOF
  example.certificate<<EOF
  -----BEGIN PRIVATE KEY-----
  ZmFrZTg=
  -----END PRIVATE KEY-----
  EOF
HEREDOC

RARITAN_CONFIG = (<<~HEREDOC + RARITAN_STORED).freeze
  #INTERNAL# net.ipv6_stable_secret=fake9
  #INTERNAL# pdu.sensor[I0ActiveEnergy].lastMinMax=1 2 3
  #INTERNAL# session_history[local_1].entries[2].token=00000000000000000000000000000000
  #INTERNAL# users[0].pwd_history[1]=fake10
HEREDOC

RARITAN_WITHOUT_SECRETS = <<~HEREDOC.freeze
  pdu.name=pdu1
  pdu.sensor[I0Current].thresholds.up_warn=16
  snmp.read_community=<secret hidden>
  snmp.v12c_enabled=1
  snmp.write_community=
  #OLD/INVALID# users[0].org=
  #OLD/INVALID# users[0].old_password=<secret hidden>
  users[0].needPasswordChange=0
  users[0].pwd_hash=<secret hidden>
  users[0].snmp_v3.auth_phrase=<secret hidden>
  users[0].snmp_v3.use_pw_as_auth_phrase=1
  example.setting=<secret hidden>
  example.shared_secret=<secret hidden>
  example.certificate<<EOF
  <secret hidden>
  EOF
HEREDOC
