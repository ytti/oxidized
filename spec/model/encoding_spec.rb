require_relative '../spec_helper'

describe 'Model encoding handling' do
  using Refinements

  before do
    Oxidized.asetus = Asetus.new

    @node = mock('Oxidized::Node')
    @node.stubs(:name).returns('rötuer1')
    @node.stubs(:ip).returns('192.168.1.1')
    @node.stubs(:group).returns('gr1')

    @input = mock('Oxidized::Input')
    @input.stubs(:output).returns(nil)
  end

  def build_model(&block)
    model = Class.new(Oxidized::Model, &block).new
    model.input = @input
    model.node = @node
    model.stubs(:vars).returns(nil)
    model.stubs(:vars).with('metadata').returns(true)
    model
  end

  it 'joins UTF-8 metadata and binary command output without error' do
    @input.stubs(:cmd).returns("hostname caf\xE9\n".b)
    model = build_model { cmd 'show running-config' }

    result = model.get.to_cfg

    _(result.encoding).must_equal Encoding::BINARY
    _(result).must_include "hostname caf\xE9\n".b
    _(result).must_include 'rötuer1'.b
  end

  it 'returns binary even if a block returns a UTF-8 string' do
    @input.stubs(:cmd).returns("raw\n")
    model = build_model { cmd('show version') { |_out| "ünïcode\n" } }

    _(model.get.to_cfg.encoding).must_equal Encoding::BINARY
  end

  it 'tags a block-returned UTF-8 string as binary before further joining' do
    @input.stubs(:cmd).returns("raw\n")
    model = build_model

    result = model.cmd('show version') { |_out| "ünïcode\n" }

    _(result.encoding).must_equal Encoding::BINARY
  end

  it 'keeps type and name set in the block when tagging as binary' do
    @input.stubs(:cmd).returns("{}\n")
    model = build_model do
      cmd('info json') do |cfg|
        cfg.type = 'json'
        cfg.name = 'config'
        cfg
      end
    end

    result = model.get
    _(result.type_to_str('json')).must_equal "{}\n".b
    _(result.type('json').first.name).must_equal 'config'
  end

  it 'hands non-String command output to the block unchanged' do
    @input.stubs(:cmd).returns([{ 'a' => 1 }])
    model = build_model { cmd('show json') { |out| "#{out.first['a']}\n" } }

    _(model.get.to_cfg).must_include "1\n"
  end

  it 'keeps identical bytes equal regardless of the original encoding' do
    outputs = Oxidized::Model::Outputs.new
    outputs << "café\n"

    _(outputs.to_cfg).must_equal "café\n".b
  end
end
