require_relative '../spec_helper'
require 'oxidized/input/http'

describe Oxidized::HTTP do
  before(:each) do
    Oxidized.asetus = Asetus.new
    Oxidized::Node.any_instance.stubs(:resolve_repo)
    Oxidized::Node.any_instance.stubs(:resolve_input)
    Oxidized::Node.any_instance.stubs(:resolve_output)
  end

  def get_node(ip = "127.0.0.1")
    Oxidized::Node.new(ip:       ip,
                       name:     'example.com',
                       input:    'http',
                       output:   'git',
                       model:    'junos',
                       username: 'user',
                       password: 'pass')
  end

  def build_http(ip = "127.0.0.1", secure: false, port: nil)
    http = Oxidized::HTTP.new
    http.connect(get_node(ip))
    http.instance_variable_set("@secure", secure)
    http.instance_variable_set("@port", port)
    http
  end

  def get_uri(ip, path, secure: false, port: nil)
    build_http(ip, secure: secure, port: port).send("get_uri", path)
  end

  describe "#get_uri" do
    it "it should return valid insecure IPv6 URI for a path with query" do
      uri = get_uri("2001:db8::42", "/path?query")
      _(uri.to_s).must_equal "http://[2001:db8::42]/path?query"
      _(uri.port).must_equal 80
    end
    it "it should return valid insecure IPv4 URI with port for a path without query" do
      uri = get_uri("192.0.0.42", "/path", port: 8080)
      _(uri.to_s).must_equal "http://192.0.0.42:8080/path"
      _(uri.port).must_equal 8080
    end
    it "it should return valid secure IPv4 URI for a path with query" do
      uri = get_uri("192.0.0.42", "/this/is/path?and=this&is=query", secure: true)
      _(uri.to_s).must_equal "https://192.0.0.42/this/is/path?and=this&is=query"
      _(uri.port).must_equal 443
    end
    it "it should return valid secure IPv6 URI for a path without query" do
      uri = get_uri("2001:db8::42", "/path", secure: true)
      _(uri.to_s).must_equal "https://[2001:db8::42]/path"
      _(uri.port).must_equal 443
    end
    it "it should return valid secure IPv6 URI with port for a path with query" do
      uri = get_uri("2001:db8::42", "/path?query", secure: true, port: 8443)
      _(uri.to_s).must_equal "https://[2001:db8::42]:8443/path?query"
      _(uri.port).must_equal 8443
    end
  end

  describe "#get_http" do
    it "performs a GET request and returns the response body" do
      http = build_http(secure: true)

      response = mock("Net::HTTPResponse")
      response.stubs(:code).returns("200")
      response.stubs(:[]).returns(nil)
      response.stubs(:body).returns("OK")

      net_http = mock("Net::HTTP")
      net_http.expects(:request).with do |req|
        _(req).must_be_instance_of Net::HTTP::Get
        _(req.path).must_equal "/api/test/path/1"
        true
      end.returns(response)

      Net::HTTP.expects(:start).yields(net_http).returns(response)

      body = http.get_http("/api/test/path/1")
      _(body).must_equal "OK"
    end
  end

  describe "#post_http" do
    it "performs a POST request with given body and headers and returns the response body" do
      http = build_http(secure: true)

      response = mock("Net::HTTPResponse")
      response.stubs(:code).returns("200")
      response.stubs(:[]).returns(nil)
      response.stubs(:body).returns('{"result":"ok"}')

      net_http = mock("Net::HTTP")
      net_http.expects(:request).with do |req|
        _(req).must_be_instance_of Net::HTTP::Post
        _(req.path).must_equal "/api/test/path/2"
        _(req["Content-Type"]).must_equal "application/json"
        _(req["X-Test"]).must_equal "42"
        _(req.body).must_equal '{"header-name":"Some data"}'
        true
      end.returns(response)

      Net::HTTP.expects(:start).yields(net_http).returns(response)

      body = http.post_http("/api/test/path/2",
                            '{"header-name":"Some data"}',
                            "Content-Type" => "application/json",
                            "X-Test"       => "42")

      _(body).must_equal '{"result":"ok"}'
    end

    it "does not override Authorization header when it is provided in extra headers" do
      http = build_http

      http.instance_variable_set("@username", "testuser")
      http.instance_variable_set("@password", "pass123")

      response = mock("Net::HTTPResponse")
      response.stubs(:code).returns("403")
      response.stubs(:[]).returns(nil)
      response.stubs(:body).returns("forbidden")

      expected_auth = "Token xyz123"

      net_http = mock("Net::HTTP")
      net_http.expects(:request).with do |req|
        _(req).must_be_instance_of Net::HTTP::Post
        _(req["Authorization"]).must_equal expected_auth
        true
      end.returns(response)

      Net::HTTP.expects(:start).yields(net_http).returns(response)

      http.post_http("/api/test/path/2",
                     '{"header-name":"Some data"}',
                     "Authorization" => expected_auth)
    end

    it "does not log the Authorization header value" do
      http = build_http

      response = mock("Net::HTTPResponse")
      response.stubs(:code).returns("200")
      response.stubs(:[]).returns(nil)
      response.stubs(:body).returns("OK")

      net_http = mock("Net::HTTP")
      net_http.expects(:request).with do |req|
        _(req["authorization"]).must_equal "Bearer secret-token"
        true
      end.returns(response)

      Net::HTTP.expects(:start).yields(net_http).returns(response)

      http.logger.stubs(:debug)
      http.logger.expects(:debug).with(
        'Sending POST request with headers: authorization: [REDACTED], X-Test: 42'
      )
      http.logger.expects(:debug).with(regexp_matches(/secret-token/)).never

      http.post_http("/api/test/path/2", nil, "authorization" => "Bearer secret-token",
                                              "X-Test"        => "42")
    end

    it "handles nil body without raising and sends an empty POST body" do
      http = build_http

      response = mock("Net::HTTPResponse")
      response.stubs(:code).returns("200")
      response.stubs(:[]).returns(nil)
      response.stubs(:body).returns("no body")

      net_http = mock("Net::HTTP")
      net_http.expects(:request).with do |req|
        _(req).must_be_instance_of Net::HTTP::Post
        _(req.path).must_equal "/api/test-nil-body"
        true
      end.returns(response)

      Net::HTTP.expects(:start).yields(net_http).returns(response)

      body = http.post_http("/api/test-nil-body", nil, {})
      _(body).must_equal "no body"
    end
  end

  describe "#delete_http" do
    it "performs a DELETE request and returns the response body" do
      http = build_http(secure: true)

      response = mock("Net::HTTPResponse")
      response.stubs(:code).returns("200")
      response.stubs(:[]).returns(nil)
      response.stubs(:body).returns("OK")

      net_http = mock("Net::HTTP")
      net_http.expects(:request).with do |req|
        _(req).must_be_instance_of Net::HTTP::Delete
        _(req.path).must_equal "/api/test/path/1"
        true
      end.returns(response)

      Net::HTTP.expects(:start).yields(net_http).returns(response)

      body = http.delete_http("/api/test/path/1")
      _(body).must_equal "OK"
    end
  end

  describe "Digest authentication" do
    # Performs a request answered with the given challenge and returns the
    # parameters of the resulting Authorization header
    def digest_params(challenge, path = "/rpc/Script.GetCode?id=1&offset=0")
      http = build_http
      http.instance_variable_set("@username", "admin")
      http.instance_variable_set("@password", "p@ss word+%")

      unauthorized = stub(code: "401", body: "")
      unauthorized.stubs(:[]).with("www-authenticate").returns(challenge)
      authorization = nil
      http.stubs(:make_request).with do |_uri, _ssl_verify, headers, **|
        authorization = headers["Authorization"]
        true
      end.returns(unauthorized, stub(code: "200", body: "OK"))

      _(http.get_http(path)).must_equal "OK"
      _(authorization).must_match(/\ADigest /)
      authorization.scan(/(\w+)="?([^",]+)"?/).to_h
    end

    def expected_response(digest, params)
      ha1 = digest.hexdigest("admin:#{params['realm']}:p@ss word+%")
      ha2 = digest.hexdigest("GET:/rpc/Script.GetCode?id=1&offset=0")
      digest.hexdigest([ha1, params["nonce"], params["nc"], params["cnonce"], "auth", ha2].join(":"))
    end

    it "supports SHA-256 and keeps its RFC 7616 name" do
      ['SHA-256', '"SHA-256"'].each do |algorithm|
        params = digest_params(%(Digest qop="auth", realm="device", nonce="60dc59c6", algorithm=#{algorithm}))
        _(params["algorithm"]).must_equal "SHA-256"
        _(params["username"]).must_equal "admin"
        _(params["uri"]).must_equal "/rpc/Script.GetCode?id=1&offset=0"
        _(params["response"]).must_equal expected_response(Digest::SHA256, params)
      end
    end

    it "still supports MD5, with and without explicit algorithm" do
      ["", ", algorithm=MD5"].each do |algorithm|
        params = digest_params(%(Digest qop="auth", realm="device", nonce="60dc59c6"#{algorithm}))
        _(params["algorithm"]).must_equal "MD5"
        _(params["response"]).must_equal expected_response(Digest::MD5, params)
      end
    end

    it "takes the algorithm only from its own parameter and preserves the realm" do
      ['SHA-256 camera', 'algorithm=SHA256 camera', 'algorithm=SHA-256 camera', 'algorithm=MD5 camera'].each do |realm|
        { "SHA-256" => Digest::SHA256, "MD5" => Digest::MD5 }.each do |algorithm, digest|
          params = digest_params(%(Digest qop="auth", realm="#{realm}", nonce="60dc59c6", algorithm=#{algorithm}))
          _(params["realm"]).must_equal realm
          _(params["algorithm"]).must_equal algorithm
          _(params["response"]).must_equal expected_response(digest, params)
        end
      end
    end

    it "starts the nonce count at 1" do
      params = digest_params('Digest qop="auth", realm="device", nonce="60dc59c6", algorithm=SHA-256')
      _(params["nc"]).must_equal "00000001"
    end
  end

  describe "timeout" do
    def start_options
      options = nil
      Net::HTTP.expects(:start).with { |_host, _port, opts| options = opts }
               .returns(stub(code: "200", body: "OK", :[] => nil))
      build_http.get_http("/path")
      options
    end

    it "keeps the defaults of Net::HTTP when not configured" do
      _(start_options.keys).must_equal %i[use_ssl verify_mode]
    end

    it "uses input.http.timeout" do
      Oxidized.config.input.http.timeout = 7
      _(start_options.slice(:open_timeout, :read_timeout)).must_equal({ open_timeout: 7, read_timeout: 7 })
    end
  end
end
