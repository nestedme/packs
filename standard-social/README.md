# standard-social

X (Twitter) and LinkedIn MCP tools, resources, prompts, and agent skill for a Nested agent.

On each boot the agent:

1. Runs `setup/install-social-mcp.sh`: checks for Bun (installing pinned Bun 1.4.5 with SHA-256 verification if missing), downloads a pinned SHA-256-verified archive of [`nestedme/mcp`](https://github.com/nestedme/mcp), builds it, and installs `~/.local/bin/mcp-x` and `~/.local/bin/mcp-linkedin` (skipped on later boots when that version is already installed).
2. Attaches the `x` (`mcp-x`) and `linkedin` (`mcp-linkedin`) stdio MCP servers from `mcp/x.json` and `mcp/linkedin.json`.
3. Loads the `social-media` skill and `guide/social.md` workspace guide.

## What is included

- **`x` MCP server (`mcp-x`):** 89 X API v2 tools (+ `server_status`), 7 static resources, 6 resource templates, and 8 prompts covering posts, media uploads, timelines, users, follows/blocks/mutes, likes/reposts/bookmarks, lists, DMs, spaces, trends, communities, compliance, and stream rules.
- **`linkedin` MCP server (`mcp-linkedin`):** 68 LinkedIn REST API tools (+ `server_status`), 5 static resources, 6 resource templates, and 8 prompts covering OpenID profile, posts, polls, articles, image/video/PDF carousel uploads, comments, reactions, Company & Showcase Page management and analytics, events, marketing/ads, and taxonomies.
- **`social-media` skill:** Safe workflows for posting with media, managing LinkedIn Showcase Pages, confirming before publishing, and diagnosing scope/tier errors.

## Enable it

1. Obtain access tokens using the step-by-step guide in [`nestedme/mcp/docs/setup-and-usage.md`](https://github.com/nestedme/mcp/blob/main/docs/setup-and-usage.md):
   - **`X_ACCESS_TOKEN`**: OAuth 2.0 user access token from the X Developer Portal.
   - **`LINKEDIN_ACCESS_TOKEN`**: OAuth 2.0 access token from the LinkedIn Developer Portal (enable **Sign In with LinkedIn using OpenID Connect**, **Share on LinkedIn**, and **Community Management API** for Company/Showcase Pages).
2. Attach `standard-social` to your Nested agent deployment.
3. Bind the MCP credential secrets on the deployment:
   - For `x`: bind `X_ACCESS_TOKEN` as a deployment secret.
   - For `linkedin`: bind `LINKEDIN_ACCESS_TOKEN` as a deployment secret.
4. Optional pack environment variables:
   - `X_BEARER_TOKEN`: app-only Bearer token for X public reads (`use_app_token: true`).
   - `LINKEDIN_API_VERSION`: monthly `Linkedin-Version` header (`YYYYMM`, defaults to `202602`).

## Pinning a newer `nestedme/mcp` commit

Set `SOCIAL_MCP_REF` and `SOCIAL_MCP_SHA256` in the pack process environment (or update the defaults in `setup/install-social-mcp.sh`). The installer refuses any download whose SHA-256 does not match.
