class NetgearHTTP < Oxidized::Model
  using Refinements

  # Netgear Smart Managed Pro switches without CLI access (e.g. XS712Tv2).
  # The text configuration is exported through the web interface.

  comment '!'

  class LoginError < Oxidized::OxidizedError; end

  LOGIN_PATH  = '/v1/base/cheetah_login.html'.freeze
  EXPORT_PAGE = '/v1/HTTPFileUpload.html'.freeze
  LOGOUT_PATH = '/v1/base/status.html'.freeze
  MAIN_PAGE   = '/v1/base/web_main.html'.freeze

  # Form of "Maintenance > Export > HTTP File Export", file type
  # "Text Configuration". The answer redirects to the file.
  EXPORT_FORM = {
    'v_1_1_1'           => 'HTTP',
    'v_1_1_2'           => 'startup-config',
    'v_1_2_1'           => 'Text Configuration',
    'v_1_3_2'           => 'image1',
    'v_1_4_1'           => 'startup-config',
    'v_1_4_2'           => 'startup-config',
    'v_1_5_1'           => '1',
    'submit_flag'       => '8',
    'submit_target'     => 'HTTPFileUpload.html',
    'err_flag'          => '0',
    'err_msg'           => '',
    'clazz_information' => 'HTTPFileUpload.html'
  }.freeze

  # The web interface reports errors in the hidden field err_msg
  def self.page_error(html)
    html[/NAME="err_msg"[^>]*VALUE="([^"]+)"/i, 1]&.strip
  end

  # Runs in the context of the http input
  cfg_cb = lambda do
    agent = Mechanize.new
    begin
      agent.get(get_uri('/'))
      agent.post(get_uri(LOGIN_PATH),
                 'pwd' => @node.auth[:password], 'err_flag' => '0', 'err_msg' => '', 'submt' => '')
      logged_in = agent.cookie_jar.any? { |cookie| cookie.name == 'SID' }
      raise LoginError, 'login failed' unless logged_in

      # Pages answer 403 without a Referer
      agent.get(get_uri(EXPORT_PAGE), [], get_uri(MAIN_PAGE))
      file = agent.post(get_uri("#{EXPORT_PAGE}/a1"), EXPORT_FORM, 'Referer' => get_uri(EXPORT_PAGE).to_s)
      if file.response['content-disposition'].to_s.include?('attachment')
        file.body
      else
        logger.warn "#{@node.name}: export failed: #{NetgearHTTP.page_error(file.body).inspect}"
        false
      end
    ensure
      agent.post(get_uri(LOGOUT_PATH), { 'sessionID' => '' }, 'Referer' => get_uri(MAIN_PAGE).to_s) if logged_in
    end
  rescue LoginError, Mechanize::ResponseCodeError => e
    logger.warn "#{@node.name}: #{e.message}"
    false
  end

  cmd :all do |cfg|
    cfg.gsub "\r\n", "\n"
  end

  cmd cfg_cb do |cfg|
    cfg.gsub! /^(!System Up Time:?\s+).*/, '\\1<removed>'
    cfg.gsub! /^(!Current SNTP Synchronized Time:).*/, '\\1 <removed>'
    cfg
  end

  cmd :secret do |cfg|
    cfg.gsub! /password (\S+)/, 'password <hidden>'
    cfg.gsub! /encrypted (\S+)/, 'encrypted <hidden>'
    cfg.gsub! /^(snmp-server community) (\S+)$/, '\\1 <hidden>'
    cfg.gsub! /^(snmp-server community) (\S+) (\S+) (\S+)/, '\\1 \\2 \\3 <hidden>'
    cfg
  end

  cfg :http do
    require 'mechanize'
  rescue LoadError
    raise Oxidized::OxidizedError, 'mechanize not found: sudo gem install mechanize'
  end
end
