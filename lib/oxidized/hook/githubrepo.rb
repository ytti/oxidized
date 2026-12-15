require 'rugged'

class GithubRepo < Oxidized::Hook
  PUSH_REJECTED = 'Push rejected, the remote has commits missing locally. They are not merged, ' \
                  'see "One Oxidized instance per remote repository" in docs/Hooks.md'.freeze

  def validate_cfg!
    raise KeyError, 'hook.remote_repo is required' unless cfg.has_key?('remote_repo')
  end

  def run_hook(ctx)
    unless ctx.node
      logger.error 'GithubRepo.run_hook: no node provided'
      return
    end

    unless ctx.node.repo
      logger.error "Oxidized output is not git, can't push to remote"
      return
    end
    repo  = Rugged::Repository.new(ctx.node.repo)
    creds = credentials(ctx.node)
    url   = remote_repo(ctx.node)

    if url.nil? || url.empty?
      logger.error "No repository defined for #{ctx.node.group}/#{ctx.node.name}"
      return
    end

    logger.info "Pushing local repository(#{repo.path}) to remote: #{url}"

    if repo.remotes['origin'].nil?
      repo.remotes.create('origin', url)
    elsif repo.remotes['origin'].url != url
      repo.remotes.set_url('origin', url)
    end
    remote = repo.remotes['origin']

    begin
      result = remote.push([repo.head.name], credentials: creds)
      logger.error "#{PUSH_REJECTED} (#{result.compact})" unless result.compact.empty?
    rescue Rugged::ReferenceError
      logger.error PUSH_REJECTED
      raise
    rescue Rugged::NetworkError => e
      if e.message == 'unsupported URL protocol'
        logger.warn "Rugged does not support the git URL '#{url}'."
        unless Rugged.features.include?(:ssh)
          logger.warn "Note: Rugged isn't installed with ssh support. You may need " \
                      '"gem install rugged -- --with-ssh"'
        end
      end
      # re-raise exception for the calling method
      raise
    end
  end

  private

  def credentials(node)
    proc do |_url, username_from_url, _allowed_types|
      git_user = cfg.has_key?('username') ? cfg.username : (username_from_url || 'git')
      if cfg.has_key?('password')
        logger.debug "Authenticating using username and password as '#{git_user}'"
        Rugged::Credentials::UserPassword.new(username: git_user, password: cfg.password)
      elsif cfg.has_key?('privatekey')
        pubkey = cfg.has_key?('publickey') ? cfg.publickey : nil
        logger.debug "Authenticating using ssh keys as '#{git_user}'"
        rugged_sshkey(git_user: git_user, privkey: cfg.privatekey, pubkey: pubkey)
      elsif cfg.has_key?('remote_repo') &&
            cfg.remote_repo.respond_to?(:has_key?) &&
            cfg.remote_repo.has_key?(node.group) &&
            cfg.remote_repo[node.group].has_key?('privatekey')
        pubkey = cfg.remote_repo[node.group].has_key?('publickey') ? cfg.remote_repo[node.group].publickey : nil
        logger.debug "Authenticating using ssh keys as '#{git_user}' for '#{node.group}/#{node.name}'"
        rugged_sshkey(git_user: git_user, privkey: cfg.remote_repo[node.group].privatekey, pubkey: pubkey)
      else
        logger.debug "Authenticating using ssh agent as '#{git_user}'"
        Rugged::Credentials::SshKeyFromAgent.new(username: git_user)
      end
    end
  end

  def rugged_sshkey(args = {})
    git_user   = args[:git_user]
    privkey    = args[:privkey]
    pubkey     = args[:pubkey] || (privkey + '.pub')
    Rugged::Credentials::SshKey.new(username:   git_user,
                                    publickey:  File.expand_path(pubkey),
                                    privatekey: File.expand_path(privkey),
                                    passphrase: ENV.fetch("OXIDIZED_SSH_PASSPHRASE", nil))
  end

  def remote_repo(node)
    if node.group.nil? || cfg.remote_repo.is_a?(String)
      cfg.remote_repo
    elsif cfg.remote_repo[node.group].is_a?(String)
      cfg.remote_repo[node.group]
    elsif cfg.remote_repo[node.group].url.is_a?(String)
      cfg.remote_repo[node.group].url
    end
  end
end
