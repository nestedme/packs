# standard-gitea

Gitea MCP tools for a Nested agent. Gitea has no MCP server of its own, so
Nested cannot add a team connector for a Gitea instance the way it does for
GitLab. This pack runs the official
[gitea/gitea-mcp](https://gitea.com/gitea/gitea-mcp) server inside the agent
instead (git-providers SDD 5.6, OI-3).

On each boot the agent:

1. Runs `setup/install-gitea-mcp.sh`: downloads gitea-mcp v1.13.0 for the
   pod's architecture, checks it against the pinned SHA-256, and installs it
   as `~/.local/bin/gitea-mcp` (skipped when that version is installed).
2. Attaches the `gitea-mcp` stdio server from `mcp/gitea-mcp.json` with
   `GITEA_HOST` and `GITEA_ACCESS_TOKEN` from the deployment's MCP credential
   binding for `gitea-mcp`.

## Enable it

1. On the Git accounts page, use **Create MCP connector** on the Gitea
   instance row. It shows the instance URL to use.
2. Create a Gitea personal access token for the account the agent should act
   as (scopes: at least `read:repository` and `read:issue`; add the write
   scopes for tools that change Gitea).
3. Upload this pack (`make -C packs build PACK=standard-gitea`, then
   `POST /pack/v1/packs:upload`) if the cell does not have it yet.
4. Attach `standard-gitea` to the agent deployment and bind the `gitea-mcp`
   MCP credentials:
   - `GITEA_HOST`: the instance base URL, for example `https://git.example.com`.
   - `GITEA_ACCESS_TOKEN`: the token, as a deployment secret.
   - Pack variable `GITEA_READONLY` (optional): `true` for read-only tools.

The token stays in the deployment's secret binding; it is not shared with
other agents and is not the member's gitmod credential (MC-003 is deferred).

To pin another release, set `GITEA_MCP_VERSION` and both
`GITEA_MCP_SHA256_AMD64` and `GITEA_MCP_SHA256_ARM64` in the pack's process
environment. The script refuses a download without a matching checksum.
