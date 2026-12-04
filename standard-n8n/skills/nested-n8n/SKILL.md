---
name: nested-n8n
description: >-
  Use the local n8n server started by the standard-n8n pack. Create, update,
  and run workflows through the n8n MCP server.
---

# Local n8n

This pack installs n8n and starts it on loopback at every agent boot. The instance MCP server is attached as **`n8n`**.

- **UI / API:** `http://127.0.0.1:5678`
- **MCP:** `http://127.0.0.1:5678/mcp-server/http` (server name `n8n`)
- **Data directory:** `/nested/n8n` when `/nested` is writable, otherwise `~/.nested/n8n`

Prefer **n8n MCP tools** for create, update, and run. Do not hand-roll the n8n REST API when the `n8n` server is available.

The owner password and encryption key live in that data directory (`.owner_password`, `.encryption_key`) unless the deployment sets `N8N_OWNER_PASSWORD` or `N8N_ENCRYPTION_KEY`. Do not print them.

If the `n8n` MCP server is not in the session, say n8n is unavailable. Do not invent workflow endpoints.

For which AI path to use inside a workflow, open skill `nested-n8n-ai`.
