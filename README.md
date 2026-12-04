# Nested packs

First-party Nested packs. Each directory is one pack. A pack has `PACK.yaml` plus its skills, formulas, and tools.

The built-in pack `nested-core` is not in this repository. The agent compiles that pack into the binary.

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
| `standard-wireguard` | WireGuard tools and tunnels |
| `qlub-investigation` | Slack-led investigation for Qlub |

## Verify and build

`packctl` lives in a Nested checkout. Point `NESTED_BACKEND` at `cluster/backend` in that checkout.

```sh
make verify PACK=standard-builder NESTED_BACKEND=/path/to/cluster/backend
make build  PACK=standard-builder NESTED_BACKEND=/path/to/cluster/backend
```

`make build` writes `dist/<name>-<version>.tar.gz`. That directory is gitignored.

Inside a Nested checkout, the same packs are linked from `cluster/packs`. This command uses the checkout's own `packctl`:

```sh
make -C cluster/packs verify PACK=standard-builder
```
