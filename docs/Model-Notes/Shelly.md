# Shelly

Backs up the configuration of [Shelly](https://www.shelly.com/) devices as JSON
through their local HTTP API. Shelly Cloud is not needed, and the model only
performs read-only requests.

| Generation       | API                                                       |
|------------------|-----------------------------------------------------------|
| Gen1             | [HTTP endpoints](https://shelly-api-docs.shelly.cloud/gen1/) |
| Gen2, Gen3, Gen4 | [RPC over HTTP](https://shelly-api-docs.shelly.cloud/gen2/)  |

The generation is detected automatically. On Gen2+ devices, the model asks the
device which RPC methods it supports and skips the sections it does not support.
If a supported section cannot be fetched completely, the whole backup fails.

## Configuration

```yaml
input:
  default: ssh, http
  http:
    timeout: 20
models:
  shelly:
    username: admin
    password: secret
    vars:
      shelly_include_script_code: true
      shelly_include_kvs: true
      remove_secret: true
```

`input.http.timeout` applies to all models using the http input. Without it, an
unreachable device is only given up after 60 seconds.

## Authentication

The model asks the device if authentication is enabled, and only sends
credentials if it is.

- Gen1: HTTP Basic authentication with the configured username and password.
- Gen2+: HTTP Digest authentication (SHA-256) with the configured password. The
  username is always `admin`, as these devices have no other user.

The connection is not encrypted, so back up the devices over a trusted network.

## Variables

| Variable                     | Default | Description                            |
|------------------------------|---------|----------------------------------------|
| `shelly_include_script_code` | `false` | Store the source code of the scripts   |
| `shelly_include_kvs`         | `false` | Store the key-value storage (KVS)      |
| `remove_secret`              | `false` | Hide [secrets](#secrets)               |

## Collected sections

| Section                    | Generation | Content                                         |
|----------------------------|------------|-------------------------------------------------|
| `device`, `generation`     | all        | Model, MAC address, firmware                    |
| `configuration`            | all        | `/settings` or `Shelly.GetConfig`               |
| `actions`                  | Gen1       | Action URLs                                     |
| `dynamic_components`       | Gen2+      | BTHome devices and sensors, virtual components  |
| `sensor_addon_peripherals` | Gen2+      | Peripherals of the sensor add-on                |
| `schedules`, `webhooks`    | Gen2+      | Schedules and webhooks                          |
| `scripts`                  | Gen2+      | Name, autostart, SHA-256 hash, optionally code  |
| `kvs`                      | Gen2+      | Key-value storage, only if enabled              |

Runtime state such as relay states, measurements, the clock, running scripts
and revision counters is not stored.

## Secrets

With `remove_secret`, the model hides values with a name such as `pass`,
`password`, `key`, `token`, `secret` or `pin_code`, and credentials in URLs
(`http://user:password@host/` and parameters such as `?token=`).

This cannot find every secret: scripts, webhook URLs and KVS values are free
text. **Review them before enabling `shelly_include_script_code` or
`shelly_include_kvs`**, and restrict the access to the stored configurations.

Devices do not return write-only secrets, such as the Wi-Fi password of Gen2+
devices. They are not part of the backup and must be set again after a restore.

## Limitations

- Restoring a configuration is not supported.
- Battery-powered devices only answer while they are awake.
- KVS often contains data written by scripts. This may produce many versions, and
  the backup fails if the data changes during the download.
- The brightness and color of Gen1 lights are part of their settings, so changing
  them produces a new version.
- If a Gen2+ device with authentication answers the first request with an error
  other than 401 (e.g. 429 after too many failed logins), the http input repeats
  the request with Basic authentication, which sends the password in clear text.
