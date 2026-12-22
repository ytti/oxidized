require 'digest'
require 'json'

class Shelly < Oxidized::Model
  class ShellyError < Oxidized::OxidizedError; end

  # Reads the configuration through the local HTTP API of the device. The block
  # performs a GET request for the given path and returns the HTTP response.
  class Collector
    # Runtime state mixed into the configuration returned by Gen1 devices
    GEN1_STATE = %w[time unixtime meters sleep_time].freeze
    GEN1_CHANNEL_STATE = %w[ison has_timer timer_started timer_duration timer_remaining overpower].freeze
    GEN1_ROLLER_STATE = %w[state power is_valid].freeze

    def self.parse(path, response)
      name = path.split('?').first
      raise ShellyError, "#{name}: authentication failed" if response.code == '401'
      raise ShellyError, "#{name}: HTTP status #{response.code}" unless response.code == '200'

      data = JSON.parse(response.body.to_s)
      raise ShellyError, "#{name}: unexpected response" unless data.is_a?(Hash)
      raise ShellyError, "#{name}: RPC error" if data.has_key?('error') || data.keys.sort == %w[code message]

      data
    rescue JSON::ParserError
      # The message of the parser may contain parts of the configuration
      raise ShellyError, "#{name}: invalid JSON"
    end

    def initialize(device, script_code: false, kvs: false, &request)
      @device = device
      @script_code = script_code
      @kvs = kvs
      @request = request
    end

    def run
      generation = @device.fetch('gen', 1)
      sections = { 'device' => @device.except('provision'), 'generation' => generation }
      sections.merge(generation == 1 ? gen1 : gen2)
    end

    private

    def gen1
      config = get('/settings')
      raise ShellyError, '/settings: incomplete configuration' unless config['device'].is_a?(Hash)

      GEN1_STATE.each { |key| config.delete(key) }
      config['cloud']&.delete('connected')
      config.values_at('relays', 'lights', 'rollers').flatten.compact.each do |channel|
        GEN1_CHANNEL_STATE.each { |key| channel.delete(key) }
      end
      config['rollers']&.each { |roller| GEN1_ROLLER_STATE.each { |key| roller.delete(key) } }

      sections = { 'configuration' => config }
      sections['actions'] = get('/settings/actions', 'actions', Hash) if config.has_key?('actions')
      sections
    end

    def gen2
      @methods = get('/rpc/Shelly.ListMethods', 'methods', Array)
      config = get('/rpc/Shelly.GetConfig')
      raise ShellyError, '/rpc/Shelly.GetConfig: incomplete configuration' unless config['sys'].is_a?(Hash)

      revision = config['sys'].delete('cfg_rev')
      sections = { 'configuration' => config }
      sections['dynamic_components'] = components(revision) if supports?('Shelly.GetComponents')
      if supports?('SensorAddon.GetPeripherals')
        sections['sensor_addon_peripherals'] = get('/rpc/SensorAddon.GetPeripherals')
      end
      sections['schedules'] = list('Schedule.List', 'jobs') if supports?('Schedule.List')
      sections['webhooks'] = list('Webhook.List', 'hooks') if supports?('Webhook.List')
      sections['scripts'] = scripts if supports?('Script.List')
      sections['kvs'] = kvs if @kvs && supports?('KVS.GetMany')
      sections
    end

    # Components created by the user (BTHome, virtual...), which
    # Shelly.GetConfig does not return
    def components(revision)
      components = {}
      params = { dynamic_only: true, include: '["config"]' }
      each_page('Shelly.GetComponents', 'components', params) do |page|
        revision ||= page['cfg_rev']
        invalid!('Shelly.GetComponents', 'configuration changed during download') unless page['cfg_rev'] == revision

        page['components'].each do |component|
          add('Shelly.GetComponents', components, component, 'key') { component.slice('config', 'attrs') }
        end
      end
      components
    end

    def scripts
      list('Script.List', 'scripts').map do |script|
        script.delete('running')
        next script unless supports?('Script.GetCode')

        code = script_code(script['id'])
        script['sha256'] = Digest::SHA256.hexdigest(code)
        script['code_lines'] = code.lines if @script_code
        script
      end
    end

    # The offset is in bytes and a chunk may end within a multibyte character
    def script_code(id)
      code = String.new(encoding: Encoding::BINARY)
      size = nil
      loop do
        chunk = get("/rpc/Script.GetCode?id=#{id}&offset=#{code.bytesize}")
        data, left = chunk.values_at('data', 'left')
        invalid!('Script.GetCode') unless data.is_a?(String) && left.is_a?(Integer)

        code << data.b
        size ||= code.bytesize + left
        if left.negative? || code.bytesize + left != size || (data.empty? && left.positive?)
          invalid!('Script.GetCode', 'incomplete download')
        end
        break if left.zero?
      end
      code.force_encoding(Encoding::UTF_8)
      invalid!('Script.GetCode', 'source code is not valid UTF-8') unless code.valid_encoding?

      code
    end

    def kvs
      items = {}
      revision = kvs_revision
      each_page('KVS.GetMany', 'items') do |page|
        # The API documents an object, but its example shows an array
        entries = page['items']
        entries = entries.map { |key, item| { 'key' => key, **item } if item.is_a?(Hash) } if entries.is_a?(Hash)
        entries.each do |item|
          add('KVS.GetMany', items, item, 'key') { item.fetch('value') { invalid!('KVS.GetMany') } }
        end
      end
      invalid!('KVS.GetMany', 'data changed during download') unless kvs_revision == revision

      items
    end

    def kvs_revision
      get('/rpc/KVS.List', 'rev', Integer) if supports?('KVS.List')
    end

    def each_page(method, collection, params = {})
      offset = 0
      total = nil
      loop do
        page = get("/rpc/#{method}?#{URI.encode_www_form(params.merge(offset: offset))}")
        entries = page[collection]
        invalid!(method) unless entries.is_a?(Array) || entries.is_a?(Hash)

        # Old firmware returns all KVS items at once, or fails if there are too many
        unpaged = method == 'KVS.GetMany' && !page.has_key?('offset') && !page.has_key?('total')
        page.merge!('offset' => 0, 'total' => entries.size) if unpaged
        total ||= page['total']
        invalid!(method) unless total.is_a?(Integer) && page['offset'] == offset

        offset += entries.size
        if page['total'] != total || offset > total || (entries.empty? && offset < total)
          invalid!(method, 'incomplete download')
        end

        yield page
        break if offset == total
      end
    end

    # Collection without pagination, as an array of objects with an id
    def list(method, collection)
      entries = {}
      get("/rpc/#{method}", collection, Array).each { |entry| add(method, entries, entry, 'id') { entry } }
      entries.sort.map(&:last)
    end

    def add(method, entries, entry, id_name)
      id = entry[id_name] if entry.is_a?(Hash)
      invalid!(method) unless id.is_a?(id_name == 'id' ? Integer : String)
      invalid!(method, "duplicate entry #{id}") if entries.has_key?(id)

      entries[id] = yield
    end

    def get(path, key = nil, type = nil)
      data = self.class.parse(path, @request.call(path))
      return data unless key

      raise ShellyError, "#{path}: unexpected response" unless data[key].is_a?(type)

      data[key]
    end

    def supports?(method)
      @methods.include?(method)
    end

    def invalid!(method, reason = 'unexpected response')
      raise ShellyError, "/rpc/#{method}: #{reason}"
    end
  end

  SECRET_NAME = /\A(?:key\d*|psk|pin_code|ha1|rec_key_enc|(?:.*[._-])?pass|
                 .*(?:passwd|password|passphrase|secret|token)|
                 .*(?:access|api|auth|encryption|private|tx)_?key)\z/ix
  SECRET_HIDDEN = '<secret hidden>'.freeze

  collect = lambda do
    options = { script_code: vars(:shelly_include_script_code), kvs: vars(:shelly_include_kvs) }
    Collector.new(@device, **options) { |path| perform_http_request(path) }.run
  end

  cmd :secret do |sections|
    hide_secrets(sections)
  end

  cmd collect do |sections|
    JSON.pretty_generate(sections.transform_values { |section| sort_keys(section) }) + "\n"
  end

  cfg :http do
    # /shelly never requires authentication
    @device = Collector.parse('/shelly', perform_http_request('/shelly'))
    raise ShellyError, '/shelly: not a Shelly device' unless @device['mac']

    if @device['auth'] || @device['auth_en']
      # admin is the only user of Gen2+ devices
      @username = @device.has_key?('gen') ? 'admin' : @node.auth[:username]
      @password = @node.auth[:password]
    end
  end

  private

  def sort_keys(value)
    case value
    when Hash then value.sort.to_h { |key, item| [key, sort_keys(item)] }
    when Array then value.map { |item| sort_keys(item) }
    else value
    end
  end

  def hide_secrets(value)
    case value
    when Hash
      value.to_h { |name, item| [name, secret?(value, name) ? hide_value(item) : hide_secrets(item)] }
    when Array then value.map { |item| hide_secrets(item) }
    when String then hide_url_secrets(value)
    else value
    end
  end

  def secret?(object, name)
    # Parameters of KVS.Set in schedules: "key" is the name of the item
    if object.has_key?('key') && object.has_key?('value')
      return false if name == 'key'

      name = object['key'] if name == 'value'
    end
    name.to_s.match?(SECRET_NAME)
  end

  # Keep empty values and flags, they only tell if a secret is configured
  def hide_value(value)
    [nil, true, false, '', [], {}].include?(value) ? value : SECRET_HIDDEN
  end

  def hide_url_secrets(string)
    string.gsub(/:\/\/[^\/?#\s"'`]+@/, "://#{SECRET_HIDDEN}@")
          .gsub(/(?<=[?&])[\w.-]+=[^&#\s"'`]+/) do |parameter|
      name = parameter.split('=').first
      name.match?(SECRET_NAME) ? "#{name}=#{SECRET_HIDDEN}" : parameter
    end
  end
end
