# Netgear Configuration

There are several models available with CLI management via telnet (port 60000). To enable telnet configure device with web interface and set 'Maintenance > Troubleshooting > Remote Diagnostics' to 'enable'. All devices behave like one of the following:

## Older models

```text
Connected to 192.168.3.201.

(GS748Tv4)
Applying Interface configuration, please wait ...admin
Password:********
(GS748Tv4) >enable
Password:

(GS748Tv4) #terminal length 0

(GS748Tv4) #show running-config
```

## Newer models

```text
Connected to 172.0.3.203.

User:admin
Password:********
(GS724Tv4) >enable

(GS724Tv4) #terminal length 0

(GS724Tv4) #show running-config
```

The main differences are:

* the prompt for username is different (looks quite strange for older models)
* enable password
  * the older model prompts for enable password and it expects empty string
  * the newer model does not prompt for enable password at all

Configuration for older/newer models: make sure you have defined variable 'enable':

* `'true'` for newer models
* `''` empty string: for older models

One possible configuration:

## oxidized config

```yaml
source:
  default: csv
  csv:
    file: "/home/oxidized/.config/oxidized/router.db"
    delimiter: !ruby/regexp /:/
    map:
      name: 0
      model: 1
      username: 2
      password: 3
    vars_map:
      enable: 4
      telnet_port: 5
```

## router.db

```text
switchOldFW:netgear:admin:adminpw::60000
switchNewFW:netgear:admin:adminpw:true:60000
```

Another approach to set parameters:

## oxidized config

```yaml
  netgear:
    vars:
      enable: true
      telnet_port: 60000
```

[Reference](https://github.com/ytti/oxidized/pull/1268)

## Smart Managed Pro, web interface

Some Smart Managed Pro switches (e.g. XS712Tv2) can only be managed through
their web interface. The `netgearhttp` model logs in with the password,
exports the text configuration ("Maintenance > Export > HTTP File Export",
file type "Text Configuration") and logs out. The export does not change
the configuration of the switch.

Make sure the `mechanize` gem is installed with your oxidized host (it is
included in the Docker image), and that the HTTP input is enabled:

```yaml
input:
  default: ssh, http
```

Only the password is used, the username is ignored.

Note that the model backs up the startup-config: changes that have not been
saved on the switch are not part of the backup.

Tested on an XS712Tv2 with firmware 7.0.0.20.

Back to [Model-Notes](README.md)
