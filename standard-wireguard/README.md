# standard-wireguard

WireGuard for a Nested agent: `wg`, `wg-quick`, and the `wg-vpn` helper. Attach the pack to a deployment that should join one or more VPNs from provided `.conf` files.

The agent image does not include WireGuard. This pack installs it at bootstrap and connects on every boot.

A tunnel needs `CAP_NET_ADMIN`. Run the agent as a Sysbox system container (`runtimeClassName=sysbox-runc`) or a privileged container. When the kernel module is unavailable, `wg-vpn` uses `wireguard-go`, which also needs `/dev/net/tun`.

## What the agent gets

| Piece | Role |
|---|---|
| `setup/install-wireguard.sh` | `wireguard-tools`, `iproute2`, `iptables`, and `wireguard-go` when the package exists |
| `setup/install-wg-vpn.sh` | Copies `wg-vpn` to `~/.local/bin` and runs its offline self-test |
| `services/start.sh` | Refreshes `wg-vpn` and runs `wg-vpn sync` on every boot |
| skill `wireguard` | How to connect, add a tunnel, and limit routes |
| `guide/wireguard.md` | Short section in the agent guide |

Saved configs, including private keys, are written to `~/.config/wireguard/<name>.conf` mode `600`. `wg-vpn show <name>` prints that file with `PrivateKey` and `PresharedKey` redacted.

## Environment

Declared in `PACK.yaml` `env:`. Values are not stored in the pack. Bind them on the deployment.

| Variable | Purpose |
|---|---|
| `WIREGUARD_CONF` | First source. Path, directory of `*.conf`, colon-separated paths, config text, or base64. Inline and base64 use interface `wg0`. A file `office.conf` uses interface `office`. |
| `WIREGUARD_ALLOWED_IPS` | Destinations that use the first source. `10.10.0.0/16,192.168.1.50` or, for several files, `office=10.8.0.0/24;home=192.168.50.0/24`. |
| `WIREGUARD_CONF_2` | Second source. Inline and base64 use `wg1`. |
| `WIREGUARD_ALLOWED_IPS_2` | Destination limit for the second source. |
| `WIREGUARD_CONF_3` | Third source. Inline and base64 use `wg2`. |
| `WIREGUARD_ALLOWED_IPS_3` | Destination limit for the third source. |
| `WIREGUARD_AUTO_UP` | `false` saves configs and does not connect. Default is connect. |
| `WIREGUARD_ALLOW_DEFAULT_ROUTE` | `true` allows `0.0.0.0/0`, `::/0`, and the `0.0.0.0/1` + `128.0.0.0/1` pair. Default refuses them. |
| `WIREGUARD_APPLY_DNS` | `true` keeps `DNS=` from the conf. Default drops it. |
| `WIREGUARD_ALLOW_HOOKS` | `true` runs `PreUp` / `PostUp` / `PreDown` / `PostDown`. Default drops them. |

`wg-vpn` also reads `WIREGUARD_CONF_4` through `WIREGUARD_CONF_8` (and the matching `WIREGUARD_ALLOWED_IPS_N`) when those variables are present in the environment.

A route limit replaces every peer `AllowedIPs` on that tunnel. `Table = off` is removed when a limit is set, so `wg-quick` installs routes for the limited ranges. Addresses outside the list stay on the agent's normal route.

Config text must keep its line breaks. Base64 is the single-line form:

```sh
base64 < office.conf | tr -d '\n'
```

Paths cannot contain spaces. Put those files in a directory and point `WIREGUARD_CONF` at the directory.

## Agent commands

```sh
wg-vpn status
wg-vpn routes
wg-vpn show office
wg-vpn up --name office --allowed-ips 10.8.0.0/24 ./office.conf
wg-vpn down office
wg-vpn sync
```

`wg-vpn sync` is what boot runs. It replaces env-managed tunnels with the current variables, leaves tunnels the agent added with `wg-vpn up`, and connects every saved config unless `WIREGUARD_AUTO_UP` is false.

## Build and verify

```sh
make -C cluster/packs verify PACK=standard-wireguard
make -C cluster/packs build   PACK=standard-wireguard
# → cluster/packs/dist/standard-wireguard-0.1.1.tar.gz
```
