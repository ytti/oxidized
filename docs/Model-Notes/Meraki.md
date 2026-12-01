# Cisco Meraki

Meraki devices are configured in the Dashboard, not on the device, so there is
no CLI to read. The `meraki` model reads the configuration from the
[Dashboard API v1](https://developer.cisco.com/meraki/api-v1/) with the `http`
input and stores it as one document per node, with one line per setting (or
as JSON). It only sends `GET` requests.

## What a node is

A node is a device, a network or an organization. Set exactly one of these
variables on the node:

| Variable                 | The node backs up |
|--------------------------|-------------------|
| `meraki_serial`          | One device: its attributes and management interface, the port configuration and layer 3 interfaces and static routes of a switch, the radio settings of an access point. |
| `meraki_network_id`      | One network: general settings, SNMP, syslog servers, alerts, group policies, VLAN profiles, the firmware versions and the next scheduled upgrade, the SSIDs (with the layer 3 firewall and traffic shaping rules of enabled SSIDs), RF profiles and wireless settings, the switch settings (STP, MTU, DHCP server policy, ACLs, access policies, QoS, storm control, port schedules, link aggregations), and the list of devices in the network. |
| `meraki_organization_id` | One organization: its settings, administrators, login security, SAML and SNMP settings. |

The network node lists the devices of the network, so a device that is added
or removed shows up as a change there. Each device still needs a node of its
own for its configuration.

Appliances, cameras, cellular gateways and sensors are backed up with their
device attributes and management interface only; the settings specific to
those products are not read yet.

## Requirements

- A Dashboard API key. The model only reads, so the key of a read-only
  administrator is enough.
- The API host is `api.meraki.com`. Set the variable `meraki_api_host` for
  another region (for example `api.meraki.cn`). The http input does not follow
  redirects, so use the host that answers your organization directly.
- The address of the node is not used: every node is read from the API host.
  Give each node a name of its own.

## Configuration

```yaml
# the node names are not host names
resolve_dns: false
input:
  default: ssh, http
  http:
    ssl_verify: true
models:
  meraki:
    input: http
    password: <Dashboard API key>
    vars:
      remove_secret: true
      # meraki_format: json
source:
  default: csv
  csv:
    file: ~/.config/oxidized/router.db
    delimiter: !ruby/regexp /:/
    map:
      name: 0
      model: 1
    vars_map:
      meraki_serial: 2
      meraki_network_id: 3
      meraki_organization_id: 4
```

`router.db`:

```text
sw1:meraki:Q2XX-XXXX-XXXX::
ap1:meraki:Q2YY-YYYY-YYYY::
office-network:meraki::N_123456789012345678:
my-organization:meraki:::123456
```

Set `ssl_verify: true`: without it the http input does not verify the
certificate of the host the API key is sent to.

## Format

A node is stored with one line per setting:

```text
switchPorts[1].enabled = true
switchPorts[1].name = "uplink"
switchPorts[1].vlan = 10
wirelessSsids[0].authMode = "psk"
```

A changed line then says by itself what was changed, which reads well in a
diff. The entries of a list are shown by their `portId`, `number`, `serial`,
`id` or `name` when every entry has one and it is unique, and by their
position otherwise. The values are JSON.

Set the variable `meraki_format` to `json` to store the node as pretty-printed
JSON with sorted keys instead, as the API returns it. As any variable, it can
be set for all nodes of the model, for a group or for one node (a column of
`router.db` with `vars_map`).

## Secrets

The API returns pre-shared keys, RADIUS secrets and SNMP community strings in
clear text. With `remove_secret`, the value of every key whose name looks like
a secret (`psk`, `passphrase`, `password`, `secret`, `community`...) is replaced
with `<secret hidden>`.

## What is left out

State is not stored, as it changes without anyone changing the configuration
and would create a new version on every run: the address a device got
(`lanIp`), `configurationUpdatedAt`, the last login of an administrator, the
list of available firmware versions, the last upgrade, and the `url` and
`details` keys the API adds to some objects. A firmware upgrade
still shows up, as the `firmware` of each device and the current version of
the network are kept.

## Rate limit

The Dashboard API allows a limited number of requests per second for an
organization (10 at the time of writing), shared by everything that uses the
API, while Oxidized fetches many nodes at once.

- The requests of all Meraki nodes are spaced: one every 0.2 seconds by
  default, which leaves half of the limit to other users of the API. Change
  it with the variable `meraki_request_interval` (seconds).
- When the limit is hit anyway, or when an answer is not JSON (a gateway
  error in front of the API), the model waits and retries the request, up to
  five times.

A device node sends 4 to 7 requests, a network node about 20 plus two for
each enabled SSID.

Back to [Model-Notes](README.md)
