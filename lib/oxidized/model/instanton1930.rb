require 'erb'
require 'openssl'

class InstantOn1930 < Oxidized::Model
  using Refinements

  # HPE Networking Instant On 1930 (formerly Aruba Instant On) switches have
  # no CLI. The startup-config is downloaded through the web interface.

  comment '! '

  class LoginError < Oxidized::OxidizedError; end
  class DownloadError < Oxidized::OxidizedError; end

  ENCRYPTION_PATH = '/device/wcd?%7BEncryptionSetting%7D'.freeze
  LOGIN_PATH      = '/hpe/config/system.xml?action=login&'.freeze
  DOWNLOAD_PATH   = '/hpe/http_download?action=3&ssd=4'.freeze
  LOGOUT_PATH     = '/System.xml?action=logout'.freeze

  def self.encryption_setting(xml)
    {
      encrypt: xml[/<passwEncryptEnable>(\d)<\/passwEncryptEnable>/, 1] == '1',
      key:     xml[/<rsaPublicKey>(.*?)<\/rsaPublicKey>/m, 1].to_s.delete("\r"),
      token:   xml[/<loginToken>(.*?)<\/loginToken>/, 1].to_s
    }
  end

  def self.config?(body)
    body.to_s.start_with?('config-file-header')
  end

  # Same as the login form of the web interface: with password encryption
  # enabled, the credentials are RSA (PKCS#1 v1.5) encrypted and hex encoded.
  def self.login_query(setting, username, password)
    user = ERB::Util.url_encode(username)
    pass = ERB::Util.url_encode(password)
    return "user=#{user}&password=#{pass}&ssd=true&" unless setting[:encrypt]

    plain = "user=#{user}&password=#{pass}&ssd=true&token=#{setting[:token]}&"
    key = OpenSSL::PKey::RSA.new(setting[:key])
    "cred=#{key.public_encrypt(plain).unpack1('H*')}"
  end

  # Runs in the context of the http input
  cfg_cb = lambda do
    agent = Mechanize.new
    begin
      setting = InstantOn1930.encryption_setting(agent.get(get_uri(ENCRYPTION_PATH)).body)
      query = InstantOn1930.login_query(setting, @node.auth[:username], @node.auth[:password])
      status = agent.get(get_uri(LOGIN_PATH + query)).body[/<statusString>(.*?)<\/statusString>/, 1]
      raise LoginError, "login failed: #{status.inspect}" unless status == 'OK'

      config = agent.get(get_uri(DOWNLOAD_PATH)).body
      # On error the switch answers 200 with an HTML error page
      raise DownloadError, 'download failed: no startup-config received' unless InstantOn1930.config?(config)

      config
    ensure
      agent.get(get_uri(LOGOUT_PATH)) if status == 'OK'
    end
  rescue LoginError, DownloadError, Mechanize::ResponseCodeError => e
    logger.warn "#{@node.name}: #{e.message}"
    false
  end

  cmd cfg_cb

  cmd :secret do |cfg|
    cfg.gsub! /^(snmp-server community).*/, '\\1 <configuration removed>'
    cfg.gsub! /^(username \S+ password encrypted) \S+(.*)/, '\\1 <secret hidden>\\2'
    cfg.gsub! /^(enable password level \d+ encrypted) \S+/, '\\1 <secret hidden>'
    cfg.gsub! /^(encrypted radius-server key).*/, '\\1 <configuration removed>'
    cfg.gsub! /^(encrypted radius-server host .+ key) \S+(.*)/, '\\1 <secret hidden>\\2'
    cfg.gsub! /^(encrypted tacacs-server key).*/, '\\1 <secret hidden>'
    cfg.gsub! /^(encrypted tacacs-server host .+ key) \S+(.*)/, '\\1 <secret hidden>\\2'
    cfg
  end

  cfg :http do
    # HTTPS does not work: the switch ends TLS connections without
    # close_notify, which OpenSSL 3 reports as an error.
    @secure = false
    require 'mechanize'
  rescue LoadError
    raise Oxidized::OxidizedError, 'mechanize not found: sudo gem install mechanize'
  end
end
