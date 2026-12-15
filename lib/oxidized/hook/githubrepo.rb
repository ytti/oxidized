require_relative 'gitremote'

class GithubRepo < GitRemote
  def validate_cfg!
    logger.warn 'hook type: "githubrepo" is deprecated, planned removal: December 2027. ' \
                'Migrate to the hook type "gitremote"'
    super
  end
end
