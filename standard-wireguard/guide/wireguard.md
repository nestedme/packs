### WireGuard

This deployment has `wg`, `wg-quick`, and `wg-vpn`. Open skill `wireguard` before connecting a tunnel. `WIREGUARD_CONF`, `WIREGUARD_CONF_2`, and `WIREGUARD_CONF_3` each accept a `.conf` file, a directory of `.conf` files, a colon-separated path list, the config text, or base64 of that text. `WIREGUARD_ALLOWED_IPS` (and `_2`, `_3`) is the destination list for that tunnel; only those IPs use the tunnel. A full tunnel (`0.0.0.0/0` or `::/0`) stays down until `WIREGUARD_ALLOW_DEFAULT_ROUTE=true`.
