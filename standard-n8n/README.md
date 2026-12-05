# standard-n8n

Optional local workflow server for a Nested agent. Attach this pack when a
deployment should run n8n; the agent image does not start it.

On each boot the agent:

1. Runs `setup/install-n8n.sh` once (`npm install -g n8n@2.49.9`, skipped after
   success). `N8N_INSTALL_VERSION` selects another exact version.
2. Runs `services/start.sh` every boot: n8n on `127.0.0.1:5678`, owner bootstrap,
   and an instance MCP API key. n8n listens only on loopback
   (`N8N_LISTEN_ADDRESS`, default `127.0.0.1`).
3. Reads `runtime/mcp-headers.json` written by that service and attaches the
   `n8n` HTTP MCP server from `mcp/n8n.json`.

The MCP key is created inside n8n and stored in the data directory
(`mcp-token`). It is not a deploy secret. A service that fails to become ready
does not stop the agent.

Bind `N8N_ENCRYPTION_KEY`, `N8N_OWNER_EMAIL`, or `N8N_OWNER_PASSWORD` when the
defaults are wrong. Volumes created by the old in-image sidecar keep working:
an existing `database.sqlite` reuses the previous encryption key and
`n8n-PASS1`. While n8n listens only on loopback (the default
`N8N_LISTEN_ADDRESS`), that legacy password is not reachable from the network. To change it, change the owner password in
n8n first, then bind the new value as `N8N_OWNER_PASSWORD`.
A new install generates a password with 128 random bits.

Skills: `nested-n8n`, `nested-n8n-ai`.
