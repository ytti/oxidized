require_relative '../spec_helper'
require 'rugged'
require 'oxidized/hook/githubrepo'

describe GithubRepo do
  before do
    Oxidized.asetus = Asetus.new
  end

  it 'is a GitRemote hook' do
    _(GithubRepo.new).must_be_kind_of GitRemote
  end

  it 'logs a deprecation warning when configured' do
    Oxidized.config.hooks.github_repo_hook = { type: 'githubrepo', 'remote_repo' => 'git@git.example:foo.git' }
    gr = GithubRepo.new
    gr.logger.expects(:warn).with(regexp_matches(/"githubrepo" is deprecated.*"gitremote"/))
    gr.cfg = Oxidized.config.hooks.github_repo_hook
  end

  it 'still validates the configuration' do
    Oxidized.config.hooks.github_repo_hook = { type: 'githubrepo' }
    gr = GithubRepo.new
    gr.logger.stubs(:warn)
    _ { gr.cfg = Oxidized.config.hooks.github_repo_hook }.must_raise(KeyError)
  end
end
