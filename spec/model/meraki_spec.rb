require_relative 'model_helper'
require 'oxidized/input/http'

describe 'Model Meraki' do
  before(:each) do
    init_model_helper
    Oxidized::Node.any_instance.stubs(:resolve_input)
  end

  # Most tests read the answer as JSON; the default format is flat
  def get_model(vars = {}, format = 'json')
    vars = { 'meraki_format' => format }.merge(vars) if format
    node = Oxidized::Node.new(name:     'meraki-example',
                              ip:       '192.0.2.1',
                              input:    'http',
                              model:    'meraki',
                              password: 'APIKEY',
                              vars:     vars)
    @http = Oxidized::HTTP.new
    @http.connect(node)
    # The retries wait before trying again; the tests do not
    @http.stubs(:sleep)
    node.model.input = @http
    # The spacing of requests is shared by all nodes (the model class is
    # loaded with the first node): do not let one test make the next one wait
    Meraki::THROTTLE[:next] = 0.0
    node.model
  end

  # Answer each API path with the given object, as JSON
  def api(answers)
    answers.each do |path, answer|
      @http.stubs(:get_http).with("/api/v1#{path}").returns(JSON.generate(answer))
    end
  end

  # The answers that tell the product type of a device
  def product_type(serial, type)
    {
      '/networks/N_1'                                      => { 'id'             => 'N_1',
                                                                'organizationId' => '100' },
      "/organizations/100/devices?serials%5B%5D=#{serial}" => [{ 'serial' => serial, 'productType' => type }]
    }
  end

  def not_applicable
    { 'errors' => ['This endpoint is only supported for other devices'] }
  end

  it 'sends the API key as a bearer token over HTTPS' do
    get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')

    _(@http.instance_variable_get(:@headers)['Authorization']).must_equal 'Bearer APIKEY'
    _(@http.instance_variable_get(:@secure)).must_equal true
  end

  it 'reads from the Dashboard API host, or the host given in meraki_api_host' do
    get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    _(@http.send(:get_uri, '/api/v1/devices').to_s).must_equal 'https://api.meraki.com/api/v1/devices'

    get_model('meraki_serial' => 'Q2XX-XXXX-XXXX', 'meraki_api_host' => 'api.meraki.cn')
    _(@http.send(:get_uri, '/api/v1/devices').to_s).must_equal 'https://api.meraki.cn/api/v1/devices'

    # A CSV source gives an unused column as an empty string
    get_model('meraki_serial' => 'Q2XX-XXXX-XXXX', 'meraki_api_host' => '')
    _(@http.send(:get_uri, '/api/v1/devices').to_s).must_equal 'https://api.meraki.com/api/v1/devices'
  end

  it 'backs up a switch as JSON, without state and with sorted keys' do
    model = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    api(
      '/devices/Q2XX-XXXX-XXXX'                             => {
        'serial' => 'Q2XX-XXXX-XXXX', 'name' => 'sw1', 'networkId' => 'N_1', 'model' => 'MS120',
        'lanIp' => '192.0.2.10', 'configurationUpdatedAt' => '2024-01-01T00:00:00Z', 'url' => 'https://example.com/'
      },
      **product_type('Q2XX-XXXX-XXXX', 'switch'),
      '/devices/Q2XX-XXXX-XXXX/managementInterface'         => { 'wan1' => { 'usingStaticIp' => false } },
      '/devices/Q2XX-XXXX-XXXX/switch/ports'                => [{ 'portId' => '1', 'vlan' => 10, 'name' => 'uplink' }],
      '/devices/Q2XX-XXXX-XXXX/switch/routing/interfaces'   => not_applicable,
      '/devices/Q2XX-XXXX-XXXX/switch/routing/staticRoutes' => not_applicable
    )

    _(model.get.to_cfg).must_equal <<~JSON
      {
        "device": {
          "model": "MS120",
          "name": "sw1",
          "networkId": "N_1",
          "productType": "switch",
          "serial": "Q2XX-XXXX-XXXX"
        },
        "managementInterface": {
          "wan1": {
            "usingStaticIp": false
          }
        },
        "switchPorts": [
          {
            "name": "uplink",
            "portId": "1",
            "vlan": 10
          }
        ]
      }
    JSON
  end

  it 'writes one line per setting by default' do
    model = get_model({ 'meraki_serial' => 'Q2XX-XXXX-XXXX' }, nil)
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api(
      '/devices/Q2XX-XXXX-XXXX'              => {
        'serial' => 'Q2XX-XXXX-XXXX', 'name' => 'sw1', 'networkId' => 'N_1', 'tags' => %w[core lab], 'notes' => nil
      },
      **product_type('Q2XX-XXXX-XXXX', 'switch'),
      '/devices/Q2XX-XXXX-XXXX/switch/ports' => [
        { 'portId' => '1', 'vlan' => 10, 'enabled' => true, 'allowedVlans' => 'all', 'stickyMacAllowList' => [] },
        { 'portId' => '2', 'vlan' => 20, 'enabled' => false, 'profile' => {} }
      ]
    )

    _(model.get.to_cfg).must_equal <<~TEXT
      device.name = "sw1"
      device.networkId = "N_1"
      device.notes = null
      device.productType = "switch"
      device.serial = "Q2XX-XXXX-XXXX"
      device.tags = ["core","lab"]
      switchPorts[1].allowedVlans = "all"
      switchPorts[1].enabled = true
      switchPorts[1].portId = "1"
      switchPorts[1].stickyMacAllowList = []
      switchPorts[1].vlan = 10
      switchPorts[2].enabled = false
      switchPorts[2].portId = "2"
      switchPorts[2].profile = {}
      switchPorts[2].vlan = 20
    TEXT
  end

  it 'numbers the entries of a list that has no unique key in the flat format' do
    model = get_model({ 'meraki_organization_id' => '100' }, 'flat')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api(
      '/organizations/100'        => { 'id' => '100' },
      '/organizations/100/admins' => [{ 'orgAccess' => 'full' }, { 'orgAccess' => 'full' }]
    )

    _(model.get.to_cfg).must_equal <<~TEXT
      admins[0].orgAccess = "full"
      admins[1].orgAccess = "full"
      organization.id = "100"
    TEXT
  end

  it 'refuses an unknown meraki_format' do
    model = get_model({ 'meraki_organization_id' => '100' }, 'xml')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api('/organizations/100' => { 'id' => '100' })

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_equal 'Meraki: meraki_format must be flat or json'
  end

  it 'backs up the radio settings of an access point' do
    model = get_model('meraki_serial' => 'Q2YY-YYYY-YYYY')
    api(
      '/devices/Q2YY-YYYY-YYYY'                         => { 'serial' => 'Q2YY-YYYY-YYYY', 'networkId' => 'N_1' },
      **product_type('Q2YY-YYYY-YYYY', 'wireless'),
      '/devices/Q2YY-YYYY-YYYY/managementInterface'     => { 'wan1' => { 'vlan' => nil } },
      '/devices/Q2YY-YYYY-YYYY/wireless/radio/settings' => { 'rfProfileId' => '1' }
    )

    cfg = JSON.parse(model.get.to_cfg)
    _(cfg.keys).must_equal %w[device managementInterface wirelessRadioSettings]
    _(cfg['wirelessRadioSettings']).must_equal({ 'rfProfileId' => '1' })
  end

  def network_answers
    {
      '/networks/N_1'                                                => {
        'id' => 'N_1', 'organizationId' => '100', 'name' => 'net', 'productTypes' => %w[switch wireless]
      },
      '/organizations/100/devices?networkIds%5B%5D=N_1&perPage=1000' => [
        { 'serial' => 'Q2YY-YYYY-YYYY', 'name' => 'ap1', 'model' => 'MR44', 'lanIp' => '192.0.2.11' },
        { 'serial' => 'Q2XX-XXXX-XXXX', 'name' => 'sw1', 'model' => 'MS120', 'lanIp' => '192.0.2.10' }
      ],
      '/networks/N_1/snmp'                                           => { 'access'          => 'community',
                                                                          'communityString' => 'c0mm' },
      '/networks/N_1/wireless/ssids'                                 => [
        { 'number' => 0, 'name' => 'corp', 'enabled' => true, 'authMode' => 'psk', 'psk' => 'hunter2',
          'radiusServers' => [{ 'host' => '192.0.2.20', 'secret' => 's3cret' }], 'radiusEnabled' => true },
        { 'number' => 1, 'name' => 'Unconfigured SSID 2', 'enabled' => false }
      ],
      '/networks/N_1/wireless/ssids/0/firewall/l3FirewallRules'      => { 'rules' => [] },
      '/networks/N_1/wireless/ssids/0/trafficShaping/rules'          => { 'rules' => [] },
      '/networks/N_1/switch/stp'                                     => { 'rstpEnabled' => true }
    }
  end

  def expect_network(model_vars = {})
    model = get_model({ 'meraki_network_id' => 'N_1' }.merge(model_vars))
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api(network_answers)
    JSON.parse(model.get.to_cfg)
  end

  it 'backs up a network with its SSIDs, switch settings and device list' do
    cfg = expect_network

    _(cfg.keys).must_equal %w[devices network snmp switchStp wirelessSsids]
    _(cfg['devices']).must_equal [
      { 'model' => 'MS120', 'name' => 'sw1', 'serial' => 'Q2XX-XXXX-XXXX' },
      { 'model' => 'MR44', 'name' => 'ap1', 'serial' => 'Q2YY-YYYY-YYYY' }
    ]
    _(cfg['wirelessSsids'][0]['l3FirewallRules']).must_equal({ 'rules' => [] })
    _(cfg['wirelessSsids'][1].keys).must_equal %w[enabled name number]
    _(cfg['wirelessSsids'][0]['psk']).must_equal 'hunter2'
  end

  it 'leaves out the parts of an SSID that do not apply, like other parts' do
    model = get_model('meraki_network_id' => 'N_1')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api(network_answers.except('/networks/N_1/wireless/ssids/0/trafficShaping/rules'))

    cfg = JSON.parse(model.get.to_cfg)
    _(cfg['wirelessSsids'][0]['l3FirewallRules']).must_equal({ 'rules' => [] })
    _(cfg['wirelessSsids'][0].keys).wont_include 'trafficShapingRules'
  end

  it 'hides secrets when remove_secret is set, and keeps flags' do
    cfg = expect_network('remove_secret' => true)

    _(cfg['wirelessSsids'][0]['psk']).must_equal '<secret hidden>'
    _(cfg['wirelessSsids'][0]['radiusServers'][0]).must_equal({ 'host' => '192.0.2.20', 'secret' => '<secret hidden>' })
    _(cfg['snmp']['communityString']).must_equal '<secret hidden>'
    _(cfg['wirelessSsids'][0]['authMode']).must_equal 'psk'
    _(cfg['wirelessSsids'][0]['radiusEnabled']).must_equal true
  end

  it 'backs up an organization without the last login of its administrators' do
    model = get_model('meraki_organization_id' => '100')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api(
      '/organizations/100'        => { 'id' => '100', 'name' => 'org' },
      '/organizations/100/admins' => [{ 'name' => 'admin', 'orgAccess' => 'full',
'lastActive' => '2024-01-01T00:00:00Z' }]
    )

    cfg = JSON.parse(model.get.to_cfg)
    _(cfg).must_equal({ 'admins'       => [{ 'name' => 'admin', 'orgAccess' => 'full' }],
                        'organization' => { 'id' => '100', 'name' => 'org' } })
  end

  it 'spaces the requests of all nodes' do
    model = get_model('meraki_organization_id' => '100', 'meraki_request_interval' => 5)
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api('/organizations/100' => { 'id' => '100' })
    waits = []
    @http.stubs(:sleep).with { |seconds| waits << seconds }

    model.get

    # five requests: the first may start at once, each of the others waits for its slot
    _(waits.size).must_be :>=, 4
    _(waits.max).must_be :>, 15
  end

  it 'spaces the requests by the default interval when meraki_request_interval is empty' do
    model = get_model('meraki_organization_id' => '100', 'meraki_request_interval' => '')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api('/organizations/100' => { 'id' => '100' })
    waits = []
    @http.stubs(:sleep).with { |seconds| waits << seconds }

    model.get

    _(waits.size).must_be :>=, 4
    _(waits.max).must_be :>, 0.5
    _(waits.max).must_be :<, 1.5
  end

  it 'waits and retries when the API rate limit is hit' do
    model = get_model('meraki_organization_id' => '100')
    limited = JSON.generate('errors' => ['API rate limit exceeded for organization'])
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    @http.expects(:get_http).with('/api/v1/organizations/100').times(3)
         .returns(limited).then.returns(limited).then.returns(JSON.generate('id' => '100'))

    _(JSON.parse(model.get.to_cfg)).must_equal({ 'organization' => { 'id' => '100' } })
  end

  it 'raises an error when the API rate limit is still hit after the retries' do
    model = get_model('meraki_organization_id' => '100')
    @http.stubs(:get_http).returns(JSON.generate('errors' => ['API rate limit exceeded for organization']))

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_equal 'Meraki API /organizations/100: API rate limit exceeded for organization'
  end

  it 'raises an error when the device is not in a network' do
    model = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api('/devices/Q2XX-XXXX-XXXX' => { 'serial' => 'Q2XX-XXXX-XXXX', 'networkId' => nil })

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_equal 'Meraki: Q2XX-XXXX-XXXX is not in a network'
  end

  it 'raises an error when the organization inventory does not know the device' do
    model = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    api('/devices/Q2XX-XXXX-XXXX'                     => { 'serial' => 'Q2XX-XXXX-XXXX', 'networkId' => 'N_1' },
        '/devices/Q2XX-XXXX-XXXX/managementInterface' => {})
    api(product_type('Q2XX-XXXX-XXXX', 'switch').merge('/organizations/100/devices?serials%5B%5D=Q2XX-XXXX-XXXX' => []))

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_equal 'Meraki: no product type for Q2XX-XXXX-XXXX in the organization inventory'
  end

  it 'raises an error when the API refuses a required request' do
    model = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    api('/devices/Q2XX-XXXX-XXXX' => { 'errors' => ['Invalid API key'] })

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_equal 'Meraki API /devices/Q2XX-XXXX-XXXX: Invalid API key'
  end

  it 'raises an error when an optional request fails for another reason' do
    model = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    api(
      '/devices/Q2XX-XXXX-XXXX'                     => { 'serial' => 'Q2XX-XXXX-XXXX', 'networkId' => 'N_1' },
      '/devices/Q2XX-XXXX-XXXX/managementInterface' => { 'errors' => ['Internal server error'] }
    )

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_match(/managementInterface: Internal server error/)
  end

  it 'retries when an answer is not JSON, as from a gateway in front of the API' do
    model = get_model('meraki_organization_id' => '100')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    @http.expects(:get_http).with('/api/v1/organizations/100').times(2)
         .returns('<html>502 Bad Gateway</html>').then.returns(JSON.generate('id' => '100'))

    _(JSON.parse(model.get.to_cfg)).must_equal({ 'organization' => { 'id' => '100' } })
  end

  it 'raises an error when the answer is still not JSON after the retries' do
    model = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    @http.stubs(:get_http).returns('')

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_match(/not JSON/)
  end

  it 'treats an answer without a body as not JSON' do
    model = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX')
    @http.stubs(:get_http).returns(nil)

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_match(/not JSON/)
  end

  it 'needs exactly one target variable' do
    err = _ { get_model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_match(/set exactly one of the variables/)

    both = get_model('meraki_serial' => 'Q2XX-XXXX-XXXX', 'meraki_network_id' => 'N_1')
    _ { both.get }.must_raise Oxidized::OxidizedError
  end

  it 'treats an empty variable as not set, as a CSV source gives for an unused column' do
    model = get_model('meraki_serial' => '', 'meraki_network_id' => '', 'meraki_organization_id' => '100')
    @http.stubs(:get_http).returns(JSON.generate(not_applicable))
    api('/organizations/100' => { 'id' => '100' })

    _(JSON.parse(model.get.to_cfg)).must_equal({ 'organization' => { 'id' => '100' } })
  end

  it 'refuses an identifier that could change the request path' do
    model = get_model('meraki_serial' => 'Q2XX/../../organizations')

    err = _ { model.get }.must_raise Oxidized::OxidizedError
    _(err.message).must_equal 'Meraki: meraki_serial has an unexpected format'
  end
end
