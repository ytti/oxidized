require_relative 'spec_helper'
require 'oxidized/cli'

describe Oxidized::CLI do
  before(:each) do
    @original = ARGV
    Oxidized.asetus = Asetus.new
  end

  after(:each) do
    ARGV.replace @original
  end

  %w[-v --version].each do |option|
    describe option do
      before { ARGV.replace([option]) }

      it 'prints the version and exits' do
        Oxidized::Config.expects(:load)
        Oxidized::Logger.expects(:setup)
        File.expects(:expand_path)
        Kernel.expects(:exit)

        assert_output("#{Oxidized::VERSION_FULL}\n") { Oxidized::CLI.new }
      end
    end
  end

  describe '--show-exhaustive-config' do
    [
      %w[--show-exhaustive-config --home-dir /srv/oxidized],
      %w[--home-dir /srv/oxidized --show-exhaustive-config]
    ].each do |args|
      it "loads the configuration from --home-dir (#{args.join(' ')})" do
        ARGV.replace(args)
        asetus = Asetus.new(load: false)
        asetus.cfg.timeout = 42
        Oxidized::Config.expects(:load).with { |opts| opts[:home_dir] == '/srv/oxidized' }.returns(asetus)
        Kernel.expects(:exit).raises(SystemExit)

        out, = capture_io { _(-> { Oxidized::CLI.new }).must_raise SystemExit }
        _(out).must_match(/^timeout: 42$/)
      end
    end
  end

  describe '#check_ruby_version' do
    before do
      ARGV.replace([])
      Oxidized::Config.stubs(:load)
      Oxidized::Logger.stubs(:setup)
      File.stubs(:expand_path)
      @cli = Oxidized::CLI.new
    end

    it 'warns with Ruby < 3.2' do
      Oxidized::CLI.logger.expects(:warn).with(regexp_matches(/Ruby 3\.1\.4 is deprecated/))
      @cli.send(:check_ruby_version, '3.1.4')
    end

    it 'does not warn with Ruby >= 3.2' do
      Oxidized::CLI.logger.expects(:warn).never
      @cli.send(:check_ruby_version, '3.2.0')
    end
  end

  describe '#run' do
    before do
      ARGV.replace([])
      Oxidized::Config.stubs(:load)
      Oxidized::Logger.stubs(:setup)
      File.stubs(:expand_path)
      @cli = Oxidized::CLI.new
      @cli.stubs(:check_pid)
      @cli.stubs(:write_pid)
      @cli.stubs(:check_ruby_version)
    end

    it 'logs and exits without crashfile when the nodes cannot be loaded' do
      Oxidized.expects(:new).raises(Oxidized::SourceLoadError, 'source failed')
      Oxidized::CLI.logger.stubs(:info)
      Oxidized::CLI.logger.expects(:fatal).with('source failed')
      @cli.expects(:crash).never

      err = _(-> { @cli.run }).must_raise SystemExit
      _(err.status).must_equal 1
    end
  end
end
