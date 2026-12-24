# frozen_string_literal: true

require_relative 'model_helper'
require 'oxidized/model/netgearhttp'

describe 'Model NetgearHTTP' do
  before(:each) do
    init_model_helper

    @mock_node = mock('Oxidized::Node')
    @mock_node.stubs(:name).returns('netgear-1')
    @mock_node.stubs(:ip).returns('192.0.2.10')
    @mock_node.stubs(:group).returns('default')

    @mock_input = mock('Oxidized::Input')
    @mock_input.stubs(:output).returns(nil)

    # The text configuration is exported over HTTP with CRLF line endings.
    # The values below are fabricated; the format mirrors an export of an
    # XS712Tv2 with firmware 7.0.0.20.
    @config = <<~CONFIG.gsub("\n", "\r\n")
      !Current Configuration:
      !
      !System Description "XS712Tv2 12-Port 10-Gigabit Copper Smart Managed Pro Switch"
      !System Software Version "7.0.0.20"
      !System Up Time          "12 days 3 hrs 4 mins 5 secs"
      !Additional Packages     QOS,IPv6,IPv6 Management,Routing
      !Current SNTP Synchronized Time: Dec  1 12:00:00 2026 UTC
      !
      network parms 192.0.2.10 255.255.255.0 192.0.2.1
      username "admin" password 0123456789abcdef0123456789abcdef level 15 encrypted
      snmp-server community "s3cr3tcommunity"
      snmp-server community ipaddr 192.0.2.0 s3cr3tcommunity
      snmp-server community ipmask 255.255.255.0 s3cr3tcommunity
      exit
    CONFIG
    @mock_input.stubs(:cmd).returns(@config)

    @model = NetgearHTTP.new
    @model.input = @mock_input
    @model.node  = @mock_node
  end

  it 'converts line endings and removes volatile lines' do
    @model.stubs(:vars).returns(nil)

    result = @model.get.to_cfg

    _(result).wont_include "\r"
    _(result).must_include "!System Up Time          <removed>\n"
    _(result).must_include "!Current SNTP Synchronized Time: <removed>\n"
    _(result).must_include "network parms 192.0.2.10 255.255.255.0 192.0.2.1\n"
  end

  it 'redacts secrets when remove_secret is set' do
    @model.stubs(:vars).returns(nil)
    @model.stubs(:vars).with(:remove_secret).returns(true)

    result = @model.get.to_cfg

    _(result).wont_include '0123456789abcdef0123456789abcdef'
    _(result).wont_include 's3cr3tcommunity'
    _(result).must_include 'username "admin" password <hidden> level 15 encrypted'
    _(result).must_include "snmp-server community <hidden>\n"
    _(result).must_include "snmp-server community ipaddr 192.0.2.0 <hidden>\n"
    _(result).must_include "snmp-server community ipmask 255.255.255.0 <hidden>\n"
  end

  it 'reads the error message of a failed export' do
    html = '<INPUT TYPE="hidden" NAME="err_msg" XC=hidden SIZE="80" MAXLENGTH="79" ' \
           'VALUE="Error! Failed to Set &#x27;File Type&#x27;' + "\n" + '">'

    _(NetgearHTTP.page_error(html)).must_equal 'Error! Failed to Set &#x27;File Type&#x27;'
    _(NetgearHTTP.page_error('<INPUT NAME="err_msg" VALUE="">')).must_be_nil
  end
end
