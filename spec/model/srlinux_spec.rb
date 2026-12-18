require_relative "model_helper"
require "json"
require "net/ssh"

describe "Model SRLinux" do
  using Refinements

  before do
    init_model_helper
  end

  %w[23.10.5 26.3.1].each do |version|
    [nil, "flat", "json", "both"].each do |format|
      it "collects #{format || 'default'} configuration on #{version}" do
        simulation = YAML.load_file("spec/model/data/srlinux#ixr-d2l_#{version}#simulation.yaml")
        ssh = MockSsh.new(simulation)
        commands = []
        original_exec = ssh.method(:exec!)
        ssh.define_singleton_method(:exec!) do |command|
          commands << command
          original_exec.call(command)
        end
        Net::SSH.stubs(:start).returns ssh
        node = Oxidized::Node.new(name: "example.com", input: "ssh", model: "srlinux",
                                  vars: { "srlinux_config_format" => format })

        status, result = node.run

        _(status).must_equal :success
        _(commands.include?("info flat")).must_equal [nil, "flat", "both"].include?(format)
        _(commands.include?("info | as json")).must_equal %w[json both].include?(format)
        _(result.to_cfg).wont_include "Free Memory"
        if format == "json"
          expected = ssh.interpolate_yaml(simulation.fetch("commands").fetch("info | as json\n"))
          json = result.to_cfg[0, expected.length]
          _(json).must_equal expected
          _(JSON.parse(json)).must_be_kind_of Hash
        else
          expected = ssh.interpolate_yaml(simulation.fetch("commands").fetch("info flat\n"))
          _(result.to_cfg).must_include expected
        end
        if format == "both"
          json = result.type_to_str("srlinux-json")
          _(JSON.parse(json)).must_be_kind_of Hash
          _(result.type("srlinux-json").first.name).must_equal "json"
        else
          _(result.types).must_be_empty
        end
      end
    end
  end

  it "collects the flat configuration and warns on an unknown format" do
    simulation = YAML.load_file("spec/model/data/srlinux#ixr-d2l_26.3.1#simulation.yaml")
    Net::SSH.stubs(:start).returns MockSsh.new(simulation)
    node = Oxidized::Node.new(name: "example.com", input: "ssh", model: "srlinux",
                              vars: { "srlinux_config_format" => "yaml" })
    SRLinux.logger.expects(:warn)
           .with('srlinux_config_format: unknown value "yaml", using flat')
           .at_least_once

    status, result = node.run

    _(status).must_equal :success
    _(result.to_cfg).must_include "set / system"
    _(result.to_cfg).wont_include '"acl": {'
  end
end
