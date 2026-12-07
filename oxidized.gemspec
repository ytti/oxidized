lib = File.expand_path('lib', __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'oxidized/version'

Gem::Specification.new do |s|
  s.name              = 'oxidized'
  s.version           = Oxidized::VERSION
  s.licenses          = %w[Apache-2.0]
  s.platform          = Gem::Platform::RUBY
  s.authors           = ['Oxidized Developers']
  s.homepage          = 'https://github.com/ytti/oxidized'
  s.summary           = 'Network device configuration backup tool'
  s.description       = 'software to fetch configuration from network devices and store them'
  s.executables       = %w[oxidized oxidized-device2yaml]
  s.files             = Dir['lib/**/*.rb', 'extra/**/*', 'docs/**/*.md'].select { |f| File.file?(f) } +
                        s.executables.map { |e| "bin/#{e}" } +
                        %w[CHANGELOG.md CONTRIBUTING.md LICENSE README.md]
  s.require_path      = 'lib'

  s.metadata['source_code_uri']       = 'https://github.com/ytti/oxidized'
  s.metadata['changelog_uri']         = 'https://github.com/ytti/oxidized/blob/master/CHANGELOG.md'
  s.metadata['bug_tracker_uri']       = 'https://github.com/ytti/oxidized/issues'
  s.metadata['rubygems_mfa_required'] = 'true'

  # Ruby version strategy
  #
  # We try to keep the minimum version of Ruby to match supported LTS versions
  # of common Linux distributions, as long as the maintenance effort remains
  # reasonable.
  s.required_ruby_version = '>= 3.0'

  # Gemspec strategy
  #
  # For dependency and optional dependencies, we try to set the minimal
  # dependency lower or equal to the Debian 13 "Trixie" package version,
  # so that native packages can be used.
  # We limit the maximal minor version so that dependabot can warn about new
  # major versions and we can test them before activating them in Oxidized.

  s.add_dependency 'asetus',               '~> 0.4'
  s.add_dependency 'bcrypt_pbkdf',         '~> 1.0'
  s.add_dependency 'net-ftp',              '~> 0.2'
  s.add_dependency 'net-http-digest_auth', '~> 1.4'
  # Net-SSH require a newer version than Debian 13 provides.
  s.add_dependency 'net-ssh',              '~> 8.1'
  s.add_dependency 'net-telnet',           '~> 0.2'
  s.add_dependency 'psych',                '~> 5.0'
  s.add_dependency 'rugged',               '~> 1.9'
  s.add_dependency 'semantic_logger',      '>= 4.17', '< 6'
  s.add_dependency 'slop',                 '~> 4.6'
  s.add_dependency 'syslog',               '~> 0.3'
  s.add_dependency 'syslog_protocol',      '~> 0.9'

  s.add_development_dependency 'minitest',         '>= 5.18', '<7'
  s.add_development_dependency 'mocha',            '>= 2.1', '<4'
  s.add_development_dependency 'pry',              '~> 0.15'
  s.add_development_dependency 'rake',             '~> 13.0'
  # Rubocop introduces new rules in minor versions, so we limit automatic updates to patches
  s.add_development_dependency 'rubocop',          '~> 1.93.0'
  s.add_development_dependency 'rubocop-minitest', '~> 0.41.0'
  s.add_development_dependency 'rubocop-rake',     '~> 0.7.0'
  s.add_development_dependency 'rubocop-sequel',   '~> 0.4.0'
  # simplecov >= 1.0 needs Ruby >= 3.2 (>= 1.3 needs Ruby >= 3.3). Allow 0.22 so
  # bundler can resolve a version for Ruby 3.0 and 3.1, see docs/Deprecated.md
  s.add_development_dependency 'simplecov',        '>= 0.22'

  # Optional runtime libraries, needed here for the unit tests
  # Used by output/gitcrypt
  # git 6.0 removes APIs used by output/gitcrypt.rb (config, status, Log#first)
  s.add_development_dependency 'git',               '>= 2.0', '< 6'
  # Used by input/scp (e.g. model apc_aos).
  # Requires a newer version than Debian 13 provides.
  s.add_development_dependency 'net-scp',           '~> 4.2'
  # Used by input/tftp (e.g. model alvarion)
  s.add_development_dependency 'net-tftp',          '~> 0.1.0'
  # Used by model panos_api
  s.add_development_dependency 'nokogiri',          '>= 1.16', '< 2'
  s.add_development_dependency 'oxidized-web',      '>= 0.19.0'
  # Used by hook/ciscosparkdiff
  s.add_development_dependency 'cisco_spark',       '>= 0.3'
  # Used by hook/slackdiff
  s.add_development_dependency 'slack-ruby-client', '>= 2.0'
  # Used by hook/xmppdiff; xmpp4r requires rexml without declaring it
  s.add_development_dependency 'rexml',             '>= 3.2'
  s.add_development_dependency 'xmpp4r',            '>= 0.5'
  # Used by model ftd
  s.add_development_dependency 'rubyzip',           '>= 2.3.2', '< 4'
  # Used by source/sql
  s.add_development_dependency 'sequel',            '>= 5.63.0', '< 6'
end
