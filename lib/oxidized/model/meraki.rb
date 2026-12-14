# Cisco Meraki model for Oxidized, based on the Dashboard API v1.
#
# Meraki devices are configured in the Dashboard, not on the device, so there
# is no CLI to read. This model reads the configuration from the Dashboard
# API with the "http" input and stores it as one document per node: one line
# per setting, or JSON with the variable meraki_format.
#
# A node is a device, a network or an organization, chosen by exactly one of
# the variables meraki_serial, meraki_network_id and meraki_organization_id.
# See docs/Model-Notes/Meraki.md.

require 'json'

class Meraki < Oxidized::Model
  using Refinements

  API = '/api/v1'.freeze
  # Values of these keys are hidden when remove_secret is set
  SECRET_KEY = /psk|passphrase|password|secret|community|privatekey|sharedkey|apikey/i
  # State rather than configuration: it changes without anyone changing the
  # configuration, so storing it would produce a new version on every run
  STATE_KEYS = %w[configurationUpdatedAt lanIp url details lastActive availableVersions lastUpgrade].freeze
  # An endpoint that does not apply to this device or network answers with
  # such an error; that part of the configuration is then left out
  NOT_APPLICABLE = /unsupported|not supported|only supported|not found|not enabled|does not support/i
  RATE_LIMIT = /rate limit/i
  # Retries of one request, for the rate limit and for an answer that is not JSON
  RATE_LIMIT_RETRIES = 5
  # The API limit is per organization and shared with every other user of
  # the API, while Oxidized fetches many nodes at once: requests of all
  # nodes are spaced by this many seconds (variable meraki_request_interval)
  REQUEST_INTERVAL = 0.2
  THROTTLE = { mutex: Mutex.new, next: 0.0 } # rubocop:disable Style/MutableConstant
  # A list of objects is shown by this key instead of its position in the
  # flat format, when every object has it and it is unique in the list
  LIST_KEYS = %w[portId number serial id name].freeze
  ID_FORMAT = {
    'meraki_serial'          => /\A[A-Za-z0-9-]+\z/,
    'meraki_network_id'      => /\A[A-Za-z0-9_]+\z/,
    'meraki_organization_id' => /\A[0-9]+\z/
  }.freeze

  # The lambdas below run in the context of the http input (instance_exec),
  # like the command itself, so that they can call get_http.

  # GET one API path and return the parsed answer. The http input only gives
  # the body, so an error is recognised by the {"errors": [...]} answer.
  # When optional, an endpoint that does not apply returns nil.
  fetch = lambda do |path, optional|
    tries = 0
    # A CSV source gives an unused column as an empty string
    interval = vars(:meraki_request_interval).to_s
    interval = interval.empty? ? REQUEST_INTERVAL : interval.to_f
    loop do
      wait = THROTTLE[:mutex].synchronize do
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        start = [THROTTLE[:next], now].max
        THROTTLE[:next] = start + interval
        start - now
      end
      sleep wait if wait.positive?
      body = get_http("#{API}#{path}")
      begin
        # An answer without a body gives nil
        data = JSON.parse(body.to_s)
      rescue JSON::ParserError
        # A gateway error in front of the API answers without JSON: try again
        if tries < RATE_LIMIT_RETRIES
          tries += 1
          sleep tries
          next
        end
        raise Oxidized::OxidizedError,
              "Meraki API #{path}: the answer is not JSON (redirects are not followed, " \
              "set meraki_api_host to the API host of your region)"
      end
      errors = data.is_a?(Hash) && data.keys == ['errors'] ? Array(data['errors']).join('; ') : nil
      break data unless errors

      if errors.match?(RATE_LIMIT) && tries < RATE_LIMIT_RETRIES
        tries += 1
        sleep tries
        next
      end
      break nil if optional && errors.match?(NOT_APPLICABLE)

      raise Oxidized::OxidizedError, "Meraki API #{path}: #{errors}"
    end
  end

  # Drop state, hide secrets and sort the keys, so that the document only
  # changes when the configuration does
  clean = lambda do |data, hide|
    case data
    when Hash
      data.except(*STATE_KEYS).sort.to_h do |key, value|
        if hide && key.match?(SECRET_KEY) && value.is_a?(String) && !value.empty?
          [key, '<secret hidden>']
        else
          [key, clean.call(value, hide)]
        end
      end
    when Array
      data.map { |value| clean.call(value, hide) }
    else
      data
    end
  end

  # One line per setting, "path = value", for a diff that reads on its own
  flatten = lambda do |data, path, lines|
    case data
    when Hash
      data.each { |key, value| flatten.call(value, path.empty? ? key : "#{path}.#{key}", lines) }
      lines << "#{path} = {}" if data.empty? && !path.empty?
    when Array
      if data.empty? || data.none? { |value| value.is_a?(Hash) || value.is_a?(Array) }
        lines << "#{path} = #{JSON.generate(data)}"
      else
        key = LIST_KEYS.find do |name|
          ids = data.map { |value| value.is_a?(Hash) ? value[name] : nil }
          ids.none?(&:nil?) && ids.uniq.size == ids.size
        end
        data.each_with_index do |value, index|
          flatten.call(value, "#{path}[#{key ? value[key] : index}]", lines)
        end
      end
    else
      lines << "#{path} = #{JSON.generate(data)}"
    end
    lines
  end

  device = lambda do |serial|
    base = "/devices/#{serial}"
    cfg = { 'device' => instance_exec(base, false, &fetch) }
    cfg['managementInterface'] = instance_exec("#{base}/managementInterface", true, &fetch)
    # The device itself does not tell its product type; the inventory of its
    # organization does
    network_id = cfg['device']['networkId'].to_s
    raise Oxidized::OxidizedError, "Meraki: #{serial} is not in a network" if network_id.empty?

    net = instance_exec("/networks/#{network_id}", false, &fetch)
    query = URI.encode_www_form('serials[]' => serial)
    inventory = instance_exec("/organizations/#{net['organizationId']}/devices?#{query}", false, &fetch)
    product = Array(inventory).first.to_h['productType'].to_s
    # Without the product type the switch or wireless settings would be left
    # out, and the stored config would look as if they had been removed
    if product.empty?
      raise Oxidized::OxidizedError, "Meraki: no product type for #{serial} in the organization inventory"
    end

    cfg['device'] = cfg['device'].merge('productType' => product)
    case product
    when 'switch'
      cfg['switchPorts'] = instance_exec("#{base}/switch/ports", false, &fetch)
      cfg['switchRoutingInterfaces'] = instance_exec("#{base}/switch/routing/interfaces", true, &fetch)
      cfg['switchRoutingStaticRoutes'] = instance_exec("#{base}/switch/routing/staticRoutes", true, &fetch)
    when 'wireless'
      cfg['wirelessRadioSettings'] = instance_exec("#{base}/wireless/radio/settings", true, &fetch)
    end
    cfg
  end

  network = lambda do |id|
    base = "/networks/#{id}"
    net = instance_exec(base, false, &fetch)
    cfg = { 'network' => net }
    {
      'settings'         => 'settings',
      'snmp'             => 'snmp',
      'syslogServers'    => 'syslogServers',
      'alertsSettings'   => 'alerts/settings',
      'groupPolicies'    => 'groupPolicies',
      'firmwareUpgrades' => 'firmwareUpgrades',
      'vlanProfiles'     => 'vlanProfiles'
    }.each { |name, path| cfg[name] = instance_exec("#{base}/#{path}", true, &fetch) }

    # The devices of the network, so that an added or removed device shows
    # up as a change. Each device has its own node for its configuration.
    query = URI.encode_www_form('networkIds[]' => id, 'perPage' => 1000)
    devices = instance_exec("/organizations/#{net['organizationId']}/devices?#{query}", false, &fetch)
    cfg['devices'] = devices.map { |d| d.slice('serial', 'name', 'model', 'mac', 'productType', 'tags') }
                            .sort_by { |d| d['serial'].to_s }

    products = Array(net['productTypes'])
    if products.include?('wireless')
      cfg['wirelessSettings'] = instance_exec("#{base}/wireless/settings", true, &fetch)
      cfg['wirelessRfProfiles'] = instance_exec("#{base}/wireless/rfProfiles", true, &fetch)
      cfg['wirelessSsids'] = instance_exec("#{base}/wireless/ssids", false, &fetch).map do |ssid|
        next ssid unless ssid['enabled']

        ssid_base = "#{base}/wireless/ssids/#{ssid['number']}"
        ssid.merge({
          'l3FirewallRules'     => instance_exec("#{ssid_base}/firewall/l3FirewallRules", true, &fetch),
          'trafficShapingRules' => instance_exec("#{ssid_base}/trafficShaping/rules", true, &fetch)
        }.compact)
      end
    end
    if products.include?('switch')
      %w[settings stp mtu dhcpServerPolicy accessControlLists accessPolicies qosRules
         stormControl portSchedules linkAggregations].each do |part|
        cfg["switch#{part[0].upcase}#{part[1..]}"] = instance_exec("#{base}/switch/#{part}", true, &fetch)
      end
    end
    cfg
  end

  organization = lambda do |id|
    base = "/organizations/#{id}"
    cfg = { 'organization' => instance_exec(base, false, &fetch) }
    %w[admins loginSecurity saml snmp].each do |part|
      cfg[part] = instance_exec("#{base}/#{part}", true, &fetch)
    end
    cfg
  end

  cmd(lambda do
    # A CSV source gives an unused column as an empty string
    targets = ID_FORMAT.keys.reject { |name| vars(name).to_s.empty? }
    unless targets.size == 1
      raise Oxidized::OxidizedError,
            "Meraki: set exactly one of the variables #{ID_FORMAT.keys.join(', ')}"
    end
    target = targets.first
    id = vars(target).to_s
    raise Oxidized::OxidizedError, "Meraki: #{target} has an unexpected format" unless id.match?(ID_FORMAT[target])

    cfg = case target
          when 'meraki_serial' then instance_exec(id, &device)
          when 'meraki_network_id' then instance_exec(id, &network)
          else instance_exec(id, &organization)
          end
    cfg = clean.call(cfg.compact, vars(:remove_secret))
    case vars(:meraki_format).to_s
    when '', 'flat' then flatten.call(cfg, '', []).join("\n") + "\n"
    when 'json' then JSON.pretty_generate(cfg) + "\n"
    else raise Oxidized::OxidizedError, 'Meraki: meraki_format must be flat or json'
    end
  end)

  cfg :http do
    # The Dashboard API is HTTPS only, and it is not on the device
    @secure = true
    host = vars(:meraki_api_host).to_s
    @host = host.empty? ? 'api.meraki.com' : host
    @headers['Authorization'] = "Bearer #{@node.auth[:password]}"
    @headers['Accept'] = 'application/json'
  end
end
