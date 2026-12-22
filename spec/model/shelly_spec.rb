require_relative 'model_helper'
require 'oxidized/input/http'

# Synthetic device, answering with hand-written responses based on the API
# documentation (https://shelly-api-docs.shelly.cloud/). These are no recordings
# of real devices.
class FakeShelly
  Response = Struct.new(:code, :body, :challenge) do
    def [](header)
      challenge if header == 'www-authenticate'
    end
  end

  DIGEST = 'Digest qop="auth", realm="shelly-test", nonce="60dc59c6", algorithm=SHA-256'.freeze
  BASIC = 'Basic realm="shelly-test"'.freeze

  attr_reader :requests, :authorizations

  # responses: path => object (JSON), String (raw body), Integer (HTTP status)
  # or a lambda returning one of these for the query parameters
  def initialize(responses, challenge: nil, username: 'admin', password: 'secret')
    @responses = responses
    @challenge = challenge
    @username = username
    @password = password
    @requests = []
    @authorizations = []
  end

  def request(uri, headers)
    @requests << uri.request_uri
    @authorizations << headers['Authorization']
    unless uri.path == '/shelly' || authorized?(uri, headers['Authorization'])
      return Response.new('401', '', @challenge)
    end

    answer = @responses.fetch(uri.path, 404)
    answer = answer.call(URI.decode_www_form(uri.query.to_s).to_h) if answer.is_a?(Proc)
    case answer
    when Integer then Response.new(answer.to_s, '')
    when String then Response.new('200', answer.b)
    else Response.new('200', JSON.generate(answer).b)
    end
  end

  private

  def authorized?(uri, authorization)
    case @challenge
    when nil then true
    when BASIC then authorization == "Basic #{["#{@username}:#{@password}"].pack('m0')}"
    else
      params = authorization.to_s.scan(/(\w+)="?([^",]+)"?/).to_h
      ha1 = Digest::SHA256.hexdigest("#{@username}:shelly-test:#{@password}")
      ha2 = Digest::SHA256.hexdigest("GET:#{uri.request_uri}")
      params['algorithm'] == 'SHA-256' && params['nc'] == '00000001' && params['response'] ==
        Digest::SHA256.hexdigest([ha1, '60dc59c6', params['nc'], params['cnonce'], 'auth', ha2].join(':'))
    end
  end
end

describe 'Model Shelly' do
  before(:each) do
    init_model_helper
    Oxidized::Node.any_instance.stubs(:resolve_input)
  end

  let(:gen1_info) { { 'type' => 'SHPLG-1', 'mac' => 'AABBCCDDEEFF', 'auth' => false, 'fw' => '1.14.0' } }
  let(:gen2_info) do
    { 'id' => 'shelly-test', 'mac' => 'AABBCCDDEEFF', 'gen' => 3, 'ver' => '1.7.5',
      'auth_en' => false, 'provision' => 'complete' }
  end

  def gen1(overrides = {})
    {
      '/shelly'           => gen1_info,
      '/settings'         => {
        'device'   => { 'type' => 'SHPLG-1', 'mac' => 'AABBCCDDEEFF' },
        'wifi_ap'  => { 'enabled' => false, 'ssid' => 'shelly-test', 'key' => 'ap-passphrase' },
        'wifi_sta' => { 'enabled' => true, 'ssid' => 'example', 'key' => '' },
        'mqtt'     => { 'enable' => true, 'server' => '192.0.2.10:1883', 'user' => 'mqtt-user' },
        'login'    => { 'enabled' => false, 'username' => 'admin' },
        'pin_code' => '123456',
        'cloud'    => { 'enabled' => false, 'connected' => true },
        'time'     => '12:34',
        'unixtime' => 1_700_000_000,
        'timezone' => 'Europe/Prague',
        'actions'  => { 'active' => false, 'names' => %w[out_on_url out_off_url] },
        'relays'   => [{ 'name' => 'Lamp', 'ison' => true, 'has_timer' => true, 'overpower' => false,
                         'default_state' => 'last', 'auto_off' => 60, 'power' => 5 }],
        'rollers'  => [{ 'maxtime' => 20, 'state' => 'open', 'power' => 12.5, 'is_valid' => true }],
        'meters'   => [{ 'power' => 3.5, 'total' => 42 }]
      },
      '/settings/actions' => {
        'actions' => { 'out_on_url' => [{ 'index' => 0, 'enabled' => true,
                                          'urls'  => ['http://user:pw@192.0.2.20/on?token=abc&id=1'] }] }
      }
    }.merge(overrides)
  end

  # Methods are the ones with a response, except the ones in the unsupported list
  def gen2(overrides = {}, unsupported = [])
    responses = {
      '/shelly'                         => gen2_info,
      '/rpc/Shelly.GetConfig'           => {
        'wifi'     => { 'ap' => { 'ssid' => 'shelly-test', 'is_open' => true } },
        'mqtt'     => { 'enable' => true, 'user' => 'mqtt-user', 'pass' => 'mqtt-pass' },
        'switch:0' => { 'id' => 0, 'name' => nil, 'auto_off' => true, 'auto_off_delay' => 60 },
        'sys'      => { 'device' => { 'name' => 'test' }, 'cfg_rev' => 10 }
      },
      '/rpc/Shelly.GetComponents'       => pages('components', bthome_components, 'cfg_rev' => 10),
      '/rpc/SensorAddon.GetPeripherals' => { 'digital_in' => { 'input:100' => { 'io' => 0 } } },
      '/rpc/Schedule.List'              => {
        'jobs' => [
          { 'id' => 2, 'timespec' => '0 0 9 * * *',
            'calls' => [{ 'method' => 'Switch.Set' }, { 'method' => 'BLE.Set' }] },
          { 'id' => 1, 'timespec' => '0 0 8 * * *', 'calls' => [] }
        ],
        'rev'  => 77
      },
      '/rpc/Webhook.List'               => {
        'hooks' => [{ 'id' => 1, 'cid' => 0, 'event' => 'switch.on', 'urls' => ['https://example.com/?api_key=abc'] }],
        'rev'   => 78
      },
      '/rpc/Script.List'                => {
        'scripts' => [{ 'id' => 1, 'name' => 'main', 'enable' => true, 'running' => true }]
      },
      '/rpc/Script.GetCode'             => code_chunks("let a = 1;\nprint(a);\n"),
      '/rpc/KVS.GetMany'                => pages('items', kvs_items),
      '/rpc/KVS.List'                   => { 'keys' => {}, 'rev' => 79 }
    }.merge(overrides)
    methods = responses.keys.grep(/\A\/rpc\//).map { |path| path.delete_prefix('/rpc/') } - unsupported
    { '/rpc/Shelly.ListMethods' => { 'methods' => methods } }.merge(responses)
  end

  def bthome_components
    [
      { 'key' => 'bthomesensor:202', 'config' => { 'id' => 202, 'obj_id' => 69 } },
      { 'key' => 'bthomedevice:200', 'config' => { 'id' => 200, 'addr' => '00:00:5e:00:53:01' },
        'attrs' => { 'model_id' => 8 }, 'status' => { 'rssi' => -60, 'battery' => 99 } },
      { 'key' => 'bthomesensor:200', 'config' => { 'id' => 200, 'obj_id' => 1 } }
    ]
  end

  def kvs_items
    {
      'mode'     => { 'etag' => 'etag-1', 'value' => 'auto' },
      'limits'   => { 'etag' => 'etag-2', 'value' => { 'max' => 21.5, 'list' => [3, 1, 2], 'on' => false } },
      'password' => { 'etag' => 'etag-3', 'value' => 'kvs-secret' }
    }
  end

  # Serves two entries per page
  def pages(collection, entries, extra = {})
    lambda do |query|
      offset = query['offset'].to_i
      page = entries.to_a[offset, 2]
      page = page.to_h if entries.is_a?(Hash)
      { collection => page, 'offset' => offset, 'total' => entries.size }.merge(extra)
    end
  end

  # Serves 8 bytes per chunk. The body is assembled as raw bytes, as a chunk may
  # end within a multibyte character.
  def code_chunks(code)
    lambda do |query|
      offset = query['offset'].to_i
      data = code.b.byteslice(offset, 8)
      left = code.bytesize - offset - data.bytesize
      "{\"data\":\"".b + data.gsub("\n", '\n').gsub('"', '\"') + "\",\"left\":#{left}}".b
    end
  end

  def fetch(responses, vars: {}, **device)
    @device = FakeShelly.new(responses, **device)
    node = Oxidized::Node.new(name: 'example.com', ip: '192.0.2.1', input: 'http', model: 'shelly',
                              username: 'user', password: 'secret', vars: vars)
    http = Oxidized::HTTP.new
    device = @device
    http.define_singleton_method(:make_request) { |uri, _ssl_verify, headers = {}, **| device.request(uri, headers) }
    node.model.input = http
    http.connect(node)
    node.model.get.to_cfg
  end

  def backup(...)
    JSON.parse(fetch(...))
  end

  def error_of(...)
    _ { fetch(...) }.must_raise(Oxidized::OxidizedError).message
  end

  describe 'Gen1' do
    it 'collects settings and actions without runtime state' do
      result = backup(gen1)
      config = result['configuration']

      _(result.keys).must_equal %w[device generation configuration actions]
      _(result['generation']).must_equal 1
      _(result['device']).must_equal gen1_info
      _(config.keys & %w[time unixtime meters]).must_be_empty
      _(config['timezone']).must_equal 'Europe/Prague'
      _(config['cloud']).must_equal({ 'enabled' => false })
      _(config['relays']).must_equal [{ 'auto_off' => 60, 'default_state' => 'last', 'name' => 'Lamp', 'power' => 5 }]
      _(config['rollers']).must_equal [{ 'maxtime' => 20 }]
      _(result['actions']['out_on_url'][0]['urls']).must_equal ['http://user:pw@192.0.2.20/on?token=abc&id=1']
    end

    it 'skips actions when the firmware does not support them' do
      responses = gen1
      responses['/settings'].delete('actions')

      _(backup(responses).has_key?('actions')).must_equal false
      _(@device.requests).must_equal %w[/shelly /settings]
    end

    it 'fails when supported actions cannot be fetched' do
      _(error_of(gen1('/settings/actions' => 500))).must_equal '/settings/actions: HTTP status 500'
    end

    it 'fails with incomplete settings' do
      _(error_of(gen1('/settings' => {}))).must_equal '/settings: incomplete configuration'
    end
  end

  describe 'Gen2+' do
    it 'collects all supported sections' do
      result = backup(gen2)

      _(result.keys).must_equal %w[device generation configuration dynamic_components sensor_addon_peripherals
                                   schedules webhooks scripts]
      _(result['generation']).must_equal 3
      _(result['device'].has_key?('provision')).must_equal false
      _(result['configuration']['sys']).must_equal({ 'device' => { 'name' => 'test' } })
      _(result['configuration']['switch:0']['auto_off_delay']).must_equal 60
      _(result['sensor_addon_peripherals']).must_equal({ 'digital_in' => { 'input:100' => { 'io' => 0 } } })
      _(result['webhooks'].map { |hook| hook['event'] }).must_equal ['switch.on']
    end

    it 'sorts schedules by id and keeps the order of their calls' do
      schedules = backup(gen2)['schedules']
      _(schedules.map { |job| job['id'] }).must_equal [1, 2]
      _(schedules[1]['calls'].map { |call| call['method'] }).must_equal %w[Switch.Set BLE.Set]
    end

    it 'only calls supported and read-only methods' do
      optional = %w[Shelly.GetComponents SensorAddon.GetPeripherals Schedule.List Webhook.List Script.List KVS.GetMany]
      result = backup(gen2({}, optional), vars: { 'shelly_include_kvs' => true })

      _(result.keys).must_equal %w[device generation configuration]
      _(@device.requests).must_equal %w[/shelly /rpc/Shelly.ListMethods /rpc/Shelly.GetConfig]
    end

    it 'fails when a supported section cannot be fetched' do
      %w[Shelly.GetConfig Shelly.GetComponents SensorAddon.GetPeripherals Schedule.List Webhook.List Script.List
         Script.GetCode].each do |method|
        _(error_of(gen2("/rpc/#{method}" => 500))).must_equal "/rpc/#{method}: HTTP status 500"
      end
    end
  end

  describe 'dynamic components' do
    it 'collects BTHome components from all pages, without status' do
      components = backup(gen2)['dynamic_components']

      _(components.keys).must_equal %w[bthomedevice:200 bthomesensor:200 bthomesensor:202]
      _(components['bthomedevice:200']).must_equal({ 'attrs'  => { 'model_id' => 8 },
                                                     'config' => { 'addr' => '00:00:5e:00:53:01', 'id' => 200 } })
      _(@device.requests.grep(/GetComponents/).size).must_equal 2
    end

    def error_with(pages)
      error_of(gen2('/rpc/Shelly.GetComponents' => ->(query) { pages.fetch(query['offset'].to_i) }))
    end

    it 'detects duplicate, incomplete and inconsistent downloads' do
      one, two = bthome_components
      page = { 'components' => [one], 'offset' => 0, 'total' => 2, 'cfg_rev' => 10 }

      _(error_with([page, page.merge('offset' => 1)])).must_match(/duplicate entry bthomesensor:202/)
      _(error_with([page, page.merge('offset' => 1, 'components' => [])])).must_match(/incomplete download/)
      _(error_with([page, page.merge('offset' => 1, 'total' => 3)])).must_match(/incomplete download/)
      _(error_with([page, page.merge('components' => [two])])).must_match(/unexpected response/)
      _(error_with([page, page.merge('offset' => 1, 'components' => [two], 'cfg_rev' => 11)]))
        .must_match(/configuration changed during download/)
    end

    it 'detects a change since the configuration has been read' do
      responses = gen2('/rpc/Shelly.GetComponents' => pages('components', [], 'cfg_rev' => 11))
      _(error_of(responses)).must_match(/configuration changed during download/)
    end

    it 'detects a page without pagination data' do
      _(error_with([{ 'components' => [], 'cfg_rev' => 10 }])).must_match(/unexpected response/)
    end
  end

  describe 'scripts' do
    let(:non_ascii) { "// Příliš žluťoučký kůň\nprint(\"ěščřžýáí\");\n" }

    it 'stores metadata and hash, but no code by default' do
      code = "let a = 1;\nprint(a);\n"
      _(backup(gen2)['scripts']).must_equal [{ 'enable' => true, 'id' => 1, 'name' => 'main',
                                               'sha256' => Digest::SHA256.hexdigest(code) }]
    end

    it 'downloads non-ASCII code with byte offsets' do
      result = backup(gen2('/rpc/Script.GetCode' => code_chunks(non_ascii)),
                      vars: { 'shelly_include_script_code' => true })
      script = result['scripts'].first

      _(script['code_lines']).must_equal non_ascii.lines
      _(script['sha256']).must_equal Digest::SHA256.hexdigest(non_ascii)
      _(@device.requests.grep(/GetCode/).last).must_match(/offset=#{non_ascii.bytesize / 8 * 8}\z/)
    end

    it 'detects invalid downloads' do
      [
        [{ 'data' => '', 'left' => 5 }, /incomplete download/],
        [{ 'data' => 'abc', 'left' => 5 }, /incomplete download/],
        [{ 'data' => 'abc', 'left' => -1 }, /incomplete download/],
        [->(query) { { 'data' => 'abc', 'left' => query['offset'] == '0' ? 5 : 0 } }, /incomplete download/],
        [{ 'data' => 'abc' }, /unexpected response/],
        ["{\"data\":\"\xC3\",\"left\":0}", /not valid UTF-8/]
      ].each do |response, message|
        _(error_of(gen2('/rpc/Script.GetCode' => response))).must_match message
      end
    end

    it 'keeps the metadata when the code cannot be read' do
      _(backup(gen2({}, ['Script.GetCode']))['scripts'])
        .must_equal [{ 'enable' => true, 'id' => 1, 'name' => 'main' }]
    end
  end

  describe 'KVS' do
    let(:vars) { { 'shelly_include_kvs' => true } }
    let(:values) { { 'limits' => kvs_items['limits']['value'], 'mode' => 'auto', 'password' => 'kvs-secret' } }

    it 'is not collected by default' do
      _(backup(gen2).has_key?('kvs')).must_equal false
      _(@device.requests.grep(/KVS/)).must_be_empty
    end

    it 'collects structured values from all pages' do
      _(backup(gen2, vars: vars)['kvs']).must_equal values
      _(@device.requests.grep(/KVS.GetMany/).size).must_equal 2
    end

    it 'supports items as array and firmware without pagination' do
      array = kvs_items.map { |key, item| { 'key' => key, **item } }
      _(backup(gen2('/rpc/KVS.GetMany' => pages('items', array)), vars: vars)['kvs']).must_equal values
      _(backup(gen2('/rpc/KVS.GetMany' => { 'items' => kvs_items }), vars: vars)['kvs']).must_equal values
    end

    it 'detects concurrent changes' do
      revision = 0
      responses = gen2('/rpc/KVS.List' => ->(_) { { 'keys' => {}, 'rev' => revision += 1 } })
      _(error_of(responses, vars: vars)).must_equal '/rpc/KVS.GetMany: data changed during download'
    end

    it 'detects incomplete and malformed items' do
      [{ 'items' => { 'a' => { 'value' => 1 } }, 'offset' => 0, 'total' => 0 },
       { 'items' => {}, 'offset' => 0, 'total' => 1 }].each do |page|
        _(error_of(gen2('/rpc/KVS.GetMany' => page), vars: vars)).must_match(/incomplete download/)
      end
      [{ 'items' => { 'a' => { 'etag' => 'x' } } }, { 'items' => { 'a' => 1 } }, { 'items' => nil }].each do |page|
        _(error_of(gen2('/rpc/KVS.GetMany' => page), vars: vars)).must_match(/unexpected response/)
      end
    end
  end

  describe 'authentication' do
    it 'uses SHA-256 Digest with the user admin for Gen2+' do
      info = gen2_info.merge('auth_en' => true)
      result = backup(gen2('/shelly' => info), challenge: FakeShelly::DIGEST)

      _(result['scripts'].size).must_equal 1
      _(@device.authorizations.compact.grep_v(/\ADigest username="admin"/)).must_be_empty
    end

    it 'uses Basic with the configured user for Gen1' do
      info = gen1_info.merge('auth' => true)
      result = backup(gen1('/shelly' => info), challenge: FakeShelly::BASIC, username: 'user')
      _(result['device']['auth']).must_equal true
    end

    it 'does not send credentials when authentication is disabled' do
      [gen1, gen2].each do |responses|
        fetch(responses)
        _(@device.authorizations.compact).must_be_empty
      end
    end

    it 'fails with a wrong password, without revealing it' do
      {
        gen1('/shelly' => gen1_info.merge('auth' => true))    => [FakeShelly::BASIC, '/settings'],
        gen2('/shelly' => gen2_info.merge('auth_en' => true)) => [FakeShelly::DIGEST, '/rpc/Shelly.ListMethods']
      }.each do |responses, (challenge, path)|
        message = error_of(responses, challenge: challenge, username: 'user', password: 'other')
        _(message).must_equal "#{path}: authentication failed"
        # One failed attempt only, as the devices throttle after too many
        _(@device.authorizations.compact.size).must_equal 1
      end
    end
  end

  describe 'malformed responses' do
    it 'reports invalid JSON without its content' do
      _(error_of(gen2('/rpc/Shelly.GetConfig' => '{"pass":"mqtt-pass"')))
        .must_equal '/rpc/Shelly.GetConfig: invalid JSON'
    end

    it 'reports RPC errors and unexpected structures' do
      {
        { 'code' => -114, 'message' => 'unavailable' } => /RPC error/,
        { 'error' => { 'code' => -114 } }              => /RPC error/,
        ['wifi']                                       => /unexpected response/,
        { 'wifi' => {} }                               => /incomplete configuration/
      }.each do |response, message|
        _(error_of(gen2('/rpc/Shelly.GetConfig' => response))).must_match message
      end
      _(error_of(gen2('/rpc/Schedule.List' => { 'rev' => 1 }))).must_match(/unexpected response/)
      _(error_of(gen2('/rpc/Webhook.List' => { 'hooks' => [{ 'cid' => 0 }] }))).must_match(/unexpected response/)
    end

    it 'rejects other devices' do
      _(error_of({ '/shelly' => { 'name' => 'other' } })).must_equal '/shelly: not a Shelly device'
      _(error_of({})).must_equal '/shelly: HTTP status 404'
    end
  end

  describe 'secrets' do
    it 'keeps the values of the device by default' do
      _(backup(gen1)['configuration']['wifi_ap']['key']).must_equal 'ap-passphrase'
      _(backup(gen2)['configuration']['mqtt']['pass']).must_equal 'mqtt-pass'
    end

    it 'hides secrets when remove_secret is set' do
      Oxidized.config.vars.remove_secret = true
      result = backup(gen1)
      config = result['configuration']
      _(config['wifi_ap']['key']).must_equal '<secret hidden>'
      _(config['wifi_sta']['key']).must_equal ''
      _(config['pin_code']).must_equal '<secret hidden>'
      _(config['mqtt']['user']).must_equal 'mqtt-user'
      _(result['actions']['out_on_url'][0]['urls'])
        .must_equal ['http://<secret hidden>@192.0.2.20/on?token=<secret hidden>&id=1']

      result = backup(gen2, vars: { 'shelly_include_kvs' => true })
      _(result['configuration']['mqtt']['pass']).must_equal '<secret hidden>'
      _(result['webhooks'][0]['urls']).must_equal ['https://example.com/?api_key=<secret hidden>']
      _(result['kvs']).must_equal({ 'limits' => kvs_items['limits']['value'], 'mode' => 'auto',
                                  'password' => '<secret hidden>' })
      _(result['dynamic_components'].keys).must_include 'bthomedevice:200'
    end

    it 'handles nested structures, flags and names of KVS items' do
      Oxidized.config.vars.remove_secret = true
      calls = [
        { 'method' => 'KVS.Set', 'params' => { 'key' => 'mode', 'value' => 'auto' } },
        { 'method' => 'KVS.Set', 'params' => { 'key' => 'auth_token', 'value' => 'abc' } },
        { 'method' => 'Wifi.SetConfig', 'params' => { 'config' => { 'sta' => { 'pass' => 'abc' } } } },
        { 'method' => 'Test', 'params' => { 'key1' => true, 'component_key' => 'cover:0', 'compass' => 'north' } }
      ]
      jobs = backup(gen2('/rpc/Schedule.List' => { 'jobs' => [{ 'id' => 1, 'calls' => calls }] }))['schedules']

      _(jobs[0]['calls'].map { |call| call['params'] }).must_equal [
        { 'key' => 'mode', 'value' => 'auto' },
        { 'key' => 'auth_token', 'value' => '<secret hidden>' },
        { 'config' => { 'sta' => { 'pass' => '<secret hidden>' } } },
        { 'compass' => 'north', 'component_key' => 'cover:0', 'key1' => true }
      ]
    end
  end

  it 'does not change with key order, runtime state and revisions' do
    first = gen2
    second = gen2(
      '/rpc/Shelly.GetConfig'     => first['/rpc/Shelly.GetConfig'].to_a.reverse.to_h.merge(
        'sys' => { 'cfg_rev' => 20, 'device' => { 'name' => 'test' } }
      ),
      '/rpc/Shelly.GetComponents' => pages('components', bthome_components.reverse, 'cfg_rev' => 20),
      '/rpc/Script.List'          => {
        'scripts' => [{ 'running' => false, 'enable' => true, 'name' => 'main', 'id' => 1 }]
      },
      '/rpc/Schedule.List'        => { 'jobs' => first['/rpc/Schedule.List']['jobs'].reverse, 'rev' => 1 }
    )
    output = fetch(first)

    _(fetch(second)).must_equal output
    _(output).must_match(/\A{\n  "device": {\n    "auth_en": false,\n/)
    _(output).must_match(/}\n\z/)
  end
end
