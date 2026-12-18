# Configuration

## Modules
The configuration of each module is described in its respective sub-configuration file:
* [Inputs.md](Inputs.md)
* [Outputs.md](Outputs.md)
* [Sources.md](Sources.md)
* [Hooks.md](Hooks.md)

## Privileged mode

To start privileged mode before pulling the configuration, Oxidized needs to
send the enable command. You can globally enable this, by adding the following
snippet to the global section of the configuration file.

```yaml
vars:
   enable: S3cre7
```

## Removing secrets

To strip out secrets from configurations before storing them, Oxidized needs the
`remove_secret` flag. You can globally enable this by adding the following
snippet to the global section of the configuration file.

```yaml
vars:
  remove_secret: true
```

Device models that contain substitution filters to remove sensitive data will
now be run on any fetched configuration.

As a partial example from ios.rb:

```ruby
  cmd :secret do |cfg|
    cfg.gsub! /^(snmp-server community).*/, '\\1 <configuration removed>'
    # ...
    cfg
  end
```

The above strips out snmp community strings from your saved configs.

**NOTE:** Removing secrets reduces the usefulness as a full configuration backup, but it may make sharing configs easier.

## Timeout and Time limit
You can configure when oxidized will `timeout` while fetching a configuration
(default: 20 seconds), and how much absolute time (`timelimit`) the fetching
is allowed to last (default: 300 seconds, or 5 minutes):

* `timeout`: Maximum time to wait for a single operation during config fetching.
  Not every input module has an implemented timeout.
* `timelimit`: Maximum total time allowed for the entire fetch job. It is
  independent of input modules and will always be enforced.

If `timelimit`is reached, the fetch job will be killed and will produce a
warning. The job status will be set to `timelimit`.

```yaml
timeout: 20
timelimit: 300
```

## Advanced Configuration

Below is an advanced example configuration.

You will be able to (optionally) override options per device.
The router.db format used is `hostname:model:username:password:enable_password`.
Hostname and model will be the only required options, all others override the
global configuration sections.

Custom model names can be mapped to an oxidized model name with a string or
a regular expression.


```yaml
---
username: oxidized
password: S3cr3tx
model: junos
interval: 3600 #interval in seconds, when 0 is configured no fetch config is done at initial start and after
debug: false
threads: 30 # maximum number of threads
# use_max_threads:
# false - the number of threads is selected automatically based on the interval option, but not more than the maximum
# true - always use the maximum number of threads
use_max_threads: false
timeout: 20
timelimit: 300
retries: 3
prompt: !ruby/regexp /^([\w.@-]+[#>]\s?)$/
crash:
  directory: ~/.config/oxidized/crashes
  hostnames: false
vars:
  enable: S3cr3tx
groups: {}
extensions:
  oxidized-web:
    load: true
    # Bind to any IPv4 interface
    listen: 0.0.0.0
    # Bind to port 8888 (default)
    port: 8888
    # Prefix prod to the URL, so http://oxidized.full.domain/prod/
    url_prefix: prod
    # virtual hosts to listen to (others will be denied)
    vhosts:
      - localhost
      - 127.0.0.1
      - oxidized
      - oxidized.full.domain
pid: ~/.config/oxidized/oxidized.pid
input:
  default: ssh, telnet
  debug: false
  ssh:
    secure: false
output:
  default: git
  git:
      user: Oxidized
      email: oxidized@example.com
      repo: "~/.config/oxidized/oxidized.git"
source:
  default: csv
  csv:
    file: ~/.config/oxidized/router.db
    delimiter: !ruby/regexp /:/
    map:
      name: 0
      model: 1
      username: 2
      password: 3
    vars_map:
      enable: 4
model_map:
  cisco: ios
  juniper: junos
  yunshan: vrp
  !ruby/regexp /procurve/: procurve
logger:
  # The default level is :info
  # level: :info
  appenders:
    - type: syslog
      level: :error
    - type: stdout
      level: :warn
    - type: file
      file: ~/.config/oxidized/info.log
```

## Advanced Group Configuration

For group specific credentials

```yaml
groups:
  mikrotik:
    username: admin
    password: blank
  ubiquiti:
    username: ubnt
    password: ubnt
```

Model specific variables/credentials within groups

```yaml
groups:
  foo:
    models:
      arista:
        username: admin
        password: password
        vars:
          ssh_keys: "~/.ssh/id_rsa_foo_arista"
      vyatta:
        vars:
          ssh_keys: "~/.ssh/id_rsa_foo_vyatta"
  bar:
    models:
      routeros:
        vars:
          ssh_keys: "~/.ssh/id_rsa_bar_routeros"
      vyatta:
        username: admin
        password: pass
        vars:
          ssh_keys: "~/.ssh/id_rsa_bar_vyatta"
```

For mapping multiple group values to a common name, you can use strings and
regular expressions:

```yaml
group_map:
  alias1: groupA
  alias2: groupA
  alias3: groupB
  alias4: groupB
  !ruby/regexp /specialgroup/: groupS
  aliasN: groupZ
  # ...
```

add group mapping to a source

```yaml
source:
  # ...
  <source>:
    # ...
    map:
      model: 0
      name: 1
      group: 2
```

For model specific credentials

You can add 'username: nil' if the device only expects a Password at prompt.

```yaml
models:
  junos:
    username: admin
    password: password
  ironware:
    username: admin
    password: password
    vars:
      enable: enablepassword
  apc_aos:
    username: apc
    password: password
  cisco:
    username: nil
    password: pass
```

## Multiple credentials

The `ssh` and `scp` inputs can try several credentials in order. `username` and
`password` accept a list as well as a string, wherever they can be set
(globally, per model, per group or per node, with the same
[precedence](#options-credentials-vars-etc-precedence)), for example while part
of the devices still uses an older account:

```yaml
username: [oxidized, oxidized]
password: [S3cr3tx, L3gacy]
groups:
  branches:
    username: [oxidized, legacy]
    password: [S3cr3tx, L3gacy]
```

Lists are paired by position: `username: [a, b]` with `password: [p1, p2]`
tries `a`/`p1`, then `b`/`p2`. To try several passwords for the same user,
repeat the user. A string is a list of one.

The pairing is strict: after the precedence is applied, `username` and
`password` must be lists of the same length, and not empty. Otherwise the node
is not loaded and an error is logged. This applies when the keys are set at
different levels too: a username per node (e.g. from the CSV source) with a
global `password: [p1, p2]`, or a group that only sets `password: [p1, p2]`,
gives one username for two passwords. Set both keys as lists at the same level.
With key-only authentication, set the password list to `~` (null) values:

```yaml
username: [oxidized, legacy]
password: [~, ~]
```

The next pair is only tried after an authentication failure
(`Net::SSH::AuthenticationFailed`). Other errors, such as a timeout, are raised
immediately. Some devices close the connection after a rejected login instead of
answering with an authentication failure: Net::SSH then raises
`Net::SSH::Disconnect` and the next pair is not tried. Oxidized logs a warning
for each extra attempt, so that you can find the devices whose first credentials
should be fixed. The position (starting at 0) of the pair used by the last
successful login is `Node#auth_index`, `auth_index` in the node hashes of
`Extensions::API` and `OX_AUTH_INDEX` in the exec hook.

Each rejected attempt counts as a failed login on the device (and on its
TACACS+/RADIUS server), which may lock the account. With `retries`, every retry
goes through the list again.

Within a run, a later SSH or SCP login, e.g. for models that fetch a file with
SCP after the SSH session, starts with the pair that already logged in, so the
rejected pairs are not tried again.

Models get the credentials with `@node.username` and `@node.password`: the pair
of the last successful SSH or SCP login of the run, otherwise the first pair.
Models that send the password themselves (for example to `sudo`) use it. The
other inputs (`telnet`, `ftp`, `http`, ...) do not try the list: they use this
pair too, so an input that follows an SSH or SCP login in the same run (e.g. FTP
after SSH, or telnet when SSH fails after the login) uses the pair that logged
in, otherwise the first pair. `@node.auth[:username]` and
`@node.auth[:password]` are deprecated, see [Deprecated](Deprecated.md#nodeauthusername-and-nodeauthpassword).

## Options (credentials, vars, etc.) precedence:
From least to most important:
- global options
- model specific options
- group specific options
- model specific options in groups
- options defined on single nodes

More important options overwrite less important ones if they are set.

## oxidized-web: RESTful API and web interface

The RESTful API and web interface are enabled by installing the `oxidized-web`
gem and configuring the `extensions.oxidized-web:` section in the configuration
file. You can set the following parameter:
- `load`: `true`/`false`: Enables or disables the `oxidized-web` extension
  (default: `false`)
- `listen`: Specifies the interface to bind to (default: `127.0.0.1`). Valid
  options:
  - `127.0.0.1`: Allows IPv4 connections from localhost only
  - `'[::1]'`: Allows IPv6 connections from localhost only
  - `<IPv4-Address>` or `'[<IPv6-Address>]'`: Binds to a specific interface
  - `0.0.0.0`: Binds to any IPv4 interface
  - `'[::]'`:  Binds to any IPv4 and IPv6 interface
- `port`: Specifies the TCP port to listen to (default: `8888`)
- `url_prefix`: Defines a URL prefix (default: no prefix)
- `vhosts`: A list of virtual hosts to listen to. If not specified, it will
  respond to any virtual host.

> [!NOTE]
> The old syntax `rest: 127.0.0.1:8888/prefix` is still supported but
> deprecated. It produces a warning and won't be suported in future releases.
>
> If `extensions.oxidized-web` is loaded (`load: true`), the `rest`
> configuration is ignored.

> [!NOTE]
> You need oxidized-web version 0.16.0 or later to use the
> extentions.oxidized-web configuration


```yaml
# Listen on http://[::1]:8888/
extensions:
  oxidized-web:
    load: true
    listen: '[::1]'
    port: 8888
```

```yaml
# Listen on http://127.0.0.1:8888/
extensions:
  oxidized-web:
    load: true
    listen: 127.0.0.1
    port: 8888
```

```yaml
# Listen on http://[2001:db8:0:face:b001:0:dead:beaf]:8888/oxidized/
extensions:
  oxidized-web:
    load: true
    listen: '[2001:db8:0:face:b001:0:dead:beaf]'
    port: 8888
    url_prefix: oxidized
```

```yaml
# Listen on http://10.0.0.1:8000/oxidized/
extensions:
  oxidized-web:
    load: true
    listen: 10.0.0.1
    port: 8000
    url_prefix: oxidized
```

```yaml
# Listen on any interface to http://oxidized.rocks:8888 and
# http://oxidized:8888
extensions:
  oxidized-web:
    load: true
    listen: '[::]'
    url_prefix: oxidized
    vhosts:
     - oxidized.rocks
     - oxidized
```

## Triggered backups

A node can be moved to head-of-queue via the REST API `GET/PUT
/node/next/[NODE]`. This can be useful to immediately schedule a fetch of the
configuration after some other event such as a syslog message indicating a
configuration update on the device.

In the default configuration this node will be processed when the next job
worker becomes available, it could take some time if existing backups are in
progress. To execute moved jobs immediately a new job can be added
automatically:

```yaml
next_adds_job: true
```

This will allow for a more timely fetch of the device configuration.

## Disabling DNS resolution

In some instances it might not be desirable to attempt to resolve names of
nodes. One such use case is when nodes are accessed through an SSH proxy, where
the remote end resolves the names differently than the host on which Oxidized
runs would.

Names can instead be passed verbatim to the input:

```yaml
resolve_dns: false
```

## Environment variables

You can use some environment variables to change default root directories values.

* `OXIDIZED_HOME` may be used to set oxidized configuration directory, which defaults to `~/.config/oxidized`
* `OXIDIZED_LOGS` may be used to set oxidzied logs and crash directories root, which default to `~/.config/oxidized`

## Logging
Oxidized supports parallel logging to different systems (appenders). The
following appenders are currently supported:
- `stderr`: log to standard error (this is the default)
- `stdout`: log to standard output
- `file`: log to a file
- `syslog`: log to syslog

> `stderr` and `stdout` are mutually exclusive and will produce a warning if used
> simultaneously.

> You can configure as many file appenders as you wish.

You can set a log level globally and/or for each appender.
- The global log level will limit which log messages are accepted, depending
  on their level.
  - The default global log level is `:info`.
  - If you set `debug: true` in the configuration, the global log level will be
    forced to `:debug`.
- The appender log level limits which log messages are displayed by the
  appender, depending on their level.
  - The default is `:trace`.


> Available log levels: `:trace`, `:debug`, `:info`, `:warn`,
> `:error` and `:fatal`

Here is a configuration example logging `:error` to syslog, `:warn` to stdout
and `:info` to `~/.config/oxidized/info.log`:

```yaml
logger:
  # Default level
  # level: :info
  appenders:
    - type: syslog
      level: :error
    - type: stdout
      level: :warn
    - type: file
      # Default level is :trace, so we get the logs in the default level (:info)
      file: ~/.config/oxidized/info.log
```

If you want to log :trace to a file and `:info` to stdout, you must set the
global log level to `:trace`, and limit the stdout appender to `:info`:

```yaml
logger:
  level: :trace
  appenders:
    - type: stdout
      level: :info
    - type: file
      file: ~/.config/oxidized/trace.log
```

### Change log level
You can change the global log level of oxidized by sending a SIGUSR2 to
the process:
```
kill -SIGUSR2 424242
```
It will rotate between the log levels and log a warning with the new level
(you won't see the warning when the log level is `:fatal` or `:error`):
```
2025-06-30 15:25:27.972881 W [109750:2640] SemanticLogger -- Changed global default log level to :warn
```

If you specified a log level for an appender, this log level won't be
changed.

> :warning: **Warning** You need oxidized-web 0.17.0 and above for this or
> it will kill the whole oxidized application.

### Dump running threads
With the SIGTTIN signal, oxidized will log a backtrace for each of its threads.
```
kill -SIGTTIN 424242
```

The threads used to fetch the configs are named `Oxidized::Job 'hostname'`:

```
2025-06-30 15:32:22.293047 W [110549:2640 core.rb:76] Thread Dump -- Backtrace:
/home/xxx/oxidized/lib/oxidized/core.rb:76:in `sleep'
/home/xxx/oxidized/lib/oxidized/core.rb:76:in `block in run'
(...)
2025-06-30 15:32:22.293409 W [110549:Oxidized::Job 'host2' ssh.rb:127] Thread Dump -- Backtrace:
/home/xxx/oxidized/lib/oxidized/input/ssh.rb:127:in `sleep'
/home/xxx/oxidized/lib/oxidized/input/ssh.rb:127:in `block (2 levels) in expect'
```

## Metadata
You can include some metadata in your model outputs, for this you have to set
the variable `metadata` to `true`:
```yaml
vars:
  metadata: true
```

As every [variable](#options-credentials-vars-etc-precedence), you can set it on
model, group and even node level.

By default this will produce
`"%{comment}Fetched by Oxidized with model %{model} from host %{name} [%{ip}]\n"`
at the first line of every model output. Some models with specific needs (XML
for example) will save the metadata differently (for example, OpnSense and
PfSense save an XML comment at the end of the model).

### Customize metadata
You can customize the metadata produced by setting the varibles `metadata_top`
(top of the file) and `metadata_bottom` (bottom of the file).

These variables accept string templates, and you can include newline characters
(\n) to control formatting.

Both `metadata_top` and `metadata_bottom` support interpolation of dynamic values
using the following substitution templates:
  - `%{model}`: name of the Oxidized model
  - `%{name}`: name of the node
  - `%{ip}`: IP address of the node
  - `%{group}`: group name of the node
  - `%{comment}`: comment string used in the model output (`# `)
  - `%{year}`: current year (`2025`)
  - `%{month}`: current month, zero-padded (`03` for March)
  - `%{day}`: current day, zero-padded (`09`)
  - `%{hour}`: current hour (24-hour format, zero-padded)
  - `%{minute}`: current minute, zero-padded
  - `%{second}`: current second, zero-padded

Example:
```yaml
vars:
  metadata: true
  metadata_top: "%{comment}Model: %{model}; Device %{name} [%{ip}] at %{year}-%{month}-%{day} %{hour}:%{minute}:%{second}\n"
```

### Customize metadata in models
When writing a custom metadata for a model, you can default to
`vars("metadata_*")` or the model default. You need to interpolate the strings
with interpolate_string. This example is taken from OpnSense, and makes an 
XML comment of the default strings, with precedence for vars("metadata_bottom"),
as the XML comment is situated at the bottom.

```ruby
  metadata :bottom do
    xmlcomment interpolate_string(
      vars("metadata_bottom") ||
      vars("metadata_top") ||
      Oxidized::Model::METADATA_DEFAULT
    )
  end
```

You can also change the metadata in the models in your configuration directory with
[monkey patching](Creating-Models.md#monkey-patching-blocks-in-existing-models).
This can be done in two ways:

1. Interpolation string:
```ruby
require 'oxidized/model/ios.rb'

class IOS
  metadata :top, "%{comment}Model: %{model}\n"
  metadata :bottom, "%{comment}Will be placed at the end of the output\n"
end
```

2. For advanced code, you can use a code block, and access every variable of
   the model:

```ruby
require 'oxidized/model/opnsense.rb'
class OpnSense
  metadata :top do
    xmlcomment "Model:#{self.class.name}, hostname: #{@node.name}, ip:#{@node.ip}"
  end

  metadata :bottom, nil
end
```

Remove a previous metadata by setting it to `nil`.

## Store configuration only on significant changes
Some devices produce configuration changes even though nothing relevant
changed. For example, Cisco IOS produces a `Last configuration change at` as
soon as you exit config mode, and FortiOS encrypts its passwords with a
different salt on every run.

By setting the [variable](#options-credentials-vars-etc-precedence)
`output_store_mode` to `on_significant`, you can tell Oxidized only to
store the configuration when significant changes occurred. The default is to
always store the configuration.
```yaml
vars:
  output_store_mode: on_significant
```

For this to work, the model must implement `cmd :significant_changes`:
```ruby
  cmd :significant_changes do |cfg|
    cfg.reject_lines [
      'Last configuration change at',
      'NVRAM config last updated at'
    ]
  end
```

Note that store on significant change only applies to the main configuration,
and will not affect
[output types](Creating-Models.md#advanced-feature-output-type)
