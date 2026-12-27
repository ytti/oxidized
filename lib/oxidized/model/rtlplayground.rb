class RTLPlayground < Oxidized::Model
  using Refinements

  # RTLPlayground, for RTL8372/RTL8373-based switches

  comment '# '

  cmd '/information.json' do |json|
    info = JSON.parse(json)
    keys = %w[hw_ver pcb_ver sw_ver build_date mac_address flash_size] +
           info.keys.select { |key| key.start_with?('sfp_slot_') }.sort
    keys.filter_map do |key|
      comment "#{key}: #{info[key].squeeze(' ').strip}\n" if info[key]
    end.join
  end

  cmd '/config'

  cmd '/cmd_log' do |cfg|
    next '' if cfg.strip.empty?

    comment("Unsaved configuration changes\n") + cfg
  end

  cmd :secret do |cfg|
    cfg.gsub(/^([ \t]*passwd[ \t]+).*/, '\1<secret hidden>')
  end

  cfg :http do
    # The firmware decodes %XX in the password, but not +
    password = URI.encode_www_form_component(@node.auth[:password].to_s)
                  .gsub('+', '%20')
    response = post_http_response(
      '/login', "pwd=#{password}",
      'Content-Type' => 'application/x-www-form-urlencoded'
    )
    cookie = response['set-cookie']&.[](/session=[^;]+/)
    raise Oxidized::OxidizedError, 'RTLPlayground login failed' unless cookie

    @headers['Cookie'] = cookie
  end
end
