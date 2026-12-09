require 'net/http'
require 'openssl'

class Mimosa < Oxidized::Model
  using Refinements

  # Mimosa C5x / C5c / B11 via HTTPS/HTTP web backup endpoint (uses stdlib Net::HTTP)
  comment '# '

  cfg_cb = lambda do
    ip = @node.ip
    pwd = @node.auth[:password]
    user = @node.auth[:username] || 'configure'

    body = nil
    [true, false].each do |use_ssl|
      http = Net::HTTP.new(ip, use_ssl ? 443 : 80)
      http.open_timeout = 10
      http.read_timeout = 15
      if use_ssl
        http.use_ssl = true
        http.verify_mode = OpenSSL::SSL::VERIFY_NONE
      end

      login_req = Net::HTTP::Post.new('/?q=index.login&mimosa_ajax=1')
      login_req.set_form_data('username' => user, 'password' => pwd)
      login_res = http.request(login_req)
      cookies = login_res.get_fields('set-cookie')
      next unless cookies && !cookies.empty?

      cfg_req = Net::HTTP::Get.new('/?q=preferences.configure&mimosa_action=download')
      cfg_req['Cookie'] = cookies.map { |c| c.split(';').first }.join('; ')
      cfg_res = http.request(cfg_req)

      if cfg_res.is_a?(Net::HTTPSuccess) && cfg_res.body&.include?('<Device>')
        body = cfg_res.body
        break
      end
    rescue StandardError
      next
    end

    raise Oxidized::OxidizedError, "Mimosa web backup failed for #{ip}" unless body

    body
  end

  cmd :secret do |cfg|
    cfg.gsub! /("(?:authentication|privacy)Password":)"[^"]+"/, '\1"<secret hidden>"'
    cfg.gsub! /^(\s*\w*Password=).+/, '\1<secret hidden>'
    cfg
  end

  cmd cfg_cb do |cfg|
    cfg
  end

  cfg :http do
    @username = @node.auth[:username]
    @password = @node.auth[:password]
  end
end
