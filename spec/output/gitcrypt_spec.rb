require_relative '../spec_helper'
require 'oxidized/output/gitcrypt'
require 'fileutils'
require 'tmpdir'

describe Oxidized::Output::GitCrypt do
  describe '#setup' do
    it 'logs a deprecation warning' do
      Oxidized.asetus = Asetus.new
      Oxidized.config.output.gitcrypt.repo = '/tmp/oxidized-gitcrypt-spec'
      git = Oxidized::Output::GitCrypt.new
      git.logger.expects(:warn).with(regexp_matches(/"gitcrypt" is deprecated/))

      git.setup
    end
  end

  describe '#get_diff' do
    before do
      Oxidized.asetus = Asetus.new
      Oxidized.config.output.gitcrypt.single_repo = true
      @tmpdir = Dir.mktmpdir('oxidized-gitcrypt-spec')
      @repo = Git.init(@tmpdir)
      system('git', '-C', @tmpdir, 'config', 'user.name', 'oxidized')
      system('git', '-C', @tmpdir, 'config', 'user.email', 'ox@id.iz')
      @node1 = stub(repo: @tmpdir, name: 'node1')
      @git = Oxidized::Output::GitCrypt.new
      @git.stubs(:lock)
      @git.stubs(:unlock)
    end

    after do
      FileUtils.remove_entry(@tmpdir)
    end

    def commit_files(files)
      files.each do |path, data|
        FileUtils.mkdir_p(File.join(@tmpdir, File.dirname(path)))
        File.write(File.join(@tmpdir, path), data)
      end
      @repo.add(all: true)
      @repo.commit('update')
      @repo.object('HEAD').sha
    end

    it 'only returns the diff of the node when the commit contains several nodes' do
      oid1 = commit_files({ 'grp/node1' => "a\n", 'grp/node10' => "a\n", 'grp/node2' => "a\n" })
      oid2 = commit_files({ 'grp/node1' => "b\n", 'grp/node10' => "b\n", 'grp/node2' => "b\n" })

      [nil, oid1].each do |old|
        diff = @git.get_diff(@node1, 'grp', oid2, old)
        _(diff[:patch]).must_include 'grp/node1'
        _(diff[:patch]).wont_include 'grp/node10'
        _(diff[:patch]).wont_include 'grp/node2'
        _(diff[:stat]).must_equal [1, 1]
      end
    end

    it 'raises VersionNotFound when the commit does not exist' do
      commit_files({ 'grp/node1' => "a\n" })
      _(-> { @git.get_diff(@node1, 'grp', 'deadbeef' * 5, nil) }).must_raise Oxidized::VersionNotFound
    end

    it 'raises VersionNotFound when oid2 does not exist' do
      oid = commit_files({ 'grp/node1' => "a\n" })
      _(-> { @git.get_diff(@node1, 'grp', oid, 'deadbeef' * 5) }).must_raise Oxidized::VersionNotFound
    end

    it 'rejects an oid that looks like an option without calling git' do
      oid = commit_files({ 'grp/node1' => "a\n" })
      Git.expects(:open).never

      [['--output=x', nil], [oid, '--output=x']].each do |oid1, oid2|
        _(-> { @git.get_diff(@node1, 'grp', oid1, oid2) }).must_raise Oxidized::VersionNotFound
      end
      _(File.exist?(File.join(@tmpdir, 'x'))).must_equal false
    end

    it 'returns the content of a node in a group directory at a given commit' do
      oid1 = commit_files({ 'grp/node1' => "a\n", 'node1' => "top\n" })
      commit_files({ 'grp/node1' => "b\n" })

      _(@git.get_version(@node1, 'grp', oid1)).must_equal "a\n"
    end

    it 'returns the binary content of a version unchanged' do
      oid = commit_files({ 'grp/node1' => "caf\xE9\n\n".b })

      result = @git.get_version(@node1, 'grp', oid)

      _(result).must_equal "caf\xE9\n\n".b
      _(result.encoding).must_equal Encoding::BINARY
    end

    it 'applies the smudge filter like git-crypt does' do
      # rot13 stands in for the git-crypt filter, which is not installed in CI
      system('git', '-C', @tmpdir, 'config', 'filter.rot13.clean', 'tr a-z n-za-m', exception: true)
      system('git', '-C', @tmpdir, 'config', 'filter.rot13.smudge', 'tr a-z n-za-m', exception: true)
      oid = commit_files({ '.gitattributes' => "grp/* filter=rot13\n", 'grp/node1' => "secret\n" })
      _(@repo.object("#{oid}:grp/node1").contents).must_equal 'frperg'

      _(@git.get_version(@node1, 'grp', oid)).must_equal "secret\n"
    end

    it 'does not lock when the repository cannot be opened' do
      node = stub(repo: File.join(@tmpdir, 'missing.git'), name: 'node1')
      @git.expects(:lock).never

      _(-> { @git.get_diff(node, 'grp', 'deadbeef' * 5, nil) }).must_raise Oxidized::VersionNotFound
      _(-> { @git.get_version(node, 'grp', 'deadbeef' * 5) }).must_raise Oxidized::VersionNotFound
    end
  end

  describe '#store and #version' do
    before do
      Oxidized.asetus = Asetus.new
      Oxidized.config.output.gitcrypt.single_repo = true
      @tmpdir = Dir.mktmpdir('oxidized-gitcrypt-spec')
      Oxidized.config.output.gitcrypt.repo = @tmpdir
      Git.init(@tmpdir)
      @node1 = stub(repo: @tmpdir, name: 'node1')
      @git = Oxidized::Output::GitCrypt.new
      @git.stubs(:lock)
      @git.stubs(:unlock)
    end

    after do
      FileUtils.remove_entry(@tmpdir)
    end

    def store(data, msg)
      outputs = stub(types: [], to_cfg: data)
      @git.store('node1', outputs, msg: msg, user: 'oxidized', email: 'ox@id.iz')
    end

    it 'commits changes with the given identity and sets commitref' do
      store("a\n", 'first')

      # commitref is a full 40-character SHA-1
      _(@git.commitref).must_match(/\A\h{40}\z/)
      _(%x(git -C #{@tmpdir} log -1 --format=%an,%ae,%s).chomp).must_equal 'oxidized,ox@id.iz,first'
    end

    it 'does not commit when the content is unchanged' do
      store("a\n", 'first')
      store("a\n", 'second')

      _(@git.commitref).must_be_nil
      _(%x(git -C #{@tmpdir} rev-list --count HEAD).chomp).must_equal '1'
    end

    it 'lists the commits of a node, newest first' do
      store("a\n", 'first')
      store("b\n", 'second')

      versions = @git.version(@node1, nil)

      _(versions.map { |v| v[:message] }).must_equal %w[second first]
      _(versions.first[:oid]).must_match(/\A\h{40}\z/)
    end

    it 'locks the repository again after listing the commits' do
      store("a\n", 'first')
      @git.expects(:lock).once

      @git.version(@node1, nil)
    end

    it 'does not lock the repository while another thread uses it' do
      store("a\n", 'first')
      events = Queue.new
      gits = Array.new(4) do
        git = Oxidized::Output::GitCrypt.new
        git.define_singleton_method(:unlock) do |_repo|
          events << :unlock
          sleep 0.01
        end
        git.define_singleton_method(:lock) { |_repo| events << :lock }
        git
      end

      gits.map { |git| Thread.new { git.version(@node1, nil) } }.each(&:join)

      _(Array.new(events.size) { events.pop }).must_equal %i[unlock lock] * 4
    end
  end

  describe '#fetch' do
    before do
      Oxidized.asetus = Asetus.new
      Oxidized.config.output.gitcrypt.single_repo = true
      @tmpdir = Dir.mktmpdir('oxidized-gitcrypt-spec')
      Git.init(@tmpdir)
      @node1 = stub(repo: @tmpdir, name: 'node1')
      @git = Oxidized::Output::GitCrypt.new
      @git.expects(:unlock)
      @git.expects(:lock)
    end

    after do
      FileUtils.remove_entry(@tmpdir)
    end

    it 'returns the binary content of the node file' do
      FileUtils.mkdir_p(File.join(@tmpdir, 'grp'))
      File.binwrite(File.join(@tmpdir, 'grp/node1'), "caf\xE9\n".b)

      result = @git.fetch(@node1, 'grp')

      _(result).must_equal "caf\xE9\n".b
      _(result.encoding).must_equal Encoding::BINARY
    end

    it 'raises ConfigNotFound when the node file does not exist' do
      _(-> { @git.fetch(@node1, 'grp') }).must_raise Oxidized::ConfigNotFound
    end
  end
end
