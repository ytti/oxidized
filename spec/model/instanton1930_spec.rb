# frozen_string_literal: true

require_relative 'model_helper'
require 'oxidized/model/instanton1930'

describe 'Model InstantOn1930' do
  before(:each) do
    init_model_helper

    @mock_node = mock('Oxidized::Node')
    @mock_node.stubs(:name).returns('instanton-1')
    @mock_node.stubs(:ip).returns('192.0.2.10')
    @mock_node.stubs(:group).returns('default')

    @mock_input = mock('Oxidized::Input')
    @mock_input.stubs(:output).returns(nil)

    # The startup-config is downloaded over HTTP. The values below are
    # fabricated; the format mirrors a startup-config of firmware 3.3.0.0.
    @config = <<~CONFIG
      config-file-header
      example-switch
      vInstantOn_1930_3.3.0.0 (9) / RLINUX_932_328
      SKU Description "HPE Networking Instant On Switch 24p Gigabit 4p SFP+ 1930 JL682B"
      @
      !
      hostname example-switch
      username admin password encrypted 0123456789abcdef0123456789abcdef01234567 privilege 15
      snmp-server community s3cr3tcommunity rw view DefaultSuper
      encrypted radius-server key RADIUSKEY
      encrypted radius-server host 192.0.2.20 key RADIUSHOSTKEY auth-port 1812
      ip default-gateway 192.0.2.1
    CONFIG
    @mock_input.stubs(:cmd).returns(@config)

    @model = InstantOn1930.new
    @model.input = @mock_input
    @model.node  = @mock_node
  end

  it 'keeps the configuration' do
    @model.stubs(:vars).returns(nil)

    result = @model.get.to_cfg

    _(result).must_equal @config
  end

  it 'redacts secrets when remove_secret is set' do
    @model.stubs(:vars).returns(nil)
    @model.stubs(:vars).with(:remove_secret).returns(true)

    result = @model.get.to_cfg

    %w[0123456789abcdef0123456789abcdef01234567 s3cr3tcommunity
       RADIUSKEY RADIUSHOSTKEY].each do |secret|
      _(result).wont_include(secret)
    end
    _(result).must_include 'username admin password encrypted <secret hidden> privilege 15'
    _(result).must_include 'snmp-server community <configuration removed>'
    _(result).must_include 'encrypted radius-server host 192.0.2.20 key <secret hidden> auth-port 1812'
    _(result).must_include 'ip default-gateway 192.0.2.1'
  end

  it 'recognizes a startup-config and rejects an error page' do
    _(InstantOn1930.config?("config-file-header\nswitch\n")).must_equal true
    _(InstantOn1930.config?('<html><head><title>Document Error: Data follows</title></head></html>')).must_equal false
    _(InstantOn1930.config?(nil)).must_equal false
  end

  describe 'login' do
    before(:each) do
      @key = OpenSSL::PKey::RSA.new(2048)
      @xml = <<~XML
        <?xml version='1.0' encoding='UTF-8'?>
        <ResponseData>
          <DeviceConfiguration>
            <EncryptionSetting type="section">
              <passwEncryptEnable>1</passwEncryptEnable>
              <rsaPublicKey>#{@key.public_key.to_pem.gsub("\n", "\r\n")}</rsaPublicKey>
              <loginToken>a1b2c3d4</loginToken>
            </EncryptionSetting>
          </DeviceConfiguration>
        </ResponseData>
      XML
    end

    it 'encrypts the credentials with the public key of the switch' do
      setting = InstantOn1930.encryption_setting(@xml)
      query = InstantOn1930.login_query(setting, 'admin', 'p@ss w&rd')

      _(query).must_match(/\Acred=\h+\z/)
      plain = @key.private_decrypt([query.delete_prefix('cred=')].pack('H*'))
      _(plain).must_equal 'user=admin&password=p%40ss%20w%26rd&ssd=true&token=a1b2c3d4&'
    end

    it 'sends plain credentials when encryption is disabled' do
      setting = InstantOn1930.encryption_setting(@xml.sub('<passwEncryptEnable>1', '<passwEncryptEnable>0'))
      query = InstantOn1930.login_query(setting, 'admin', 'secret')

      _(query).must_equal 'user=admin&password=secret&ssd=true&'
    end
  end
end
