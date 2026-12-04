# standard-n8n

Optional local workflow server for a Nested agent. Attach this pack when a
deployment should run n8n; the agent image does not start it.

On each boot the agent:

1. Runs `setup/install-n8n.sh` once (`npm install -g n8n`, skipped after success).
2. Runs `services/start.sh` every boot: n8n on `127.0.0.1:5678`, owner bootstrap,
   and an instance MCP API key.
3. Reads `runtime/mcp-headers.json` written by that service and attaches the
   `n8n` HTTP MCP server from `mcp/n8n.json`.

The MCP key is created inside n8n and stored in the data directory
(`mcp-token`). It is not a deploy secret. A service that fails to become ready
does not stop the agent.

Bind `N8N_ENCRYPTION_KEY`, `N8N_OWNER_EMAIL`, or `N8N_OWNER_PASSWORD` when the
defaults are wrong. Volumes created by the old in-image sidecar keep working:
an existing `database.sqlite` reuses the previous encryption key and
`n8n-PASS1`.

Skills: `nested-n8n`, `nested-n8n-ai`.
