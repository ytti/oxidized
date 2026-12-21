module Oxidized
  module Output
    class GitCrypt < Output
      using Refinements
      class GitCryptError < OxidizedError; end

      # Each call uses a new instance, but all of them share the working
      # trees: a lock from one thread must not encrypt the files while
      # another thread is reading or writing them.
      CRYPT_MUTEX = Mutex.new
      begin
        require 'git'
      rescue LoadError
        raise OxidizedError, 'git not found: sudo gem install git'
      end

      attr_reader :commitref

      def initialize
        super
        @cfg = Oxidized.config.output.gitcrypt
        @gitcrypt_cmd = "/usr/bin/git-crypt"
        @gitcrypt_init = @gitcrypt_cmd + " init"
        @gitcrypt_unlock = @gitcrypt_cmd + " unlock"
        @gitcrypt_lock = @gitcrypt_cmd + " lock"
        @gitcrypt_adduser = @gitcrypt_cmd + " add-gpg-user --trusted "
      end

      def setup
        logger.warn 'output: "gitcrypt" is deprecated, planned removal: December 2027. Migrate to the output "git"'

        if @cfg.empty?
          Oxidized.asetus.user.output.gitcrypt.user  = 'Oxidized'
          Oxidized.asetus.user.output.gitcrypt.email = 'o@example.com'
          Oxidized.asetus.user.output.gitcrypt.repo = ::File.join(Config::ROOT, 'oxidized.git')
          Oxidized.asetus.save :user
          raise NoConfig, "no output git config, edit #{Oxidized::Config.configfile}"
        end

        if @cfg.repo.respond_to?(:each)
          @cfg.repo.each do |group, repo|
            @cfg.repo["#{group}="] = ::File.expand_path repo
          end
        else
          @cfg.repo = ::File.expand_path @cfg.repo
        end
      end

      def crypt_init(repo)
        repo.chdir do
          system(@gitcrypt_init)
          @cfg.users.each do |user|
            system("#{@gitcrypt_adduser} #{user}")
          end
          ::File.write(".gitattributes", "* filter=git-crypt diff=git-crypt\n.gitattributes !filter !diff")
          repo.add(".gitattributes")
          repo.commit("Initial commit: crypt all config files")
        end
      end

      def lock(repo)
        repo.chdir do
          system(@gitcrypt_lock)
        end
      end

      def unlock(repo)
        repo.chdir do
          system(@gitcrypt_unlock)
        end
      end

      def store(file, outputs, opt = {})
        @msg   = opt[:msg]
        @user  = opt[:user]  || @cfg.user
        @email = opt[:email] || @cfg.email
        @opt   = opt
        @commitref = nil
        repo = @cfg.repo

        outputs.types.each do |type|
          type_cfg = ''
          type_repo = ::File.join(::File.dirname(repo), type + '.git')
          outputs.type(type).each do |output|
            (type_cfg << output; next) unless output.name # rubocop:disable Style/Semicolon
            type_file = file + '--' + output.name
            if @cfg.type_as_directory?
              type_file = type + '/' + type_file
              type_repo = repo
            end
            update type_repo, type_file, output
          end
          update type_repo, file, type_cfg
        end

        update repo, file, outputs.to_cfg unless opt[:significant_changes] == false
      end

      def fetch(node, group)
        repo_path, path = yield_repo_and_path(node, group)
        repo = ::Git.open repo_path
        unlocked(repo) { repo.chdir { ::File.binread path } }
      rescue StandardError => e
        raise ConfigNotFound, "#{e.message} [#{e.class}]"
      end

      # give a hash of all oid revision for the given node, and the date of the commit
      def version(node, group)
        repo_path, path = yield_repo_and_path(node, group)

        repo = ::Git.open repo_path
        unlocked(repo) do
          i = -1
          tab = []
          # only the last 30 commits (ruby-git's default log limit)
          commits(repo.log.path(path)).each do |commit|
            hash = {}
            hash[:time] = commit.date
            hash[:oid] = commit.objectish
            hash[:author] = commit.author
            hash[:message] = commit.message
            tab[i += 1] = hash
          end
          tab
        end
      rescue StandardError => e
        raise ConfigNotFound, "#{e.message} [#{e.class}]"
      end

      # give the blob of a specific revision
      def get_version(node, group, oid)
        repo_path, path = yield_repo_and_path(node, group)
        repo = ::Git.open repo_path
        unlocked(repo) { cat_file_filtered(repo_path, "#{oid}:#{path}") }
      rescue StandardError => e
        raise VersionNotFound, "#{e.message} [#{e.class}]"
      end

      # give a hash with the patch of a diff between 2 revision and the stats (added and deleted lines)
      # The diff is limited to the node, as a commit may contain several nodes
      def get_diff(node, group, oid1, oid2)
        # ruby-git < 2.2 passes an oid like "--output=file" to git diff as an option
        [oid1, oid2].compact.each { |oid| validate_object(oid) }
        repo_path, path = yield_repo_and_path(node, group)
        repo = ::Git.open repo_path
        unlocked(repo) do
          diff = repo.diff(oid2 || "#{oid1}^", oid1).path(path)
          total = diff.stats[:total]
          { patch: diff.patch, stat: [total[:insertions], total[:deletions]] }
        end
      rescue StandardError => e
        raise VersionNotFound, "#{e.message} [#{e.class}]"
      end

      private

      def unlocked(repo)
        CRYPT_MUTEX.synchronize do
          unlock repo
          yield
        ensure
          lock repo
        end
      end

      # ruby-git >= 5.4 deprecates config, status and Log#each/first (removed
      # in 6.0), but older versions, which still support Ruby 3.0 and 3.1,
      # lack the replacements.
      def git_config(repo, key, value)
        repo.respond_to?(:config_set) ? repo.config_set(key, value) : repo.config(key, value)
      end

      def changed?(repo, file)
        return !repo.status_info[file].nil? if repo.respond_to?(:status_info)

        # Older status does not compare with HEAD in a repo without commits,
        # so a newly added file has no type there.
        return true if repo.lib.empty?

        status = repo.status[file]
        status.nil? || !status.type.nil?
      end

      # The blobs are encrypted: only --filters runs the git-crypt smudge
      # filter, which ruby-git does not support.
      def cat_file_filtered(repo_path, object)
        validate_object(object)

        content = IO.popen(['git', '-C', repo_path, 'cat-file', '--filters', object],
                           'rb', err: ::File::NULL, &:read)
        raise GitCryptError, "git cat-file failed for #{object}" unless Process.last_status.success?

        content
      end

      def validate_object(object)
        raise GitCryptError, "invalid object: #{object}" if object.start_with?('-')
      end

      def commits(log)
        log.respond_to?(:execute) ? log.execute : log
      end

      def yield_repo_and_path(node, group)
        repo = node.repo
        path = node.name

        path = "#{group}/#{node.name}" if group && @cfg.single_repo?

        [repo, path]
      end

      def update(repo, file, data)
        return if data.empty?

        if @opt[:group]
          if @cfg.single_repo?
            file = ::File.join @opt[:group], file
          else
            repo = if repo.is_a?(::String)
                     ::File.join ::File.dirname(repo), @opt[:group] + '.git'
                   else
                     repo[@opt[:group]]
                   end
          end
        end

        begin
          update_repo repo, file, data, @msg, @user, @email
        rescue ::Git::Error, ArgumentError => e
          logger.debug "open_error #{e} #{file}"
          begin
            grepo = ::Git.init repo
            crypt_init grepo
          rescue StandardError => create_error
            raise GitCryptError, "first '#{e.message}' was raised while opening git repo, then " \
                                 "'#{create_error.message}' was while trying to create git repo"
          end
          retry
        end
      end

      def update_repo(repo, file, data, msg, user, email)
        file = ::File.basename(file.to_s)
        if file.empty? || file == "." || file == ".."
          logger.error "Skipping configuration store: '#{file}' is not a valid filename"
          return
        end

        grepo = ::Git.open repo
        git_config grepo, 'user.name', user
        git_config grepo, 'user.email', email
        unlocked(grepo) do
          grepo.chdir do
            ::File.write(file, data)
            grepo.add(file)
            if changed?(grepo, file)
              grepo.commit(msg)
              @commitref = commits(grepo.log(1)).first.objectish
              true
            end
          end
        end
      end
    end
  end
end
