# HPE Networking Instant On 1930

The Instant On 1930 switches (formerly Aruba Instant On) have no CLI, only a
web interface. The model logs in to the web interface, downloads the
startup-config and logs out.

Make sure the `mechanize` gem is installed with your oxidized host (it is
included in the Docker image).

## Configuration

Ensure that the HTTP input is enabled in the Oxidized configuration, e.g.:

```yaml
input:
  default: ssh, http
```

The model connects over plain HTTP (port 80): the switch closes TLS
connections without a close_notify alert, which OpenSSL 3 reports as an
error. When the switch has password encryption enabled (the default), the
credentials are RSA encrypted by the model as the web interface does it.

Note that the model backs up the startup-config: changes that have not been
saved on the switch are not part of the backup.

Tested on firmware InstantOn_1930_3.3.0.0.

Back to [Model-Notes](README.md)
