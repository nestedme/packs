# Nested packs

These folders are packs for the Nested app.

Each folder is one pack. A pack has `PACK.yaml`, plus its skills, formulas, and tools.

You add a pack in the Nested app. You do not build it in this repository.

The built-in pack `nested-core` is not here. The agent includes that pack.

## Shared skills

`standard-builder` and `standard-documenter` both ship the `typography` skill.
When an agent has both packs, the later pack replaces the skill with the same
name. Keep the two copies identical: change both in the same commit.

## Packs

| Directory | Role |
| --- | --- |
| `standard-builder` | Build and change software |
| `standard-debugger` | Investigate failures |
| `standard-documenter` | Write documents and presentations |
| `standard-docker` | Docker CLI and dockerd |
| `standard-gitea` | Gitea MCP for one Gitea instance |
| `standard-kubernetes` | Kubernetes MCP, kubectl, Helm, and Kustomize |
| `standard-n8n` | Local n8n and its MCP |
| `standard-ollama` | Local Ollama |
| `standard-social` | X (Twitter) and LinkedIn MCP servers and social-media skill |
| `standard-wireguard` | WireGuard tools and tunnels |
