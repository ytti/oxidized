require_relative 'model_helper'

describe 'Model RTLPlayground' do
  before(:each) do
    init_model_helper
    Oxidized::Node.any_instance.stubs(:resolve_input)
  end

  let(:information) do
    <<~JSON
      {"ip_address":"192.0.2.1","ip_gateway":"192.0.2.254","ip_netmask":"255.255.255.0","syslog_server":"192.168.1.1:514","session_timeout":3600,"ip_source":"static","mac_address":"11:22:33:44:55:66","hostname":"my-switch-name","sw_ver":"v0.1.0-abcdef","build_date":"2026-01-01 02:03:04","uptime":"0x00000181","hw_ver":"SWTG024AS-V2.1.0","pcb_ver":"PCB_SWTG024AS_V2_1_0_19023","chip_temp":"51.9 C","flash_size":"2 MB","sfp_slot_0":"FS              SFP-10GSR-85        ","sfp_slot_1":"OEM             SFP-GE-T            "}
    JSON
  end

  let(:config) do
    <<~TEXT
      passwd CorrectHorseBatteryStaple
      hostname example
      ip 192.0.2.1
      port 2 auto
    TEXT
  end

  let(:cmd_log) do
    <<~TEXT
      passwd CorrectHorseBatteryStaple
      syslog ip 192.168.1.1
      port 3 auto
    TEXT
  end

  let(:header) do
    <<~TEXT
      # hw_ver: SWTG024AS-V2.1.0
      # pcb_ver: PCB_SWTG024AS_V2_1_0_19023
      # sw_ver: v0.1.0-abcdef
      # build_date: 2026-01-01 02:03:04
      # mac_address: 11:22:33:44:55:66
      # flash_size: 2 MB
      # sfp_slot_0: FS SFP-10GSR-85
      # sfp_slot_1: OEM SFP-GE-T
    TEXT
  end

  let(:unsaved_header) do
    <<~TEXT
      # Unsaved configuration changes
    TEXT
  end

  def connect(set_cookie:, password: 'p&ss word+', vars: {})
    node = Oxidized::Node.new(name:     'example.com',
                              ip:       '192.0.2.1',
                              input:    'http',
                              model:    'rtlplayground',
                              password: password,
                              vars:     vars)
    @http = Oxidized::HTTP.new
    @http.expects(:post_http_response).with(
      '/login', 'pwd=p%26ss%20word%2B',
      { 'Content-Type' => 'application/x-www-form-urlencoded' }
    ).returns({ 'set-cookie' => set_cookie })
    @http.connect(node)
    node.model.input = @http
    node.model
  end

  def get_config(vars: {})
    model = connect(set_cookie: 'session=0123abcd; SameSite=Strict', vars: vars)
    @http.expects(:get_http).with('/information.json').returns(information)
    @http.expects(:get_http).with('/config').returns(config)
    @http.expects(:get_http).with('/cmd_log').returns(cmd_log)
    model.get.to_cfg
  end

  it 'sends the session cookie after logging in' do
    connect(set_cookie: 'session=0123abcd; SameSite=Strict')

    _(@http.instance_variable_get(:@headers)).must_equal({ 'Cookie' => 'session=0123abcd' })
  end

  it 'fails when the login returns no session cookie' do
    error = _(-> { connect(set_cookie: nil) }).must_raise Oxidized::OxidizedError

    _(error.message).must_equal 'RTLPlayground login failed'
  end

  it 'backs up the device information and the configuration' do
    _(get_config).must_equal header + config + unsaved_header + cmd_log
  end

  it 'hides the password when remove_secret is set' do
    cfg = get_config(vars: { 'remove_secret' => true })

    _(cfg).must_equal header + config.sub('CorrectHorseBatteryStaple', '<secret hidden>') +
                      unsaved_header + cmd_log.sub('CorrectHorseBatteryStaple', '<secret hidden>')
  end
end
