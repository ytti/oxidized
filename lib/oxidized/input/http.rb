module Oxidized
  require "net/http"
  require "json"
  require "net/http/digest_auth"

  class HTTP < Input
    def connect(node)
      @node = node
      @secure = false
      @port = nil
      @username = nil
      @password = nil
      @headers = {}
      @node.model.cfg["http"].each { |cb| instance_exec(&cb) }

      return true unless @main_page && defined?(login)

      begin
        require "mechanize"
      rescue LoadError
        raise OxidizedError, "mechanize not found: sudo gem install mechanize"
      end

      @m = Mechanize.new
      url = URI::HTTP.build host: @node.ip, path: @main_page
      @m_page = @m.get(url.to_s)
      login
    end

    def cmd(callback_or_string)
      return cmd_cb callback_or_string if callback_or_string.is_a?(Proc)

      cmd_str callback_or_string
    end

    def cmd_cb(callback)
      instance_exec(&callback)
    end

    def cmd_str(string)
      path = string % { password: @node.auth[:password] }
      get_http path
    end

    def get_http(path)
      res = perform_http_request(path, method: :get)
      res.body
    end

    def post_http(path, body = nil, extra_headers = {})
      res = perform_http_request(path, method: :post, body: body, extra_headers: extra_headers)
      res.body
    end

    def delete_http(path)
      res = perform_http_request(path, method: :delete)
      res.body
    end

    private

    def perform_http_request(path, method: :get, body: nil, extra_headers: {})
      uri = get_uri(path)
      http_method = method.to_s.upcase

      logger.debug "Making #{http_method} request to: #{uri}"

      ssl_verify = Oxidized.config.input.http.ssl_verify? ? OpenSSL::SSL::VERIFY_PEER : OpenSSL::SSL::VERIFY_NONE

      res = make_request(uri, ssl_verify, extra_headers, method: method, body: body)

      if res.code == '401' && res['www-authenticate']&.include?('Digest')
        uri.user = @username
        uri.password = URI.encode_www_form_component(@password)
        logger.debug "Server requires Digest authentication"

        auth = digest_auth_header(uri, res['www-authenticate'], http_method)
        res = make_request(uri, ssl_verify, extra_headers.merge('Authorization' => auth),
                           method: method, body: body)

      elsif @username && @password && !authorization_header_present?(extra_headers)
        logger.debug "Falling back to Basic authentication"
        res = make_request(uri, ssl_verify, extra_headers.merge('Authorization' => basic_auth_header),
                           method: method, body: body)
      end

      logger.debug "Response code: #{res.code}"
      res
    end

    def make_request(uri, ssl_verify, extra_headers = {}, method: :get, body: nil)
      options = { use_ssl: uri.scheme == "https", verify_mode: ssl_verify }
      if Oxidized.config.input.http.timeout?
        options[:open_timeout] = options[:read_timeout] = Oxidized.config.input.http.timeout
      end

      Net::HTTP.start(uri.hostname, uri.port, options) do |http|
        req_class = case method
                    when :get
                      Net::HTTP::Get
                    when :post
                      Net::HTTP::Post
                    when :delete
                      Net::HTTP::Delete
                    else
                      raise Oxidized::OxidizedError, "Unsupported HTTP method: #{method.inspect}. " \
                                                     "Only :get, :post and :delete are supported"
                    end
        req = req_class.new(uri)
        headers = @headers.merge(extra_headers)
        headers.each { |header, value| req.add_field(header, value) }
        req.body = body if body

        logger.debug "Sending #{method.to_s.upcase} request with headers: #{headers_for_log(headers)}"
        http.request(req)
      end
    end

    def authorization_header_present?(headers)
      headers.keys.any? { |key| key.to_s.downcase == 'authorization' }
    end

    def headers_for_log(headers)
      headers.map { |key, value| "#{key}: #{Redact.value(key, value)}" }.join(", ")
    end

    def digest_auth_header(uri, challenge, http_method)
      digest = Net::HTTP::DigestAuth.new
      # The gem starts counting at 0, but the first nonce count is 1 (RFC 7616)
      digest.next_nonce

      params = challenge.scan(/(\w+)=("[^"]*"|[^\s,]+)/)
      algorithm = params.find { |name, _| name.casecmp?('algorithm') }&.last&.delete('"') || 'MD5'

      # The gem uses the first "algorithm=" it finds, even inside a quoted value,
      # and only knows SHA-256 as SHA256
      challenge = challenge.sub(' ', " algorithm=#{algorithm.sub(/\ASHA-256/i, 'SHA256')}, ")
      digest.auth_header(uri, challenge, http_method)
            .sub(/(realm="[^"]*", algorithm=)[^,]+/, "\\1#{algorithm}")
    end

    def basic_auth_header
      "Basic " + ["#{@username}:#{@password}"].pack('m').delete("\r\n")
    end

    def disconnect; end

    def get_uri(path)
      path = URI.parse(path)
      uri_class = @secure ? URI::HTTPS : URI::HTTP
      uri_class.build(host:  @node.ip,
                      port:  @port,
                      path:  path.path,
                      query: path.query)
    end
  end
end
