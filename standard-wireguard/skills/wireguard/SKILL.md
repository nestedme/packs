---
name: wireguard
description: >-
  Connect this agent to WireGuard VPNs with wg-vpn. Use when the user supplies
  a WireGuard .conf, asks to join a VPN, add another tunnel, or limit which
  IPs use a tunnel.
---

# WireGuard

The `standard-wireguard` pack installs `wg`, `wg-quick`, `ip`, `iptables`, and `wg-vpn`. Configs and private keys live in `~/.config/wireguard/` mode `600`. Read them with `wg-vpn show`. That command redacts `PrivateKey` and `PresharedKey`.

Bring a tunnel up only after you know which destinations should use it. Pass those ranges with `--allowed-ips`. They replace every peer `AllowedIPs` on that tunnel, and `wg-quick` installs routes for those ranges only. Everything else keeps the agent's normal route.

## Commands

```bash
wg-vpn status
wg-vpn routes
wg-vpn show <name>
wg-vpn up --name <name> --allowed-ips <cidrs> <file>
wg-vpn up --name <name> --allowed-ips <cidrs> -   # config on stdin
wg-vpn up --all
wg-vpn down <name>
wg-vpn down <name> --forget
wg-vpn sync
```

`<cidrs>` is a comma-separated list such as `10.10.0.0/16,192.168.1.50`. A bare IP is treated as a single host (`/32` or `/128`).

Check `wg-vpn status` and `wg-vpn routes` before saying the VPN is up. `status` prints each saved tunnel as `up` or `down`. `routes` prints the destinations that currently use each interface.

## More than one tunnel

Each config needs its own interface name. A file `office.conf` becomes interface `office`. Pass `--name` when the source is stdin or when the file name is not a valid interface name (letter first, at most 15 characters).

```bash
wg-vpn up --name office --allowed-ips 10.8.0.0/24 /path/office.conf
wg-vpn up --name home --allowed-ips 192.168.50.0/24 /path/home.conf
```

Boot can do the same from the environment. `WIREGUARD_CONF`, `WIREGUARD_CONF_2`, and `WIREGUARD_CONF_3` are three sources. A source may be one file, a directory of `*.conf`, or a colon-separated path list. Inline text and base64 use `wg0`, then `wg1`, then `wg2`. `WIREGUARD_ALLOWED_IPS` matches the first source. For a directory, set a per-tunnel limit: `office=10.8.0.0/24;home=192.168.50.0/24`.

`wg-vpn sync` rewrites the env-managed tunnels and connects every saved config. `WIREGUARD_AUTO_UP=false` saves them and leaves them down. `wg-vpn up --all` connects saved configs later.

## Full tunnel

A conf that sends all traffic (`0.0.0.0/0`, `::/0`, or `0.0.0.0/1` together with `128.0.0.0/1`) is refused. Set a route limit so platform traffic stays on the normal route. Pass `--allow-default-route`, or set `WIREGUARD_ALLOW_DEFAULT_ROUTE=true`, only when the user has explicitly asked for every destination to use the tunnel. Tell the user that this can cut the agent off from the Nested platform.

## Config text

Write a conf the user pasted into a mode `600` file, then pass that path to `wg-vpn up`. YAML-style single-line text is invalid. Base64 is the single-line form:

```bash
base64 < office.conf | tr -d '\n'
```

`DNS=` lines are dropped unless `WIREGUARD_APPLY_DNS=true` or you pass `--dns`. `PreUp`, `PostUp`, `PreDown`, and `PostDown` are dropped unless `WIREGUARD_ALLOW_HOOKS=true` or you pass `--hooks`. Leave hooks off unless the user asked to run those commands.

## When up fails

Say what `wg-vpn` printed. Connecting needs `CAP_NET_ADMIN`: a Sysbox system container or a privileged container. When the kernel WireGuard module is absent, the tool uses `wireguard-go`, which also needs `/dev/net/tun`. The agent process still starts if the tunnel cannot come up.
