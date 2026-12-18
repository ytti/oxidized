# Deprecations
This page lists features, configuration options, models and platforms that are
deprecated in Oxidized and will be removed in a future release.

Deprecated features still work, but most of them log a warning when used.
Please migrate to the replacement before the planned removal.

| Deprecated                                    | Since      | Planned removal | Replacement                                            |
|-----------------------------------------------|------------|-----------------|--------------------------------------------------------|
| [Ruby 3.0 and Ruby 3.1](#ruby-30-and-ruby-31) | 0.38.1     | June 2028       | Ruby >= 3.2                                            |
| [Configuration `rest`](#configuration-rest)   | 0.33.0     | April 2027      | `extensions.oxidized-web`                              |
| [Configuration `log` and `use_syslog`](#configuration-log-and-use_syslog)    | 0.34.0 | April 2027 | `logger`                         |
| [Model `apc_aos`](#model-apc_aos)             | 0.36.0     | April 2027      | Model `ApcAos`                                         |
| [Fortigate variable `fortios_autoupdate`](#fortigate-variable-fortios_autoupdate) | 0.36.0 | not scheduled | Variable `fortigate_autoupdate` |
| [Output `gitcrypt`](#output-gitcrypt)         | unreleased | December 2027   | Output `git`                                           |
| [Hook type `githubrepo`](#hook-type-githubrepo) | unreleased | December 2027 | Hook type `gitremote`                                  |
| [Extensions receiving `Nodes`](#extensions-receiving-nodes-oxidized-web--0190) | unreleased | June 2027 | `Oxidized::Extensions::API` |
| [`@node.auth[:username]` and `@node.auth[:password]`](#nodeauthusername-and-nodeauthpassword) | unreleased | December 2027 | `@node.username`, `@node.password`, `Node#credentials=` |

## Ruby 3.0 and Ruby 3.1
Ruby 3.0 and 3.1 have reached their end of life (3.0 in April 2024, 3.1 in
March 2025) and no longer receive security fixes. Please upgrade to Ruby 3.2 or
newer. Oxidized logs a warning at startup when running on Ruby < 3.2.

Support for Ruby 3.0 and 3.1 is planned to be removed in June 2028, when
Debian LTS for Debian 12 ends. By then, none of the LTS distributions below
is supported any more without paid extended support.

### LTS distributions without Ruby >= 3.2
Oxidized tries to support the Ruby versions of the LTS releases of common
Linux distributions. These still ship Ruby 3.0 or 3.1 as their system Ruby
(as of November 2026):

| Distribution      | System Ruby | End of support            | Extended support |
|-------------------|-------------|---------------------------|------------------|
| Ubuntu 22.04 LTS  | 3.0         | June 2027 (standard)      | April 2032 (ESM) |
| Debian 12         | 3.1         | June 2028 (Debian LTS)    | June 2033 (ELTS) |
| RHEL 9 and clones | 3.0         | May 2027 (full support)   | May 2032         |

Notes:
- Ubuntu 24.04 (Ruby 3.2), Ubuntu 26.04 and Debian 13 (Ruby 3.3) are not
  affected.
- RHEL 8 and 9 provide newer Ruby versions as AppStream module streams
  (e.g. `ruby:3.3`), so they can run Ruby >= 3.2 without the system Ruby.
- On any distribution, a newer Ruby can be installed with a Ruby version
  manager (rbenv, ruby-install, ...) or Oxidized can be run from the
  [docker image](Docker.md).

### Removal must be coordinated with oxidized-web
Raising `required_ruby_version` in Oxidized must be coordinated with
[oxidized-web](https://github.com/ytti/oxidized-web):
- oxidized-web depends on oxidized, and oxidized has oxidized-web as a
  development dependency. Both CIs install the other gem and test the
  same Ruby versions (3.0 and 3.1 on `ubuntu-24.04`, 3.2 and newer on
  `ubuntu-latest`).
- If only one of them drops Ruby 3.0 and 3.1, the CI of the other one
  breaks on those versions, or bundler silently resolves an older release
  of the gem that still supports them, so the tests no longer run against
  the current code.
- Both gems should therefore raise `required_ruby_version` and remove
  Ruby 3.0 and 3.1 from `.github/workflows/ruby.yml` in releases that are
  published together.

### Development dependencies held back
Some development dependencies have dropped Ruby 3.0 and 3.1, so their version
constraints in `oxidized.gemspec` are kept loose enough for bundler to
resolve an older version on these Rubies:

| Gem       | Constraint | Ruby 3.0 and 3.1 | Newer versions need             |
|-----------|------------|------------------|---------------------------------|
| simplecov | `>= 0.22`  | 0.22             | Ruby >= 3.2 (1.0), >= 3.3 (1.3) |
| git       | `>= 2.0`   | 3.1              | Ruby >= 3.2 (5.4), >= 3.3 (6.0) |

When Ruby 3.0 and 3.1 are removed, tighten these constraints again (e.g.
simplecov `~> 1.0`; versions >= 1.3 also drop Ruby 3.2).

### ruby-git compatibility in `output/gitcrypt`
The replacements for the ruby-git APIs removed in 6.0 (`config_set`,
`status_info`, `Log#execute`) need ruby-git >= 5.4, which requires Ruby >= 3.2.
`lib/oxidized/output/gitcrypt.rb` therefore uses them when available and falls
back to the old calls (`config`, `status`, `Log#each`/`first`) otherwise. When
Ruby 3.0 and 3.1 are removed, drop the fallbacks (`git_config`, `changed?` and
`commits`), call the new API directly and set the `git` constraint to `>= 5.4`.

## Configuration `rest`
The old syntax `rest: 127.0.0.1:8888/prefix` to configure oxidized-web has been
replaced by `extensions.oxidized-web`, which needs oxidized-web 0.16.0 or later.
When `rest` is configured, Oxidized logs a warning. If `extensions.oxidized-web`
is loaded (`load: true`), `rest` is ignored; otherwise oxidized-web is started
with the configuration of `rest`.

See [Configuration](Configuration.md#oxidized-web-restful-api-and-web-interface).

## Configuration `log` and `use_syslog`
Oxidized 0.34.0 introduced a new logging system based on
[Semantic Logger](https://logger.rocketjob.io/). The old configuration options
`log` and `use_syslog` still work but log a warning. Remove them and configure
the `logger` section instead.

See [Logging](Configuration.md#logging).

## Model `apc_aos`
The old model `apc_aos` only supports SCP and FTP. It has been replaced by the
model `ApcAos`, which also supports SSH. Change the model of your nodes from
`apc_aos` to `apcaos`.

See [APC Model Notes](Model-Notes/APC.md).

## Fortigate variable `fortios_autoupdate`
The variable `fortios_autoupdate` of the model `fortigate` has been renamed to
`fortigate_autoupdate`.

See [Fortinet Model Notes](Model-Notes/Fortinet.md#autoupdate).

## Output `gitcrypt`
The output `gitcrypt` is deprecated, as its design does not fit Oxidized:
- `git-crypt` decrypts the whole working tree on unlock and encrypts it again
  on lock. Oxidized accesses the repository from several threads (workers,
  oxidized-web), so every access has to be serialized with a global lock.
- The configurations are readable in plain text in the working tree whenever
  the repository is unlocked; the encryption only protects the commits, e.g.
  in a pushed copy of the repository.
- Encryption and decryption only work through the `git` and `git-crypt`
  executables, so the output cannot use a Ruby library such as Rugged (used by
  the output `git`) and has to call external commands.

It is also apparently hardly used: in Oxidized 0.38.1 and earlier, `fetch`
returned the lock status instead of the configuration, and `get_version`
(showing an old version in oxidized-web) returned the encrypted content. A
report about these symptoms from 2019
([#1714](https://github.com/ytti/oxidized/issues/1714)) remained unanswered;
its author switched to the output `git` on an encrypted file system.

Oxidized logs a warning at startup when it is used.

Use the output [`git`](Outputs.md#output-git) instead. If the configurations
must be encrypted at rest, store the repository on an encrypted file system.

The history of an existing gitcrypt repository cannot be read by the output
`git`, as its blobs are encrypted. Start a new repository with the output
`git` and keep the old one as an archive; it can still be read with
`git-crypt unlock` and `git log`/`git show`.

When the output is removed, also remove:
- `lib/oxidized/output/gitcrypt.rb` and `spec/output/gitcrypt_spec.rb`
- the development dependency on `git` in `oxidized.gemspec`
- the section "Output: Git-Crypt" in [Outputs](Outputs.md#output-git-crypt)
- in `README.md`, the entry in the table of contents and the mentions of
  GIT-Crypt in the description of the outputs
- the mention of gitcrypt in the `slackdiff` section of [Hooks](Hooks.md)
- in this file, the section
  [ruby-git compatibility in `output/gitcrypt`](#ruby-git-compatibility-in-outputgitcrypt)
  and the row `git` in
  [Development dependencies held back](#development-dependencies-held-back)

## Hook type `githubrepo`
The hook type `githubrepo` has been renamed to `gitremote`, as it pushes to
any git server, not only to GitHub
([#3835](https://github.com/ytti/oxidized/issues/3835)). The old name still
works and logs a warning when the hook is configured.

Replace `type: githubrepo` with `type: gitremote` in the `hooks` section of
your configuration; the configuration keys are unchanged. See
[Hook type: gitremote](Hooks.md#hook-type-gitremote).

When the old name is removed, also remove `lib/oxidized/hook/githubrepo.rb`,
`spec/hook/githubrepo_spec.rb` and the test for `githubrepo` in
`spec/manager_spec.rb`.

## Extensions receiving `Nodes` (oxidized-web <= 0.19.0)
Up to oxidized-web 0.19.0, Oxidized passed its internal node list (`Nodes`)
to oxidized-web (`Oxidized::API::Web.new(nodes, configuration)`). oxidized-web
called methods of `Nodes` and read internal objects such as `Node::Stats`,
so any change to these internals could break it.

Extensions now register themselves with `Oxidized::Extensions.register` and
use [`Oxidized::Extensions::API`](Ruby-API.md#extensions),
which returns plain data and raises exceptions instead of returning error
strings. An oxidized-web version that does not register itself still works,
but Oxidized logs a warning at startup. Update oxidized-web to a version using
`Oxidized::Extensions::API`.

On the legacy path, fetching the configuration of a node without a stored
configuration returns `'node not found'` for every output, including the
output file, which used to return `nil`. The configuration search of
oxidized-web <= 0.19.0 may therefore match the text `node not found`.

When the legacy path is removed, also remove:
- the legacy path in `Extensions.load` (`legacy_web`) and
  `Extensions::API.legacy_nodes`
- the deprecated methods `Nodes#show`, `#fetch`, `#version`, `#get_version`
  and `#get_diff` and their tests in `spec/nodes_spec.rb`

## `@node.auth[:username]` and `@node.auth[:password]`
`username` and `password` may be lists of credentials (see
[Multiple credentials](Configuration.md#multiple-credentials)), so the
credentials of a node are now stored as two lists in `@node.auth`
(`usernames:` and `passwords:`).

`@node.auth[:username]` and `@node.auth[:password]` still work and log a
warning once per caller:
- reading them returns the pair that logged in, like `@node.username` and
  `@node.password`;
- setting them, as oxidized-script did, replaces the credentials with a single
  pair, like `Node#credentials=`.

Custom models should use `@node.username` and `@node.password`. Code using
Oxidized as a library should set the credentials with
`node.credentials = [[username, password]]`. See
[Node credentials](Ruby-API.md#node-credentials).

When the old keys are removed, remove the methods `[]` and `[]=` of
`Oxidized::Node::Auth` and their tests in `spec/node_spec.rb`.
