# Raritan Configuration

The `raritan` model backs up Raritan PDUs and transfer switches running Xerus
firmware (tested on PX3 and PX4). It downloads the raw configuration over HTTPS
(`/cgi-bin/raw_config_download.cgi`) or SCP (`/raw_config.txt`). See "Uploading
or Downloading Raw Configuration Data" in the Raritan user guide for how to
upload settings from this file.

Lines starting with `#INTERNAL#` are not stored: they contain runtime state such
as energy counters and session history, which changes with every download and
cannot be uploaded.

## Requirements
- HTTPS or, for SCP, SSH must be enabled on the device.
- The user must have **Administrator Privileges**. Raritan does not allow
  other users to download the raw configuration.
- The `http` or `scp` input must be activated in the Oxidized configuration:

```yaml
models:
  raritan:
    username: backup-user
    password: backup-password
    input: http
```

The `http` input verifies the TLS certificate only if `input.http.ssl_verify` is
`true`.

## Secrets
The raw configuration contains secrets such as SNMP communities and password
hashes. Set `remove_secret: true` to hide them:

```yaml
models:
  raritan:
    vars:
      remove_secret: true
```

Back to [Model-Notes](README.md)
