# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- ssh, scp: `username` and `password` accept lists of the same length; the next pair is tried only when the device rejects the previous one. A later SSH or SCP login in the same run starts with the pair that logged in. The position of the pair is `auth_index` in the node hashes of `Extensions::API` (API version 2) and `OX_AUTH_INDEX` in the exec hook. `Node#credentials=` replaces the configured credentials (@kamahat)

### Changed
- node: `Node#auth` holds the lists `usernames` and `passwords`. Models and inputs use `Node#username` and `Node#password`, the credentials that logged in (the first ones before a login), instead of `auth[:username]` and `auth[:password]` (@kamahat)

### Deprecated
- node: `@node.auth[:username]` and `@node.auth[:password]` are deprecated and planned to be removed in December 2027. They still work on the credentials that logged in and log a warning. Use `@node.username`, `@node.password` and `Node#credentials=`. See [docs/Deprecated.md](docs/Deprecated.md#nodeauthusername-and-nodeauthpassword) (@kamahat)

### Removed

### Fixed
- nodes: a reload of the source keeps the error and, when the credentials are unchanged, the credentials position of the last run, not only its stats; a new run clears the error of the previous one (@kamahat)

### Security
- output/file: node names and groups can no longer escape the configured directories (e.g. with `..`) (@robertcheramy)


## [1.0.0 - 2026-12-18]

### Release Notes
Version 1.0.0 does not mean breaking changes. The step from 0.38 to 1.0.0 reflects the maturity Oxidized has reached after many years in production use with more than 150 supported device types. Upgrading from 0.38.1 is like upgrading to any other minor release: existing configurations keep working without changes. As usual, read the notes below if you run oxidized-web or custom models, outputs or hooks.

This release also prepares Oxidized for upcoming changes:
- Deprecated features will be removed after their planned removal date. Until then they keep working and log a warning; [docs/Deprecated.md](docs/Deprecated.md) lists their replacements and removal dates. Breaking changes and the removal of relevant deprecated features increment the major version.
- Oxidized will store its internal state in a database instead of keeping it in memory. To allow this without breaking extensions, oxidized-web and other extensions should access Oxidized only through the new `Oxidized::Extensions::API`, see [docs/Ruby-API.md](docs/Ruby-API.md#extensions).

Oxidized now handles all device output as ASCII-8BIT (binary) internally, independent of the locale. Re-tagging and scrubbing for display is done by consumers such as oxidized-web, which is now required in version 0.19.0 or later.

Custom models (e.g. in `~/.config/oxidized/model`) that use non-ASCII characters in regular expressions or string operations (`gsub`, `include?`, `+`, interpolation) may now fail with `Encoding::CompatibilityError`, as device output is always binary. Make such literals binary as well, e.g. `"é".b` instead of `"é"`. The models shipped with Oxidized are not affected.

Outputs now raise `Oxidized::ConfigNotFound`, `Oxidized::VersionNotFound` or `Oxidized::NotSupported` instead of returning strings such as `'node not found'` or `'no diffs'`. Custom outputs should do the same, and custom hooks calling `fetch`, `version`, `get_version` or `get_diff` must rescue these exceptions instead of comparing the return value.

The hook type `githubrepo` is renamed to `gitremote`; the old name still works but is deprecated. The hook no longer fetches and merges the remote before pushing: if the remote has commits missing locally, the push is rejected. See [docs/Hooks.md](docs/Hooks.md#one-oxidized-instance-per-remote-repository).

### Added
- srlinux: add Nokia SR Linux support (@ohai89)
- refinements: add `String#gsub_blocks` to process IOS-style (indented) and bracket-style (`{`, `[`, `(`) configuration blocks (@robertcheramy)
- refinements: add `String#keep_blocks` and `String#reject_blocks` to keep or remove specific configuration blocks (@robertcheramy)
- sofinet: new model for Sofinet SOFOS switches (@torshhh)
- enterprise_sonic: add opt-in CONFIG_DB JSON collection with `config_db_backup: true` for Linux-shell logins (@ohai89)
- extensions: extensions register with `Oxidized::Extensions.register` and use `Oxidized::Extensions::API` instead of the internal node list. See [docs/Ruby-API.md](docs/Ruby-API.md#extensions) (@robertcheramy)

### Changed
- hooks: rename the hook type `githubrepo` to `gitremote`, as it works with any git server. Fixes #3835 (@robertcheramy)
- apcaos: "Next Battery Replacement Date" is no longer a significant change (@robertcheramy)
- gitremote (formerly githubrepo): no longer fetches and merges the remote before pushing. The local repository is the source of truth; if the remote has commits missing locally, the push is rejected and an error is logged. See [docs/Hooks.md](docs/Hooks.md#one-oxidized-instance-per-remote-repository) (@robertcheramy)
- core: the startup warning for outdated oxidized-web now applies to versions older than 0.19.0 (@robertcheramy)
- core: handle all device output as ASCII-8BIT regardless of the locale. Fixes #3982 (@robertcheramy)
- hooks (slackdiff, xmppdiff, ciscosparkdiff) and output/http: convert the config or diff to UTF-8 (invalid bytes are replaced) before sending it, as the underlying libraries cannot transport binary strings (@robertcheramy)
- ios, eltex, asa, tmos: use `String#gsub_blocks` to process configuration blocks instead of multiline regular expressions (@robertcheramy)
- output/gitcrypt: support ruby-git 6.0 while keeping compatibility with older versions (@robertcheramy)
- hooks (slackdiff, xmppdiff, ciscosparkdiff): share the common diff handling in the new base class `Oxidized::DiffHook`. ciscosparkdiff and xmppdiff no longer fail when the output cannot produce a diff, and all three log a warning instead of failing with outputs without diff support (file, http) (@robertcheramy)
- outputs: raise exceptions (`ConfigNotFound`, `VersionNotFound`, `NotSupported`) instead of returning error strings or `nil` (@robertcheramy)
- docs/Sources.md: document mapping of nested JSON keys, `ip` and `hosts_location` in the http source, with a LibreNMS example (@robertcheramy)

### Deprecated
- hooks: the hook type `githubrepo` is deprecated, logs a warning and is planned to be removed in December 2027. Use `gitremote` instead. See [docs/Deprecated.md](docs/Deprecated.md#hook-type-githubrepo) (@robertcheramy)
- extensions: passing the internal node list (`Nodes`) to extensions, used by oxidized-web <= 0.19.0, is deprecated and planned to be removed in June 2027. See [docs/Deprecated.md](docs/Deprecated.md#extensions-receiving-nodes-oxidized-web--0190) (@robertcheramy)
- output/gitcrypt: the output is deprecated and planned to be removed in December 2027. Use the output `git` instead. See [docs/Deprecated.md](docs/Deprecated.md#output-gitcrypt) (@robertcheramy)

### Removed
- Configuration option `input.utf8_encoded`, removed without a deprecation period as it has no function any more. It is silently ignored if still present in the configuration (@robertcheramy)
- model supermicro, deprecated since 0.22.0. Use the model `edgecos` instead (@robertcheramy)

### Fixed
- nodes: consistently identify a node by its group and name, as the same name may exist in several groups (@robertcheramy)
- output/file: do not fetch the configuration of a node with the same name in another group (@robertcheramy)
- worker: do not crash when the source returns no nodes on reload (@robertcheramy)
- nodes: an empty group (e.g. an empty group column in the csv source) is treated as no group, instead of producing the full name `/node` (@robertcheramy)
- hooks (slackdiff, xmppdiff, ciscosparkdiff): do not post git header lines such as `+++ b/node` when the header is longer than four lines (e.g. for the first backup of a node), which also made xmppdiff report the change as interesting (@robertcheramy)
- nodes: keep the current node list when the source fails while reloading (e.g. connection refused by source http), instead of crashing Oxidized. When the source fails at startup, Oxidized exits with an error message and without a crashfile (@robertcheramy)
- device2yaml, input/debugyaml: keep the trailing newline of command outputs (e.g. in SSH exec mode) in YAML simulation files, and do not insert empty lines when the output is received in chunks ending with a newline (@robertcheramy)
- tmos: keep real settings such as `size` of `sys disk logical-disk`; checksum, revision, size and time metadata are now only removed from the objects that carry them (@robertcheramy)
- output/gitcrypt: `fetch` returns the configuration instead of the lock status (@robertcheramy)
- output/gitcrypt: lock the repository again after listing the versions of a node, and do not try to lock it when it cannot be opened (@robertcheramy)
- output/gitcrypt: serialize unlocking and locking across threads, so that a lock from one thread (e.g. oxidized-web listing versions) cannot cause a configuration to be committed unencrypted (@robertcheramy)
- output/gitcrypt: `get_version` finds nodes stored in a group directory (`single_repo` with groups) and returns the content unchanged, including the trailing newline (@robertcheramy)
- output/gitcrypt: `get_version` returns the decrypted configuration instead of the encrypted blob (@robertcheramy)
- enterprise_sonic: exit both sonic-cli and the Linux shell when `admin: true` (@ohai89)
- config: `Oxidized.config` loads the configuration on first use instead of failing with `uninitialized class variable @@asetus in Oxidized` when `Oxidized::Config.load` has not been called, e.g. when Oxidized is used as a library by oxidized-script. `Oxidized.config_loaded?` tells whether it has been loaded (@nickhilliard)
- stats: keep at most `stats.history_size` jobs per status instead of one more (@robertcheramy)
- cli: `--show-exhaustive-config` uses the configuration given with `--home-dir` and `--config-file` (@robertcheramy)
- itmgos: hide NTP authentication keys when `remove_secret` is set. Their command ends in the key format, not in the secret's name, so the key was left in the stored configuration (@ryanhoggpm)

### Security
- output/gitcrypt: `get_diff` rejects revisions that look like a command-line option, as ruby-git < 2.2 passes them to `git diff` (e.g. `--output=<file>` writes a file) (@robertcheramy)


## [0.38.1 - 2026-12-04]
### Release Notes
This patch release mainly exists to update oxidized-web in the Docker container, plus a few small changes.

### Added
- Add yunshan as model_map in the default config (@systeembeheerder)
- docs/Deprecated.md lists deprecated features and their planned removal (@robertcheramy)
- device2yaml: install the script as the `oxidized-device2yaml` command with the oxidized gem (@robertcheramy)

### Changed
- Ruby 3.0 and 3.1 are deprecated, support is planned to be removed in June 2028. Oxidized logs a warning at startup. See [docs/Deprecated.md](docs/Deprecated.md) (@robertcheramy)
- Log the Oxidized version at startup (@robertcheramy)

### Fixed
- fastiron: accept factory-default Ruckus ICX system names, which contain a space, as a prompt. Fixes #3893 (@lidongze1002)
- aoscx: normalize the padding after hidden temperatures, so values crossing 10 °C no longer produce a diff (@steveneppler)
- support: redact the `pass` key of the http source (@Mitchx-Dev)
- fortios: remove `System time` from the output, as it changes on every run (@TafkaMax)
- ios: prevent double-masking of `server-key` secrets, which resulted in `<secret hidden> <secret hidden>` (@Skorvol)


## [0.38.0 - 2026-11-16]
### Release Notes
The git and gitcrypt outputs no longer provide the `:date` field in the node versions, as it was only used by oxidized-web <= 0.16.0. You need oxidized-web >= 0.17.0, older versions will fail to display node versions and diffs.

Oxidized no longer patches Puma's signal handling (needed for Puma 8). With oxidized-web < 0.17.0, Puma takes over the INT, TERM and HUP signals again. Oxidized logs a warning at startup if it finds such a version.

When loading a single node (`oxs <host>` in oxidized-script, `/reload?node=<host>` in oxidized-web), the node name must now match exactly. Previously, a node also matched when its name was contained in the requested name, so `oxs router10` could run on `router1`.

net-ssh >= 8.0 requires Diffie-Hellman group exchange groups of at least 2048 bits (previously 1024). Old devices offering only 1024-bit groups fail to connect; set the variable `ssh_minimum_dh_bits: 1024` for them.

net-ssh >= 8.0 parses the OpenSSH configuration files (`~/.ssh/config`, `/etc/ssh/ssh_config`) more strictly, including `KexAlgorithms`, `PubkeyAcceptedAlgorithms` and `-` algorithm lists. This may change the algorithm negotiation; see [OpenSSH configuration files](docs/Inputs.md#openssh-configuration-files).

net-ssh >= 8.1 changed how RSA keys are offered, which may break public key authentication on some devices; see [SSH public key algorithms](docs/Inputs.md#ssh-public-key-algorithms).

### Added
- device2yaml: add port option (@systeembeheerder)
- itmgos: new model for Lantronix IT Management Gateway OS (SLC 8000, SLC 9000, EMG, SLB console servers), with simulation data and unit tests (@ryanhoggpm)
- vrp: add simulation data for Huawei YunShan OS with VRP model (@systeembeheerder)
- iosxr: add show vesion (@Mascherus, @systeembeheerder)
- cnos: remove transceiver DDM data (@freddy36)
- cnos: add show license output (@freddy36)
- cnos: add FS-S5850 simulation data (@freddy36)
- eatonnetwork: model unit test (@thanegill)
- source/sql: support defining port in configuration. Closes #3853 (@ytti)
- vsololt: new model for VSOL GPON OLT (@Vantomas)
- tplink: add simulation data and unit tests for the TP-Link DeltaStream DS-P7001-08 GPON OLT (@Vantomas)
- device2yaml: add `-n`/`--newline` option to set the command line terminator (e.g. `-n "\r\n"`) for devices that submit a command only on a carriage return; the terminator is recorded as a `command_newline` key in the generated YAML (@Vantomas)
- ftd: new model for Cisco FTD via HTTP; requires the optional rubyzip gem (@mgrocock-cwcs, @robertcheramy)
- AGENTS.md: add guidance for AI coding agents, and document the AI contribution policy in CONTRIBUTING.md (@robertcheramy)
- refinements: add `String#rstrip_lines` to strip trailing whitespace from each line (@thanegill)
- ssh: add the `ssh_pubkey_algorithms` variable to choose the public key signature algorithms, for devices that disconnect on `rsa-sha2-*` such as Huawei SmartAX. Closes #2875 (@fmcglinn)
- ssh: add the `ssh_minimum_dh_bits` variable to accept Diffie-Hellman groups smaller than 2048 bits on old devices (@robertcheramy)

### Changed
- vyos: add commit info (@systeembeheerder)
- vrp: ignore `!Last configuration was updated/saved at` lines when `output_store_mode` is `on_significant`. Closes #3958 (@robertcheramy)
- docker: set LANG=C.UTF-8. Fixes #3690 (@ytti)
- routeros: remove intermittent POE `voltage_on_poe-in` comment (@hendrikbl)
- tplink: use `\r\n` as the line terminator in pre_logout, required for the model unit tests to work (@Vantomas)
- ssh: change max_window_size from 138k to 2MB to avoid triggering Mikrotik bug. Closes #3867 (@ytti)
- CI: run Ruby 3.0 and 3.1 on ubuntu-24.04, as ubuntu-26.04 (ubuntu-latest) only provides Ruby >= 3.2 (@robertcheramy)
- README: document libgpg-error-dev as a dependency on Debian and Ubuntu, and libjitterentropy3-dev as a dependency on Ubuntu 26.04 (Ubuntu bug #2158026) (@robertcheramy)
- core: log a warning at startup when the loaded oxidized-web is older than 0.17.0 (@robertcheramy)
- ssh: require net-ssh ~> 8.1 and net-scp ~> 4.2, newer than the Debian 13 packages; the Docker image installs them as gems (@robertcheramy)
- ssh: drop the ed25519 gem dependency and the x25519 gem in the Docker image, as net-ssh 8 uses OpenSSL for Ed25519 and Curve25519 (@robertcheramy)
- ssh, scp: log a warning instead of creating a crashfile on a host key mismatch (`secure: true`) and on an unsupported key type (@robertcheramy)
- ingate: redact secrets (private keys, passwords, secrets, passphrases, pre-shared keys, tokens and the SNMP community) when remove_secret is set (@thanegill)
- http: support overriding port (@mgrocock-cwcs)
- http: support DELETE method (@mgrocock-cwcs)
- tmos: strip volatile object metadata (checksum, revision, size, create/update time and author) from `tmsh -q list` and the partition configs (@dahlmo)
- panos_api: back up the running configuration with `show config running` instead of the candidate configuration export. A custom admin role now needs the XML API `Operational Requests` permission; set `panos_api_candidate: true` to keep the previous behaviour. Fixes #2759 (@macmandr197)
- gemspec: add nokogiri as a development dependency for the panos_api unit tests (@macmandr197)
- gemspec: document which component needs each optional dependency (@robertcheramy)
- output/git: skip walking the git logs in the version cache when HEAD did not change, speeding up node lists in oxidized-web. Closes #3895 (@zaits07)
- output/git: reduce the memory footprint of the version cache by deduplicating author and message strings (@robertcheramy)
- output/git, output/gitcrypt: remove the `:date` field from node versions, use `:time` instead. Requires oxidized-web >= 0.17.0 (@robertcheramy)
- garderos: replace `show system version` & `show system serial` with `show system information` and `show hardware all` to get more hardware details (@robertcheramy)
- docs: document in Docker.md how to extend the official image with additional gems or packages, as the image no longer ships build tools or `/sbin/my_init` since the move to debian:trixie-slim. Closes #3897 (@joewaltman)
- ATOMS tests: fail instead of skip when test data cannot be loaded (@robertcheramy)
- procurve: rstrip trailing whitespace from commented command sections (@thanegill)
- adtran, aosw, c4cmts, coriantgroove, dlink, dlinknextgen, enterasys, hpebladesystem, junos, mtrlrfs, procurve, routeros, xos, zhoneolt: use the `cut_*` and `rstrip_lines` refinements instead of custom code (@thanegill)
- arbos, aricentiss, asa, asternos, bdcom, comnetms, dellx, dnos, eciapollo, edgeos, fiberdriver, firelinuxos, ftos, ibos, kornfeldos, masteros, mlnxos, ndms, necix, netgear, netscaler, ocnos, onefinity, openbsd, os10, os6, panos, screenos, sgos, siklu, sonicos, tdre, telco, tplink, viptela, voltaire, vyatta: use the `cut_head`, `cut_tail` and `cut_both` refinements instead of slicing line arrays (@robertcheramy)
- acsw, aireos, br6910, ironware, slxos, sonicos, tplink: use endless ranges (`[n..]`) instead of `[n..-1]` (@robertcheramy)
- audiocodesmp, ciscosmb, ibos, kornfeldos, oneos: remove no-op `[0..-1]` slicing that only copied the configuration (@robertcheramy)
- rubocop: enable `Style/SlicingWithRange` and fix the offenses in hooks, telnet input, refinements and extra/syslog.rb (@robertcheramy)
- procurve: remove ANSI escape codes with `clean :escape_codes` and simplify the prompt regexp (@thanegill)
- procurve: redact the additional credentials exposed by `include-credentials` / `encrypt-credentials`, with unit tests (@thanegill)

### Fixed
- extra/oxidized.service: remove `KillSignal=SIGKILL`, Oxidized exits on SIGTERM since #3059 (@robertcheramy)
- signals: remove the `Puma::Signal` monkey patch, which broke Puma 8 (`undefined method 'list' for class Puma::Signal`) when Oxidized was loaded before Puma. The patch is no longer needed since oxidized-web 0.17.0 (ytti/oxidized-web#357) starts `Puma::Server` directly instead of using the Puma launcher. With oxidized-web < 0.17.0, Puma traps INT, TERM and HUP again (@robertcheramy)
- output/git: `get_diff` only returns the diff of the requested node when a commit contains several nodes (@robertcheramy)
- output/gitcrypt: `get_diff` only returns the diff of the requested node when a commit contains several nodes, and works with groups in a single repository (@robertcheramy)
- output/gitcrypt: reference the `git` gem as `::Git`, as `Git` resolved to `Oxidized::Output::Git` when the git output was loaded too (@robertcheramy)
- input/cli: raise an error when a requested login credential is missing. Fixes #3700 (@robertcheramy)
- eos: hide the community string / v3 user in snmp-server host lines. Fixes #3882 (@FusionBrah)
- aoscx: mask the community string in snmp-server host lines instead of the token after the host address. Fixes #3881 (@FusionBrah)
- fortigate: answer the `Do you want to continue? (y/n)` prompt from `diagnose hardware deviceinfo psu`. Fixes #3940 (@suryakant-source)
- fastiron: answer the pager prompt with a space and strip ANSI escape sequences, as `skip-page-display` is not available to users without enable rights. Fixes #3819 (@FusionBrah)
- junos: redact cleartext passwords embedded in archive-site URLs. Fixes #3640 (@KalebFenley, @robertcheramy)
- nxos: hide the auth key of snmp-server users without priv (@robertcheramy)
- siklu: allow parenthesis in prompt. Fixes #3841 (@ytti)
- fortios: allow parenthesis in prompt. Fixes #3846 (@ytti)
- os6: hide snmp-server community strings in the secret filter (@Jurgen1994)
- fortigate: prompt can contain HA cluster status. Fixes #3846 (@robertcheramy)
- aoscx: hide power consumption on rows where PSU output is N/A. Fixes #3864 (@FusionBrah)
- aoscx: hide input voltage readings in "show environment power-supply input-voltage". Fixes #3864 (@FusionBrah)
- source: return the decrypted contents of a `gpg`-encrypted source as an IO object, so JSONFile (and any source reading via `#read`) loads it instead of crashing with a `NoMethodError`. Fixes #3879 (@youdie006)
- output/git: fix the version cache losing commits made within the same second or during a cache update. Log an error and rebuild the cache if the git history has been rewritten while Oxidized is running (@robertcheramy)
- output/git: rebuild the git index from HEAD before each commit, so that changes merged by the githubrepo hook or pushed to the repository are no longer reverted by the next commit, and read configurations from HEAD instead of the index. Fixes #3887 (@robertcheramy)
- scp: rescue the `ArgumentError` net-scp raises when a device answers with an error message missing the `\2` prefix, so the node fails instead of crashing Oxidized. Fixes #3900 (@SAY-5)
- nodes: match the node name exactly when loading a single node, instead of matching the node name as a regexp against the requested name, which could select the wrong node (e.g. `router1` for `router10`) (@robertcheramy)
- core: expand `~` in `crash.directory` before writing crash dumps. Fixes #3945. (@wleeaf, @robertcheramy)
- junos: remove syntax error when there is no virtual chassis. Fixes #3922. (@dalejos, @robertcheramy)
- ssh: reject an `ssh_proxy` that is not `[user@]host` (RFC 1123 hostname, IPv4 or IPv6 address) and an `ssh_proxy_port` that is not an integer, so values from the source cannot inject shell commands or ssh options. Invalid ssh variables make the node fail with a warning (@robertcheramy)
- docs: Supported-OS-Types lists the F5OS, Grandstream HT8xx and Uplink EP4440 models under their model names (`f5os`, `grandstreamht8xx`, `uplinkolt`) instead of `tmos`, `grandstream` and `EP4440` (@rawsun007)
- awplus: remove stray BEL (0x07) character left from pager. Fixes #3919. (@cojumbo, @robertcheramy)
- procurve: hide the SNMP community on `snmp-server host <ip> community "<name>"` lines (@thanegill)
- procurve: hide local user password hashes (`password ... sha1 "<hash>"`) when remove_secret is true (@thanegill)
- debug logs no longer contain the node password, sensitive vars (e.g. `enable`) and the HTTP Authorization header (basic auth credentials, API tokens). The new `Oxidized::Redact` module hides them, using the same patterns as `oxidized --support` (@robertcheramy)

## [0.37.0 - 2026-05-20]
### Added
- routeros: support store mode `on_significant` (@infabo)
- model for Grandstream HT8xx (@mklopocki)
- Add --support option to gather system diagnostics (@robertcheramy)

### Changed
- input/ssh: validate that cmd is a String. See #3700 (@robertcheramy)
- junos: changed "show system license" regex to reduce notification noise for PTX routers. See #3794 (@ctomkow)
- ios: keep motherboard information in show version. Closes #3798 (@robertcheramy)
- aoscx: use oxidized filtering instead of "show system | exclude...". (@robertcheramy)
- input/*: rewrite debug logging; remove unused logging; input/ssh: write a YAML simulation file (@robertcheramy)
- truenas: capture app, replication, cloudsync configurations without constant changes. See #3795 (@neilschelly)
- Set Rake::TestTask to `verbose = false` since the behavior changed with rake 13.4.2 (@robertcheramy)

### Fixed
- VyOS: detect community string in SNMP traps. Fixes: #3793 (@nicolasberens)
- fortigate: show Part No. of SFPs. Fixes: #3800 (@robertcheramy)
- aoscx: Hide total power consumption (stacking). Fixes #3801 (@robertcheramy)
- linuxgeneric: fix prompt, telnet username and clean ANSI Escape Codes (@robertcheramy)
- cumulus: fix prompt (make : and space optional). Fixes #3812 (@robertcheramy)
- dlinknexgen: NULL byte handling. Fixes #3816 (@ziotibia81)
- nxos: hide snmpv3 priv key when remove_secret is true. Fixes: #3805 (@robertcheramy)
- tpink: use `\r\n` when sending commands and set `terminal length 0`. Fixes #3804 (@robertcheramy)


## [0.36.0 - 2026-03-31]
### Release Notes
The fortios model has been split into fortigate and fortios. You need the new fortigate model for FortiGate firewalls. Be sure to check the [Fortinet model notes](docs/Model-Notes/Fortinet.md) before upgrading.

The SCP gem is now an optional dependency as it will rarely be used - you must install it if you need it. It is still included in the docker image.

We may rework models in the future to clean up duplicated code (by using the macros or by inheriting from the Defacto model). To make sure your favorite model doesn’t break, please share [simulation files](/docs/DeviceSimulation.md) via issues or, preferably, pull requests, so we can detect when a change breaks a model.

### Added
- Support https mode, headers, and ssl verify for HTTP output (@bahirul)
- String refinements: introduce `keep_lines` and `reject_lines` methods (@robertcheramy)
- Support for storing configurations only on significant changes (@robertcheramy)
- Add support for Ivanti Secure Connect ISA models (@candleflip)
- smartbyte: new model for SmartByte switches (@freddy36)
- Support multiple input (@robertcheramy)
- apcaos model with SSH + SCP capabilities, deprecates apc_aos (@robertcheramy)
- exalink model for specific Cisco ExaLink Fusion (formerly Exablaze) switches (@obol89)
- source_node_transform hook, allows user to manipulate node data when loading from source (@ytti)
- docker image: publish major version tag (e.g. `0`) in addition to full semver tag on releases (@infabo)
- introduce the defacto model and macros for models (@ytti)

### Changed
- Refactored models: Use `keep_lines` and `reject_lines` in aosw, arubainstant, asa, efos, firelinuxos, fsos, ironware, mlnxos and perle (@robertcheramy)
- Refactor SSH and SCP into a common class SSHBase. Fixes #3597 (@robertcheramy)
- Modified models to support store mode on significant changes: ios, fortios, perle, ndms (@robertcheramy, @furriest)
- fortios: model rewrite and split into fortios and fortigate. Fixes #3680 (@robertcheramy)
- fortigate: Add PSU & SFP inventory (@robertcheramy)
- fortigate: move var fortios_autoupdate (deprecated) to fortigate_autoupdate (@robertcheramy)
- netgear: extended login and pager detection to add support for GS728TPv2 and GS752TPv2 (@weberc)
- comware: Hide snmp secrets for Comware (@iriseden)
- Aruba-CX : Hide secrets for Aruba-CX (@iriseden)

### Fixed
- VyOS: Only remove SNMP community, not route-maps. Fixes #3735 (@systeembeheerder)
- apc_aos: set comment to "; " to match comments in config.ini (@robertcheramy)
- h3c: fix overly permissive prompt regexp causing false matches. Fixes #3673 (@robertcheramy)
- extra/device2yaml.rb: fix \r being removed at end of line (@robertcheramy)
- perle: remove trailing \r (the device sends \r\r\n) (@robertcheramy)
- Reintroduce support for Ruby 3.0. Fixes #3688 (@robertcheramy)
- githubrepo: fix authentication with ssh-agent not working. Fixes #3420 (@robertcheramy)
- fastiron: adjust prompt to account for stacks, remove time from stack output. Fixes #3106 (@ManoftheSea)
- interval: fix fetching device configuration at oxidized start when interval is 0. Fixes #3746 (@tgr229)
- voss: more cleanup of constantly changing values (fan & temp) for at least Extreme Networks 7520-48Y-8C-FabricEngine (8.10.5.0) (@irrwitzer42)
- truenas: Added retry logic to use sudo for reading/dumping the configuration database if needed. Fixes #3767 (@neilschelly)
- aoscx: update regex to include 'N/A' in FAN speed parsing (@solrac200, @robertcheramy)
- nxos: show inventory for older models. Fixes #3779 (@scamp)

## [0.35.0 - 2025-12-04]
### Release Notes
- VyOS now has it's own model and should be used for supported VyOS versions instead of the Vyatta model.
- AosCX has been reworked and may break old OS versions. Submit an issue along with a YAML Simulation File if you encounter problems.
- TiMOS (deprecated model) has been removed. Use SROS.
- FortiOs will be reworked in release 0.36 (Issue #3680). Subscribe to the issue if you want to be informed and test the model before the release.
- ~~Support for Ruby 3.1 will be discontinued in release 0.36 (Issue #3688) if no one objects.~~

### Added
- Allow setting timeout on per node basis. Closes #3612 (@ytti)
- Added Vyos as individual model. Closes #3603 #3560 (@nicolasberens)
- Add metadata to models. Closes #3249 (@robertcheramy)
- perle: new model for console servers (@robertcheramy)
- Introduce [conditional commands](/docs/Ruby-API.md#conditional-commands) (@robertcheramy)

### Changed
- tnsr: added simulation data for older versions (@Vantomas)
- docker image: change default shell to bash. (@electrocret)
- refactor suppression of ANSI escape codes into model.rb (use `clean :escape_codes` in your model. Updated cumulus, garderos, mlnxos and vyos. (@robertcheramy)
- aoscx: rework handling of ANSI escape codes (@robertcheramy)
- docker: build on arm64 natively. Closes #3665 (@robertcheramy)
- docker image: move base image from phusion/baseimage to debian:trixie-slim (@robertcheramy)

### Fixed
- input/http: bracket IPv6 URI. Fixes #3620 (@ytti)
- tnsr: fixed prompt regex, sometimes --More-- pager is misplaced on older versions (@ClumsyAdmin)
- eatonnetwork: Update for firmware v2.2.0 #3634 (@thanegill)
- input/http: Corrected pagination causing duplicated nodes. Fixes #3676 (@kquilliam)
- many models: fix redundant regular expressions (@robertcheramy)
- timos: remove deprecated model timos. Use sros. #3617 (@robertcheramy)
- fsos: set terminal width to 0. Fixes #3576 (@robertcheramy)
- aoscx: rework environmental data anonymization. Fixes #3568 (@robertcheramy, inspired by PR #3653 by @martadams89)
- netgear: fix prompt issues caused by ANSI escape codes. Fixes #3287 (@robertcheramy)
- remove redundant dependency on bundler producing a CI failure on ruby-head (@robertcheramy)
- nxos: use "show inventory" when "show inventory all" is not supported. Fixes #3657 (@robertcheramy)
- arubainstant: handle spaces/parentheses in AP names and add Zone column. Fixes #3611 (@iRomanyshyn, @robertcheramy)
- core: fix "undefined method `[]' for nil" when only extensions: configured. Fixes: #3607 (@robertcheramy)


## [0.34.3 - 2025-08-05]
This release fixes an issue preventing /node/show/<hostname> to work in oxidized-web.

### Fixed
- Guarantee that node vars is a dict (Issue ytti/oxidized-web#365) (@ytti)

## [0.34.2 – 2025-08-01]
This release mainly fixes a bug in input/scp that made ssh raise an error when
closing a closed connection (Issue #3583).

A fix for config vars (Issue #3536) changes the way oxidized stores its
vars internally (symblos => strings). Libraries depending on oxidized internal
structures may have problem with this. oxidized-web was fixed in Release 0.17.1.

### Added
- Absolute time limit for a fetch job (default: 300 seconds) (@robertcheramy)

### Changed
- slackdiff: Attempt to join the channel if Errors::NotInChannel is encountered (@varesa)

### Fixed
- SSH raises error when closing a closed connection. Fixes #3583 (@ytti)
- Config vars will not fall back to less specific. Fixes #3536 (@ytti)
- input/scp: make common errors produce a warning, not a crashfile (@robertcheramy)
- input/scp: implement timeouts. Fixes #3590 (@robertcheramy, @ytti)
- model/mtrlrfs: add missing prompt (@R3thos)
- slackdiff: Respect the HTTP proxy configuration while uploading the file. Fixes #3534 (@varesa)
- logging (syslog): do not write two timestamps (Fixed in semanticlogger) (@robertcheramy)


## [0.34.1 - 2025-07-18]
This release contains small fixes and will include the new version of oxidized-web (0.17.0) in the docker container.

### Changed
- github: run ruby CI against ruby-head (@robertcheramy)

### Fixed
- input/ssh: hide Net::SSH errors and only display fatal logs unless input.debug = true. Fixes: #3574 (@robertcheramy)
- junos: fix unfrozen literal strings (@robertcheramy)
- spec/model: fix unfrozen literal strings and set a default prompt (@robertcheramy)


## [0.34.0 - 2025-07-15]
:warning: This release introduces a [new logging system](docs/Configuration.md#logging),
based on [semantic logger](https://logger.rocketjob.io/). The old configuration
(`log`, `syslog`) is still supported but obsolete and will be removed in a
future release, so be sure to migrate your configuration.

### Added
- add iosxr support to SyslogMonitor (@deesel)
- add junos: support show chassis cluster when SRX series (@shigechika)
- add nxos: support for complete hardware inventory (@garryshtern)
- ssh: support 'newline "string"' cfg block method to allow defining \r\n newline (@ytti)
- model for Netgate TNSR (@Vantomas)
- efos: New model for Brocade Enhanced Fabric OS. Fixes #3477 (@sorano, @cetjcm, @robertcheramy)
- output/file, output/git: clean node configurations which are not listed in the
  source anymore. Fixes: #1805 (@robertcheramy)
- sixwind: New model to support 6WIND Virtual Service Router (@hcaldicott)
- model for saos10 (@penfold1972)

### Changed
- remove uri in commit-archive location for EdgeOS. Fixed #3525 (@systeembeheerder)
- acos: remove free storage amount from show version. Fixes #3492 (@991jo)
- Housekeeping in the code: Maximal line length: 120 char + Rubocop fixes (@robertcheramy)
- spec/model/data uses # instead of : as a separator in the filename, so we can
  git clone under Windows. Fixes: #3481 (@robertcheramy)
- logging: rework of the logging system, using Semantic Logger (@robertcheramy)

### Fixed
- nxos: ignore bootflash size and permission errors (@rouven0)
- githubrepo: explicitly tell when Rugged isn't installed with ssh support (@robertcheramy)
- ironware: mask temperatures with more than two digits (@merelissdgr)
- add content-type header for PUT request in rest client (@deesel)
- docker: do not remove git. Fixes #3482 (@robertcheramy)
- awplus: fix skip password when enable=true (@shigechika)
- aosw: fix secret parsing (@rouven0)
- mlnxos: handle ANSI-ESC codes and pager requests. The prompt has been
  reengineered, open an issue if you experience timeouts. Fixes #3469 (@robertcheramy)
- Update installation instructions on Rocky Linux 9. Fixes #3368 (@robertcheramy)
- awplus: fix enable password when supplied (@sgsimpson)
- Fix CodeQL scanning alerts on regular expressions (Issue #3513) in node.rb (alert 40),
  asa (alerts 5 and 6), sonicos (4, 11), quantaos (9, 10), eltex (7), zynos (18, 19),
  AricentISS (15) and aosw (36)
- fabricos: remove power supply input voltage from `chassisShow` output (@hops)
- netgear: include running-config in config output (@bradleywehmeier)
- tmos: remove deprecated secrets (@rouven0)
- log an error when no suitable input is found for a node. Fixes: #3346 (@robertcheramy)
- firelinuxos: fix timeout on syntax error. Fixes #3393, #3502 (@robertcheramy)


## [0.33.0 - 2025-03-26]
This release changes the way to configure oxidized-web. The old `rest`
configuration is still supported but deprecated. The new configuration works
with oxidized-web 0.16.0 or later.
See [docs/Configuration.md](/docs/Configuration.md#oxidized-web-RESTful-API-and-web-interface).

The docker container includes
[security fixes to ruby-rake](https://ubuntu.com/security/notices/USN-7366-1),
so be sure to update to the latest version.

### Added
- unifiap: new model for Unifi APs, switches, and AirOS APs (@clifcox)
- github: Issue templates for bugs, feature requests and support requests (@robertcheramy)
- model for Ingate Operating System (@thanegill)
- model for Easton Gigabit Network Card (@thanegill)

### Changed
- fortios: support for FortiADC (@electrocret)
- output/git: cache commit log to improve performance of oxidized-web. Fixes #3121 (@robertcheramy)
- input/http: digest auth handles special characters in passwords by itself (no need to url encode them manually) (@einglasvollkakao)
- changed the configuration for oxidized-web from rest: to extensions.oxidized-web (@robertcheramy)
- netgear: add pager-handler workaround, fixes: #2394 and #3341 (@candlerb, @syn-bit)
- Output#version (git/gitcrypt) returns a Time object in its hash for more flexibility in oxidized-web (@robertcheramy)
- ios: hide secret key of aaa radius (@martinberg, @robertcheramy)
- container: update to phusion/baseimage:noble-1.0.1 (@robertcheramy)

### Fixed
- powerconnect: Mask the changing temperature issue for non-stacked switches. Fixes #2088 (@clifcox)
- Fix frozen string literals (@robertcheramy)
- powerconnect: Cleanup login/logout logic. Fixes #3437 (@clifcox)
- aos7: remove extra lines occuring when `show hardware-info` runs slow (@rouven0)
- srosmd: add ignore regex for 64-bit system uptime (@emiliaaah)
- removed some rubocop warnings (@robertcheramy)


## [0.32.2 – 2025-02-27]
This patch release mainly fixes the docker building process, wich resulted in
0.32.1 not beeing built.

### Changed
- docker image: updated github CI to explicitly build tag versions (@robertcheramy)
- docker image: update rake build_container to match the tags of GitHub CI (@robertcheramy)

### Fixed
- powerconnect: restore last line of command output, and remove spurious CR characters. Fixes #2692 (@clifcox)
- powerconnect: Remove undesirable inserted blank lines during pagination. Fixes #3413 (@clifcox)
- docker image: remove ubuntu user introduced in noble. Fixes #3336 (@robertcheramy)
- docker image: correct rights under /home/oxidized. Fixes #3336 (@robertcheramy)
- docker image: revert the use of GEM_HOME. Fixes #3331 (@robertcheramy)
- docker image: improve the documentation. Fixes #3336 (@robertcheramy)
- docker image: remove examples/podman-compose as this is better documented in docs/Docker.md (@robertcheramy)


## [0.32.1 – 2025-02-20]
This patch release fixes a javascript issue in oxidized-web, which is included
in the Docker container of oxidized.

### Fixed
- powerconnect: Hide enable, and line secrets. Further Fixes #1212 (#clifcox)


## [0.32.0 – 2025-02-17]
This release fixes a security issue in oxidized-web, which is included in the
Docker container of oxidized. If you are not using the Docker container but
use oxidized-web, be sure to update your oxidized-web gem to 0.15.0.

### Added
- junos: add unit test (@systeembeheerder)
- apc_aos: support for scp (@robertcheramy)
- config: allow model_map and group_map keys to be regexp. Fixes #3360 (@ytti)
- enterprise_sonic: add new model enterprise_sonic (@ohai89)
- model for Kornfeld Operating System (@yurenkov)

### Changed
- sonicos: accept policy message. Fixes #3339 (@Steve-M-C, @robertcheramy)
- input/ssh: change input.debug to dump all characters and include sent commands. (@robertcheramy)
- cumulus: remove ANSI Escape codes and fix prompt issues. The prompt is more specific now (@alchemyx, @robertcheramy)
- model unit tests: the tests are automated and simpler to use (@ytti, @robertcheramy)
- device2yaml.rb: moved to extra/, commands can be specified from the command line or from a file (no cmdsets provided anymore) (@robertcheramy)
- extra/gitdiff-msteams.sh: honor the 28KB size limit and add an optional link to GitHub (@mopi3456)

### Fixed
- tplink: send 'enable' before the enable password. Fixes #3271 (@robertcheramy)
- asyncos: fix prompt for hostnames containing "-" . Fixes #3327 (@robertcheramy)
- sonicos: fix prompt for hostnames containing "-" . Fixes #3333 (@robertcheramy)
- xos: Hide radius accounting secret
- fsos: Hide AAA and SNMP secrets (@RayaneB35)
- aos7: fix prompt for version 8.8x. Fixes #3351 (@robertcheramy)
- aosw: Hide power measurements (@rouven0)
- arubainstant: show version prepends a space to prompt when a core file is present. Fixes #3398 (@robertcheramy)


## [0.31.0 – 2024-11-29]

### Added
- model for Riverbed Steelhead (@Swaeltjie)
- model for uplink EP4440-DP OLT (@AAm-kun)
- model for Siklu Multihaul TG radios (@bdg-robert)
- model for VMWare NSX DFW (@elmobp)
- model for F5OS (@teunvink)
- cumulus: Add possibility to use NVUE (@lagertonne)
- model for garderos (@robertcheramy)
- unit tests framework for models with ssh input (@robertcheramy)
- os6: Added support to Dell EMC Networking OS6 (@anubisg1)
- model for HPE Aruba Networking Instant Mode (Aruba Instant). Fixes #3057 (@robertcheramy)
- Add JSONFILE source (@sargon)

### Changed
- h3c: change prompt to expect either angle (user-view) or square (system-view) brackets (@nl987)
- xos: Hide radius and user secrets for XOS (@iriseden)
- eos: Hide radius and snmp secrets for Arista EOS (@iriseden)
- fortios: Hide date in acme certifcate comments (@systeembeheerder)
- dlink: added support for 'enable admin' before getting configuration, if enable=true (@as8net)
- dlinknextgen: strip uptime and ntp update time from config
- Updated slackdiff.rb to use slack_ruby_client instead of slack-api (@Punicaa)
- oxidized: options (such as credentials, etc.) now use the same resolution logic as variables and can also be defined per model in a group (@EinGlasVollKakao)
- saos: add inventory and software status collection (@grbeneke)
- container-image: update to phusion/baseimage:noble-1.0.0 and include security upgrades at build time (@robertcheramy)
- container-image: use ubuntu-packages instead of gems in order to reduce container image size (@robertcheramy)
- edgecos.rb: hide temperature and fan speed (@dhooper6430)
- cnos: show information before config, remove secrets only when told to do so (@robje)
- Updated slackdiff.rb to use new files.getUploadURLExternal slack file upload API instead of deprecated files.upload (@varesa)
- Updated source/output files to reference a Source/Output module to avoid namespace duplication (@laf, @robertcheramy)
- ios: Hide WLAN PSK, AP profile dot1x password, AP profile mgmtuser password/secret and radius COA server-key (@devon-mar)
- ios: remove values from custom SNMP OID's, set by an EEM script (@syn-bit)
- Update net-ssh to 7.3 to enable support for aes(128|256)gcm. Fixes #3168 (@jacobw)
- removed time command from uplink EP4440-DP OLT model
- fortios: variable `fullconfig` to get the configuration with default values. Fixes: #3159 (@robertcheramy)
- container-image: install x25519 gem package to support more ssh kex. Fixes #3070 (@benasse)
- lenovonos: Salt administrator-password line when remove_unstable_lines is set to True (@kani999)
- lenovonos: Removes lines that started with Fan because RPM always changes. (@kani999)

### Fixed
- fixed error for ibos when remove_secret is set (@dminuoso)
- fixed prompt for Watchguard FirewareOS not matching the regex when the node is managed and master (@benasse)
- fixed prompt for vyos/vyatta to allow logins with non-priviliged accounts. Fixes #3111 (@h-lopez)
- fixed power consumption included in ArubaOS-CX diffs starting with FL.10.13.xxx. Fixes #3142 (@terratalpi)
- fixed oxidized-web getting "version not found" when fetching a version from git and no group is defined. Fixes #2222 (@robertcheramy)
- fixed telnet to disconnect gracefully even if it throws IOError while disconnect. Fixes #3212 (@ytti)
- docs: run git garbage collection to address performance issues. Fixes #3121 (@robertcheramy)
- saos: fixed handling of 'unsaved configuration' indicator in prompt (@grbeneke)
- rgos: also strip "System uptime" for installed modules (@spike77453)
- fixed digest authentication when using http input (@spike77453)
- fixed aosw prompt; now working with ArubaOS 8 (@mabezi, @robertcheramy)
- routeros: fix system info for CHR. Fixes #3180 (@systeembeheerder)
- removed hardcoded '~/.config/oxidized/config'. Fixes #3229 (@robertcheramy)
- linuxgeneric: updated prompt to support '$' at the end (@robertcheramy)
- hook githubrepo: add a specific warning when rugged not installed with ssh support. Fixes #3211 (@robertcheramy)
- hook githubrepo: works with custom branch names (@robertcheramy)
- ios: removes secrets when config has multiple snmp-server host lines. Fixes #3239 (@robertcheramy)
- ios: fixed device specs on ASR900 Series. Fixes #3297 (@robertcheramy, @roshnaraman)
- netgear: prompt for gs752tpp. Fixes #3287 (@robertcheramy)
- aoscx: fixed regex for 6400 switches to hide temperature and power (@steveneppler)


## [0.30.1 – 2024-04-12]

### Added
- document the release process (@robertcheramy)

### Fixed
- The version string was not set correctly (@robertcheramy)

## [0.30.0 – 2024-04-11]

### Added
- model for D-Link cisco like CLI (@mirackle-spb)
- model for Ruijie Networks RGOS devices (@spike77453)
- Add serial number collection to Opengear (@ermuller)
- added support for AricentISS 2.x firmware (@davromaniak)
- model for Asterfusion Network Operating System (@avl-dev)
- pagination for http source (@davama)
- model for Ericsson Miniling 6600 series (@schouwenburg)
- model for Mimosa B11 (@ritzbhuj)
- added SCP input (@aeiodelic)
- Added `linux/arm64` and `linux/amd64` platforms to Docker build/publish. (@disaac)
- Added verion info for Vyatta (@systeembeheerder)
- model for Fibrestore (fs.com) FSOS (@tcrichton)
- model for IP Infusion OcNOS
- model for Fujitsu 1finity (@jerji)

### Changed
- tp-link: fixed enable mode post login entrance (@mirackle-spb)
- dlink: fixed prompt for other dlink switches, added additional uptime removal expressions (@mirackle-spb)
- Collect VC info for juniper ex3400 (@ermuller)
- adva: fix config content for recovery process, collect config delta instead of current (@MichiMeyer)
- iosxr: include last config changed by in model (@electrocret)
- panos: exclude device dictionary
- Added support for Nokia SAR 7705 HMC in SROS model (@schouwenburg)
- fortios: only perform a "show" instead of a "show full-configuration" when retrieving configs from fortios. fixes timeouts and avoids extraneous defaulted config information. (@jforeman)
- opengear: support newer Opengear CM* and OM* models (@matej_v)
- edgecos: improve system temperature removal (@freddy36)
- zynos: Rewrite the script to properly collect config via ssh/telnet. Backup with FTP is not working atm, feel free to open an issue if needed. (@sharteeya)
- pfsense: exclude autogenerated firewall rule timestamps to reduce change churn from use of stuff like PFBlockerNG #2985 (@anthonysomerset)
- ciscosmb: ignore "Please change the password" hint when doing backup. (@sharteeya)
- c4cmts: uses chassis eeprom data for inventory information instead of environmental status (@nickhilliard)
- dlinknextgen removes user and snmp-server secrets (@tcrichton)
- dnos: hide secrets in "ospf message-digest-key", "authentication-type" and "bsd-username" (@rybnico)
- junos: Replace dynamic value in VMX-BANDWIDTH with count, hide ssh keys

### Fixed
- fixed empty lines for ZyXEL GS1900 switches (@jluebbe)
- fixed prompt for Watchguard FirewareOS not matching the regex when the node is non-master (@netdiver)
- defined 'psych' runtime dependency to resolve 'unsafe_load' error during startup (@MattKobayashi)
- fixed new date/time format with newer RouterOS `# jun/01/2023 12:11:25 by RouterOS 7.9.1` vs `# 2023-06-01 12:16:16 by RouterOS 7.10rc1` (@tim427)
- fixed netscaler backups with hostname set #2828 (@electrocret)
- Do not redirect stderr when fetching opnsense version since default shell (csh) doesn't support it (@spike77453)
- Fix missing configuration for Opengear (@ermuller)
- Fixed fan RPM speeds included in Aruba CX diffs (@danpoltawski)
- Gitcrypt output refinements (@electrocret)
- Remove constantly updating dates from backup of Adtran config (@davesbell)
- fixed prompt for Cumulus to allow usernames with dots and dashes (@ktims)
- fixed source http when source is librenms (@davama)
- Fixed login and su regex unable to match in some comware devices (@sharteeya)
- fixed prompt detection for Netgear M4250-10G2XF-PoE+ and M4300-28G-PoE+ (@rexhaugen)
- fixed devices (pfsense, opnsense, openwrt) not retriving config after refinement change #2771 #2968 (@robertcheramy)
- Fixed login into Fortigate when post-login-baned ist enabled. Fixes #2021 (@chrisr0880, @sahdan, @dangoscomb and @robertcheramy)
- Fixed pre_logout for BDCOM switches
- Fix 'wpa passphrase' hashed secret for SonicOS devices with built-in wireless #3036 (@lazynooblet)
- Oxidized will now exit on SIGTERM and SIGINT; SIGHUP will trigger a node list reload and reopen logs (@gs-kamnas)
- Fix potential busy wait when retries and/or next_adds_job is enabled (@gs-kamnas)
- Reverting PR #2498 as it broke old procurve models (2510G, 2610, 2824). Fixes #2833, #2871 (@robertcheramy)
- Fixed regexp used to remove secrets in nxos model. Fixes #3080 (@desnoe)

## [0.29.1 - 2023-04-24]

### Added

### Changed

- Ensure Docker builds are only pushed to registry on `master` (@aschaber1)

### Fixed

- #2749: fix issues with `cut_both`

## [0.29.0 - 2023-04-13]

- Ensure Docker Builds are tagged with latest and version (using `git describe --tags`) (@aschaber1)
- Upgrade Dockerfile baseimage to Ubuntu 22.04 and Ruby 3.0 (@aschaber1)
- Upgrade Ruby dependency to Ruby 3.0+ (@aschaber1)
- model for PanOS & Panorama via HTTP API (@pv2b, @sts)
- model for MikroTik SwOS devicse (@sm-nessus)
- model for TrueNAS devices (@neilschelly)
- model for Acme Packet devices (@ha36d)
- model for SmartCS devise (@yoshihito-tatano)
- Cumulus: added option to use NCLU as ia collecting method
- Update net-ssh to 7.0.1 (using `append_all_supported_algorithms: true`)
- Allow (config) (vlan-####) confirmation (y/n) and sftp questions in procurve prompt (@sorano)
- Added new model called `srosmd` to backup configuration fron Nokia SR OS devices running in the model-driven CLI mode, which has different syntax to existing `sros` model.
- fix: allow Netgear devices to finish SSH session correctly
- More pager handling for MIS5030Q (@glance-)
- Update logrotate example to allow logrotate service to start before any logs exist
- Mask NX-OS tacacs+ host keys (@0x4c6565)
- airfiber: prompt matching made case-insensitive to support AF5xHD (@noaheroufus)
- Cumulus: add support for dhcp-relay (@ohai89)
- Github Action: Support creating custom version tag in a release
- Add support for no enable password set on ironware
- change pfSense secret scrubbing to keep config as well-formed XML
- Add support for comware HPE Office Connect 1950
- Added model for Hirschmann Hios devices, next to alread present Hirschmann classic (@tijldeneut)
- (StoneOS) Prompt fix for long device names, '^H' handling and removal of ever-changing data (@dMailonG)

### Added

- install rugged with ssh in Dockerfile (@agrevtcev)
- allow to run as non-root user in Docker (@agrevtcev)
- Extend http source configurations to include read_timeout value
- model for bdcom-based fiberstore switches (@candlerb)
- enterasys800 model for enterasys 800-series fe/ge switches (@javichumellamo)
- add ES3526XA-V2 support in EdgeCOS model (@moisseev)
- model for eltex mes-series switches (@glaubway)
- model for zte c300 and c320 olt (@glaubway)
- model for LANCOM (@systeembeheerder)
- model for Aruba CX switches (@jmurphy5)
- model for FortiWLC WLAn Controller (@MrMarioMichel)
- model for NEC IX devices (@mikenowak)
- Added docs for Dell/EMC Networking OS10 devices (@davromaniak)
- model for Zyxel 1308 OLTs (@baldoarturo)
- model for Linksys SRW switches (@glance-)
- Added exec hook variables to retrieve verbose node's failure reason and type
- model for Cambium ePMP radios (@martydingo)
- Added GaiaOS support for virtual systems (@rwxd)
- Added new `group_map` configuration option (@mjbnz)
- Dockerfile rebased to phusion/baseimage-docker focal-1.2.0
- model for Lenovo Network OS (@seros1521)
- new option: use_max_threads
- model for ADVA devices (@stephrdev)
- model for YAMAHA NVR/RTX Series (@bluekirin55)
- model for ZPE Nodegrid OS (@euph333)
- model for H3C switches
- model for Cisco Catalyst Express switches (@unemongod)
- extended mysql source configuration to include tls options (@glaubway)
- updated rugged in gemspec for ruby 3.0 support (@firefishy)
- Added exec hook for MS Teams webhook (@systeembeheerder)

### Changed

- Better manage of the enable mode in edgeswitch.rb (@agabellini)
- Adds paging support to Enterasys B3/C3 (@piterpunk)
- Allows "Username" as username prompt in Brocade ICX-series devices (@piterpunk)
- Add show-sensitive flag on export command on Mikrotik RouterOS when remove_secret is off (@kedare)
- rubocop dependency now ~> 0.81.0, the last one with ruby 2.3 support
- change pfSense secret scrubbing to handle new format in 2.4.5+
- Dockerfile rebased to phusion/baseimage-docker bionic-1.0.0
- scrub PoE related messages from routeros config output (@pioto)
- support for d-link dgs-1100 series switches in dlink model (@glaubway)
- enterasys model now works with both ro and rw access (@sargon)
- restore including last configuration change IOS if the change is done by real user. Resolves #1921 (@raunz)
- Additional scrubbing for SonicOS v7 devices (@gerard780)
- improved Telnet support for enterasys (@jplitza)
- Include "show version" output for enterasys (@jplitza)
- xmppdiff now also shows diffs with only removed or only added lines (@jplitza)
- xmppdiff now persists its connection to the XMPP server and MUC (@jplitza)
- routeros no longer backups infos on available updates (@jplitza)
- avoid /humidity hardware field in tmos (F5) to be reported (@albsga)
- read all configurations in partition folder for tmos (F5) (@dalamanster)
- version information or OPNsense and PFsense models is now included as XML comments (@pv2b)
- netscaler, backup all partitions (@smallsam)
- only runs SSH proxy commands if the ssh_proxy configuration item has been defined (@jameskirsop)
- updated vrp.rb to correctly parse huawei devices
- asa: information about the configuration change time is deleted
- Extended groups configuration to support models vars within a group (@mjbnz)
- Extended `remote_repo` configuration to allow repo specific ssh keys (@mjbnz)
- sonicos: added scrubbing for hashed values (@televat0rs)
- nxos: Additional scrubbing for nxos device passwords (@derekivey)
- nxos: Fix password match to avoid stripping out the user role. (@derekivey)
- OpenBSD: Include bgpd, ospfd and ospf6d files (@woopstar)
- scrub often changing values in junos license output (@matejv)
- comware: support for enable(super) login password added (@delvta)
- use slack-ruby-client instead of slack-api for slackdiff hook (@0xmc)
- ios: Add support for RBAC in IOS model (@jameskirsop)
- hide unsupported-transceiver license key in Arista EOS (@davidc)
- edgecos: add support for FS S3900-48T6S-R (@cgsecurity)
- eltex: added one command for disable pagination on Eltex MES2424 switches (@mirackle-spb)

### Fixed

- fixed an issue for IOSXR devices which can't allocate pty because of problem with forwarding agent.
- fixed an issue with the TrueNAS model where the configuration would come up blank when TrueNAS was also using it. (@neilschelly)
- fixed on issue where Oxidized could not pull config from Opengear devices #1899 (@rikard0)
- fixed an issue where Oxidized could not pull config from XOS-devices operating in stacked mode (@DarkCatapulter)
- fixed an issue where Oxidized could not pull config from XOS-devices that have not saved their configuration (@DarkCatapulter)
- improved scrubbing of show chassis in ironware model (@michaelpsomiadis)
- fixed snmp secret handling in netgear model (@CirnoT)
- generalise fortiOS to support new versions and VM based products e.g. FortiManager, FortiAnalyzer and FortiMail, which requires keyboard-interactive auth method. Includes trial-and-error cmd list to retrieve most infromative config. Fixes #2227. Moved 'system ha status' to 'config global' section to support clusters with virtual domains.
- filter next periodic save schedule time in xos model output (@sargon)
- Fix when auto-saved is configured on xos switches  (@trappiz)
- fixed ArubaOS-CX enviroment/system inconsistent values #2297 (@raunz)
- further improvements to ArubaOS-CX environment values (@olemyhre)
- Update AirFiber prompt regex (@murrant)
- System time and running time are now stripped from tplink model output (@spike77453)
- &lt;?xml... line is no longer improperly stripped from OPNsense and PFsense backups (@pv2b)
- fixed an issue where Oxidized timeouts in Brocade ICX-series devices (@piterpunk)
- fixed an issue where EOS config was truncated. Fixes #2038 (@jake2184 @fhibler)
- fixed missing output from routeros version command (@mjbnz)
- stopped `clear: true` from removing all commands (@mjbnz)
- Updated fastiron enable password prompt regex (@pepperoni-pi)
- fixed an issue where the pfsense model would not report errors in case it was unable to download the configuration e.g. due to insufficient permissions
- added a missing check for whether to send `enable` commands to Adtran devices (@repnop)
- fixed an issue where ADVA devices with a configured prompt != `ADVA-->` couldn't be polled (@momorientes)
- ensure local time and system up time are filtered for ADVA devices (@stephrdev)
- fixed an issue with FortiOS that didn't accurately match `set ca` lines #2567 (@neilschelly)
- removed unwanted current date from slxos model
- fixed secret handling for rip authentication in casa model #2648 (@grahamjohnston)
- stripped IoT-detect version for Fortigate devices
- Fix expect usage in models on telnet. Tested with Netgear GS108T. (@arrjay)
- Fix Sonicwall SonicOS "system-uptime" omission from log (@lazynooblet)
- purityos: at least v6.3.5 needs other terminal settings (@elliot64)
- purityos: remove purealerts and VEEAM snapshots from backed up config (@elliot64)

## [0.28.0 - 2020-05-18]

### Added

- add VMWare NSX Edge 6.4+ support (@elmobp)
- add Dell EMC Networking OS10 support (@mmisslin)
- add Centec Networks CNOS (Fiberstore S5800/S5850) support via cnos model (@freddy36)
- include transceiver information in EdgeCOS model (@freddy36)
- add Telco Systems T-Marc 3306 support via telco model (@SkylerBlumer)
- add enable support to ciscosmb (@deesel)
- add Waystream iBOS model
- add QTECH model (@moisseev)

### Changed

- more secret scrubbing in sonicos (@s-fu)
- openssh key scrubbing as secret in fortios (@agabellini)
- scrubs macsec key from Arista EOS (@krisamundson)
- rubocop dependency now ~> 0.80.0
- rugged dependency now ~> 0.28.0
- cumulus model no longer records transient data (@plett)

### Fixed

- use without-paging variant of print statement in routeros (@vkushnir)
- include the commands in the output in EdgeCOS model (@freddy36)
- update patterns for minor software version dependent differences in EdgeCOS model @freddy36)
- better login modalities for telnet in aos7 (@optimuscream)
- better virtual domain detection in fortios (@agabellini)
- allow any max length for username/password in GcomBNPS (@freddy36)
- relax prompt requirements in ciscosmb (@Atroskelis)
- fortios model strips uptime even without remove_secrets (@jplitza)
- HP ProCurve now accepts ">" as apart of the prompt (@magnuslarsen)
- fix IOS SNMP notification community hiding for informs and v3 (@moisseev)
- fixed issue where the regex-pattern for XOS-prompts used invalid syntax (@DarkCatapulter)
- set terminal width in EdgeCOS model (@moisseev)
- suppress errors for commands that are not supported on some devices in EdgeCOS model (@moisseev)
- revert including command names in the output of the EdgeCOS model (@moisseev)

## [0.27.0] - 2019-10-27

### Added

- add automatic restart on failure for systemd (@deajan)
- add ZynOS GS1900 specific model support (@deajan)
- add PurityOS model support (@elliot64)
- add Ubiquiti Airfiber model support (@cchance27)
- add Icotera support (@funzoneq)
- include licensing information in aos model (@pozar)
- include chassis information in sros model (@raunz)
- add firelinuxos (FirePOWER) model (@rgnv)
- add sonicos model (@rgnv)
- add hpmsm model (@timwsuqld)
- include hardware and product information in oneos model (@raunz)
- add FastIron model (@ZacharyPuls)
- add Linuxgeneric model (@davama)
- include HA status info in fortios model (@raunz)
- add SpeedTouch model (@raunz)
- comware added device manuinfo to include serial number (@raunz)

### Changed

- add pgsql support, mechanized and net-tftp to Dockerfile
- upgrade slop, net-telnet and rugged
- extra secret scrubbing in comware model (@bengels00)
- removed snmpd lines from linuxgeneric model
- moved show configuration command to the end in junos model (@raunz)
- filter pap and chap passwords in ios model (@matejv)

### Fixed

- prevent versionning on procurve switches by removing power usage output (@deajan)
- improve procurve telnet support for older switches (@deajan)
- voss model
- cambium model should not consider timestamp for backup as unneeded, and causes diffs -@cchance27)
- remove 'sh system' from ciscosmb model (@Exordian)
- dlink model didn't support prompts with spaces in the model type (Extreme EAS -00-24p) (@cchance27)
- routeros model does not collect configuration via telnet input (@hexdump0x0200)
- add dependencies for net-ssh
- don't log power module info on procurve model anymore
- crash on some recent Ruby versions in the nagios check (@Kegeruneku)
- remove stray whitespace in adtran model (@nickhilliard)
- if input model returns subclassed string we may overwrite the string with an empty -tring
- updated aosw.rb prompt. addresses issue #1254
- update comware model to fix telnet login/password for HPE MSR954 and HPE5130. Issue -1886
- filter out IOS configuration/NVRAM modified/changed timestamps to keep output -ersistent
- update screenos model to reduce the amount of lines being stripped from beginning of -fg output
- include colon in aosw prompt regexp in case it is a mac address (@raunz)
- comware improvement for requesting HP 19x0 switches hidden CLI. Issues #1754 and -1447
- fix variable inheritance when subclassing a model

## [0.26.3] - 2019-03-06

### Fixed

- regression in git.rb version method where we check if Rugged::Diff has any deltas/patches

## [0.26.2] - 2019-03-05

### Fixed

- suppress net-ssh 5 deprecation warnings by moving from :paranoid to :verify_host_key

## [0.26.1] - 2019-03-04

### Fixed

- force file permissions in rubygems

## [0.26.0] - 2019-03-04

### Added

- add Cisco VPN3000 model (@baznikin)
- add NetGear PROSafe Smart switches model (@baznikin)
- Added possibility to pass root logs directory as environment variable (@Glorf)
- add OneAccess TDRE (1645) model (@starrsl)
- add Audiocodes MediaPack MP-1xx and Mediant 1000 model (@pedjaj)
- add raisecom RAX model (@vitalisator)
- add huawei smartax model (@nyash)
- add grandstream model

### Changed

- prompt updates in siklu, netonix, netscaler models
- minimal supported ruby is now 2.3, net-ssh dependency ~> 5, rubocop ~> 0.65.0

### Fixed

- in git comparison we might mistakenly always detect change due to !utf8 vs. utf8 encoding of a char

## [0.25.1] - 2018-12-18

### Fixed

- update changelog which was forgotten during release

## [0.25.0] - 2018-12-16

### Added

- add viptela model (@bobthebutcher)
- add ECI Telecom Appolo platform bij arien.vijn@linklight.nl
- ssh keepalive now configurable per node with ssh_no_keepalive boolean
- add Comtrol model (@RobbFromIT)
- add Dell X-series model (@RobbFromIT)
- add privilege escalation to the cumulus model (@user4574)
- add adtran model (@CFUJoshWeepie)
- add firebrick model (@lewisvive)

### Changed

- bump Dockerfile phusion/baseimage:0.10.0 -> 0.11, revert to one-stage build
- add sqlite3 and mysql2 drivers for sequel to Dockerfile
- Added verbiage to set OXIDIZED_HOME correctly under Debian 8.8 w/systemd
- add gpgme and sequel gems to Dockerfile for sources
- eos model removes user secrets and BGP secrets (@yzguy)
- add secret filtering to netscaler (@shepherdjay)
- capture ZebOS configuration for TMOS model (@yzguy)
- additional secret filters in ios, asa, procurve, ciscosmb models (@hexdump0x0200)
- remove volatile uptime data in nos model (@f0rkz)

### Fixed

- netgear telnet password prompt not detected
- xos model should not modify config on legacy Extreme Networks devices (@sq9mev)
- model dlink, edgecos, ciscosmb, openbsd
- hide 'lighttpd_ls_password' as potential secret in pfsense model (@dra)
- ciscospark hook error when diff is set to false

## [0.24.0] - 2018-06-14

### Added

- add frr support to cumulus model (@User4574 / @bobthebutcher)
- honour MAX_STAT in mtime, to store last N mtime
- configurable stats history size
- model callback enhancements for customizing existing models (@ytti)

### Fixed

- models ciscosmb, dlink

## [0.23.0] - 2018-06-11

### Added

- support arbitrary user/password/prompt detection in telnet, same behaviour as ssh
- manager refactor, support local loading of input, output, source, not just model and hook
- store modification time in node stats

### Fixed

- model edgecos does not trigger false positives due to uptime and memory utilization (@sq9mev)
- Use SECRET-DATA hints for hiding secrets in JunOS (@Zmegolaz)
- comware (@adamboutcher)

## [0.22.0] - 2018-06-03

### Added

- openbsd model (@amarti2038)
- comnet model (@jaylik)
- stoneos model (@macaty)
- openwrt model (@z00nx)
- arbos model (@jsynack)
- ndms model (@yuri-zubov)
- openwert model (@z00nx)
- stoneos model (@macaty)
- comnetms model (@jaylik)
- openbsd model (@amarti2038)
- cambium model
- ssh key passphrase (@wk)
- cisco spark hook (@rgnv)
- added support for setting ssh auth methods (@laf)

### Fixed

- models procurve, br6910, vyos, fortios, edgeos, vyatta, junos, powerconnect, supermicro, fortios, firewareos, aricentiss, dnos, nxos, hpbladesystem, netgear, xos, boss, opengear, pfsense, asyncos

## [0.21.0] - 2017-11-01

### Added

- routeros include system history (@InsaneSplash)
- vrp added support for removing secrets (@bheum)
- hirschmann model (@OCangrand)
- asa added multiple context support (@marnovdm)
- procurve added additional output (@davama)
- Updated git commits to bare repo + drop need for temp dir during clone (@asenci)
- asyncos model (@cd67-usrt)
- ciscosma model (@cd67-usrt)
- procurve added transceiver info (@davama)
- routeros added remove_secret option (@spinza)
- Updated net-ssh version (@Fauli83)
- audiocodes model (@Fauli83)
- Added docs for Huawei VRP devices (@tuxis-ie)
- ciscosmb added radius key detection (@davama)
- radware model (@sfini)
- enterasys model (@koenvdheuvel)
- weos model (@ignaqui)
- hpemsa model (@aschaber1)
- Added nodes_done hook (@danilopopeye)
- ucs model (@WiXZlo)
- acsw model (@sfini)
- aen model (@ZacharyPuls)
- coriantgroove model (@nickhilliard)
- sgos model (@seekerOK)
- powerconnect support password removal (@tobbez)
- Added haproxy example for Ubuntu (@denvera)

### Fixed

- fiberdriver remove configuration generated on from diff (@emjemj)
- Fix email pass through (@ZacharyPuls)
- iosxr suppress timestamp (@ja-frog)
- ios allow lowercase user/pass prompt (@deepseth)
- Use git show instead of git diff (@asenci)
- netgear fixed sending enable password and exit/quit (@candlerb)
- ironware removed space requirement from password prompt (@crami)
- dlink removed uptime from diff (@rfdrake)
- planet removed temp from diff (@flokli)
- ironware removed fan, temp and flash from diff (@Punicaa)
- panos changed exit to quit (@goebelmeier)
- fortios remove FDS address from diffs (@bheum)
- fortios remove additional secrets from diffs (@brunobritocarvalho)
- fortios remove IPS URL DB (@brunobritocarvalho)
- voss remove temperature, power and uptime from diff (@ospfbgp)

## [0.20.0] - 2017-05-14

### Added

- gpg support for CSV source (@elmobp)
- slackdiff (@natm)
- gitcrypt output model (@clement-parisot)
- model specific credentials (@davromaniak)
- hierarchical json in http source model
- next-adds-job config toggle (to add new job when ever /next is called)
- netgear model (@aschaber1)
- zhone model (@rfdrake)
- tplink model (@mediumo)
- oneos model (@crami)
- cisco NGA model (@udhos)
- voltaire model (@clement-parisot)
- siklu model (@bdg-robert)
- voss model (@ospfbgp)

### Fixed

- ios, cumulus, ironware, nxos, fiberdiver, aosw, fortios, comware, procurve, opengear, timos, routeros, junos, asa, aireos, mlnxos, pfsense, saos, powerconnect, firewareos, quantaos

## [0.19.0] - 2016-12-12

### Added

- allow setting ssh_keys (not relying on openssh config) (@denvera)
- fujitsupy model (@stokbaek)
- fiberdriver model (@emjemj)
- hpbladesystems model (@flokli)
- planetsgs model (@flokli)
- trango model (@rfdrake)
- casa model (@rfdrake)
- dlink model (@rfdrake)
- hatteras model (@rfdrake)
- ability to ignore SSL certs in http (@laf)
- awsns hooks, publish messages to AWS SNS topics (@natm)

### Fixed

- pfsense, dnos, powerconnect, ciscosmb, eos, aosw

## [0.18.0] - 2016-10-14

### Added

- APC model (by @davromaniak)

### Fixed

- ironware, aosw
- interpolate nil, false, true for node vars too

## [0.17.0] - 2016-09-28

### Added

- "nil", "false" and "true" in source (e.g. router.db) are interpeted as nil, false, true. Empty is now always considered empty string, instead of in some cases nil and some cases empty string.
- support tftp as input model (@MajesticFalcon)
- add alvarion model (@MajesticFalcon)
- detect if ssh wants password terminal/CLI prompt or not
- node (group, model, username, password) resolution refactoring, supports wider range of use-cases

### Fixed

- fetch for file output (@danilopopeye)
- net-ssh version specification
- routeros, catos, pfsense

## [0.16.3] - 2016-08-25

### Added

- pfsense support (by @stokbaek)

### Fixed

- cumulus prompt not working with default switch configs (by @nertwork)
- disconnect ssh when prompt wasn't found (by @andir)
- saos, asa, acos, timos updates, cumulus

## [0.16.2] - 2016-07-28

### Fixed

- when not using git (by @danilopopeye)
- screenos update

## [0.16.1] - 2016-07-22

### Fixed

- unnecessary puts statement removed from git.rb

## [0.16.0] - 2016-07-22

### Added

- support Gaia OS devices (by @totosh)

### Fixed

- #fetch, #version fixes in nodes.rb (by @danilopopeye)
- procurve

## [0.15.0] - 2016-07-11

### Added

- disable periodic collection, only on demand (by Adam Winberg)
- allow disabling ssh exec mode always (mainly for oxidized-script) (by @nickhilliard)
- support mellanox devices (by @ham5ter)
- support firewireos devices (by @alexandre-io)
- support quanta devices (by @f0o)
- support tellabs coriant8800, coriant8600 (by @udhos)
- support brocade6910 (by @cardboardpig)

### Fixed

- debugging, tests (by @ElvinEfendi)
- nos, panos, acos, procurve, eos, edgeswitch, aosw, fortios updates

## [0.14.3] - 2016-05-25

### Fixed

- fix git when using multiple groups without single_repo

## [0.14.2] - 2016-05-19

### Fixed

- git expand path for all groups
- git get_version, teletubbies do it again
- comware, acos, procurve models

## [0.14.1] - 2016-05-06

### Fixed

- git get_version when groups and single_repo are used

## [0.14.0] - 2016-05-05

### Added

- support supermicro swithes (by @funzoneq)
- support catos switches

### Fixed

- git+groups+singlerepo (by @PANZERBARON)
- asa, tmos, ironware, ios-xr
- mandate net-ssh 3.0.x, don't accept 3.1 (numerous issues)

## [0.13.1] - 2016-03-30

### Fixed

- file permissions (Sigh...)

## [0.13.0] - 2016-03-30

### Added

- http post for configs (by @jgroom33)
- support ericsson redbacks (by @roedie)
- support motorola wireless controllers (by @roadie)
- support citrix netscaler (by @roadie)
- support datacom devices (by @danilopopeye)
- support netonix devices
- support specifying ssh cipher and kex (by @roadie)
- rename proxy to ssh_proxy (by @roadie)
- support ssh keys on ssh_proxy (by @awix)

### Fixed

- various (by @danilopopeye)
- Node#repo with groups (by @danilopopeye)
- githubrepohoook (by @danilopopeye)
- fortios, airos, junos, xos, edgeswitch, nos, tmos, procurve, ipos models

## [0.12.2] - 2016-02-06

### Fixed

- more MRV model fixes (by @natm)

## [0.12.1] - 2016-02-06

### Fixed

- set term to vty100
- MRV model fixes (by @natm)

## [0.12.0] - 2016-02-05

### Added

- enhance AOSW (by @mikebryant)
- F5 TMOS support (by @mikebryant)
- Opengear support (by @mikebryant)
- EdgeSwitch support (by @doogieconsulting)

### Fixed

- rename input debug log files
- powerconnect model fixes (by @Madpilot0)
- fortigate model fixes (by @ElvinEfendi)
- various (by @mikebryant)
- write SSH debug to file without buffering
- fix IOS XR prompt handling

## [0.11.0] - 2016-01-27

### Added

- ssh proxycommand (by @ElvinEfendi)
- basic auth in HTTP source (by @laf)

### Fixed

- do not inject string to output before model gets it
- store pidfile in oxidized root

## [0.10.0] - 2016-01-06

### Added

- Various refactoring (by @ElvinEfendi)
- Ciena SOAS support (by @jgroom33)
- support group variables (by @supertylerc)

### Fixed

- various ((orly))  (by @marnovdm, @danbaugher, @MrRJ45, @asynet, @nickhilliard)

## [0.9.0] - 2015-11-06

### Added

- input log now uses devices name as file, instead of string from config (by @skoef)
- Dell Networkign OS (dnos) support (by @erefre)

### Fixed

- CiscoSMB, powerconnect, comware, xos, ironware, nos fixes

## [0.8.1] - 2015-09-17

### Fixed

- restore ruby 1.9.3 compatibility

## [0.8.0] - 2015-09-14

### Added

- hooks (by @aakso)
- MRV MasterOS support (by @kwibbly)
- EdgeOS support (by @laf)
- FTP input and Zyxel ZynOS support (by @ytti)
- version and diffs API For oxidized-web (by @FlorianDoublet)

### Fixed

- aosw, ironware, routeros, xos models
- crash with 0 nodes
- ssh auth fail without keyboard-interactive

## [0.7.1] - 2015-05-26

### Fixed

- rugged is again in gemspec (mandatory) (@ytti)

## [0.7.0] - 2015-05-21

### Added

- support http source (by @laf)
- support Palo Alto PANOS (by @rixxxx)

### Fixed

- screenos fixes (by @rixxxx)
- allow 'none' auth in ssh (spotted by @SaldoorMike, needed by ciscosmb+aireos)

## [0.6.0] - 2015-04-22

### Added

- support cumulus linux (by @FlorianDoublet)
- support HP Comware SMB siwtches (by @sid3windr)
- remove secret additions (by @rodecker)
- option to put all groups in single repo (by @ytti)
- expand path in source: csv: (so that ~/foo/bar works) (by @ytti)

### Fixed

- screenos fixes (by @rixxxx)
- ironware fixes (by @FlorianDoublet)
- powerconnect fixes (by @sid3windr)
- don't ask interactive password in new net/ssh (by @ytti)

## [0.5.0] - 2015-04-03

### Added

- Mikrotik RouterOS model (by @emjemj)
- add support for Cisco VSS (by @MrRJ45)

### Fixed

- general fixes to powerconnect model (by @MrRJ45)
- fix initial commit issues with rugged (by @MrRJ45)
- pager error for old dell powerconnect switches (by @emjemj)
- logout error for old dell powerconnect switches (by @emjemj)

## [0.4.1] - 2015-03-10

### Fixed

- handle missing output file (by @brandt)
- fix passwordless enable on Arista EOS model (by @brandt)

## [0.4.0] - 2015-03-06

### Added

- allow setting IP address in addition to name in source (SQL/CSV)
- approximate how long it takes to get node from larger view than 1
- unconditionally start new job if too long has passed since previous start
- add enable to Arista EOS model
- add rugged dependency in gemspec
- log prompt detection failures

### Fixed

- xos while using telnet (by @fhibler)
- ironware logout on some models (by @fhibler)
- allow node to be removed while it is being collected
- if model returns non string value, return empty string
- better prompt for Arista EOS model (by @rodecker)
- improved configuration handling for Arista EOS model (by @rodecker)

## [0.3.0] - 2015-02-13

### Added

- *FIXME* bunch of stuff I did for richih, docs needed
- ComWare model (by erJasp)
- Add comment support for router.db file
- Add input debugging and related configuration options

### Fixed

- Fix ASA model prompt
- Fix Aruba model display
- Fix changing output in PowerConnect model

## [0.2.4] - 2015-02-02

### Added

- Cisco SMB (Nikola series VxWorks) model by @thetamind
- Extreme Networks XOS model (access by sjm)
- Brocade NOS (Network Operating System) (access by sjm)

### Fixed

- Match exactly to node[:name] if node[name] is an ip address.

## [0.2.3] - 2014-08-16

### Added

- Alcatel-Lucent ISAM 7302/7330 model added by @jalmargyyk
- Huawei VRP model added by @jalmargyyk
- Ubiquiti AirOS added by @willglyn
- Support 'input' debug in config, ssh/telnet use it to write session log

### Fixed

- rescue @ssh.close when far end closes disgracefully (ALU ISAM)
- bugfixes to models

## [0.2.2] - 2014-07-24

### Fixed

- mark node as failure if unknown error is raised

## [0.2.1] - 2014-07-24

### Fixed

- vars variable resolving for main level vars

## [0.2.0] - 2014-07-24

### Added

- Force10 model added by @lysiszegerman
- ScreenOS model added by @lysiszegerman
- FabricOS model added by @thakala
- ASA model added by @thakala
- Vyattamodel added by @thakala

### Fixed

- Oxidized::String convenience methods for models fixed

## [0.1.1] - 2014-07-21

### Fixed

- vars needs to return value of r, not value of evaluation
