# standard-kubernetes

Tools an agent needs to work on a Kubernetes cluster:

- **MCP server `kubernetes`** — [kubernetes-mcp-server](https://github.com/containers/kubernetes-mcp-server) (API-native resources, pods, logs, exec, and Helm install/list/uninstall)
- **`kubectl`**, **`helm`**, **`kustomize`**, **`jq`**

`kubectl`, `helm`, `kustomize`, and the MCP server read `KUBECONFIG`. A path is used as-is. Kubeconfig text is saved to `~/.kube/config` and then used. The file is written again only when the text changes, so local edits such as `kubectl config use-context` stay. When `KUBECONFIG` is empty, the CLIs use `~/.kube/config` and the MCP server uses that file or the pod service account. The MCP server does not wrap the CLIs.

Default MCP toolsets are `core`, `config`, and `helm`. Helm upgrades, rollouts, diffs, and Kustomize builds stay on the CLIs. Skill `kubernetes` says which tool to use.

## Setup

Declared in `PACK.yaml` `setup:`. Each script is idempotent and installs into `~/.local/bin` (override with `*_INSTALL_PREFIX` or `KUBERNETES_MCP_PREFIX`).

| Script | Installs |
|---|---|
| `install-kubectl.sh` | `kubectl` from `dl.k8s.io` (or `KUBECTL_VERSION`), sha256-verified |
| `install-helm.sh` | `helm` v3 from `get.helm.sh` (or `HELM_VERSION`), sha256-verified |
| `install-kustomize.sh` | `kustomize` from kubernetes-sigs (or `KUSTOMIZE_VERSION`), sha256-verified |
| `install-jq.sh` | `jq` |
| `install-kubeconfig.sh` | Wrappers so `KUBECONFIG` may be a path or the kubeconfig text |
| `install-kubernetes-mcp.sh` | `kubernetes-mcp-server` binary plus a wrapper on `PATH` |

The wrapper rewrites `~/.config/kubernetes-mcp-server/config.toml` on every start, then execs the binary with `--config`. Stdio logs go to stderr (`log_file = "stderr"`).

## Environment

Declared in `PACK.yaml` `env:` so a deployment can bind them. Values are not stored in the pack.

| Variable | Required | Purpose |
|---|---|---|
| `KUBECONFIG` | no | Path, colon-separated paths, or the kubeconfig text (YAML, JSON, or base64). Text is saved to `~/.kube/config`. Empty uses in-cluster config, then `~/.kube/config`. |
| `KUBERNETES_MCP_READ_ONLY` | no | `true` exposes only read-only MCP tools. |
| `KUBERNETES_MCP_DISABLE_DESTRUCTIVE` | no | `true` hides MCP delete and uninstall tools. Ignored when read-only is set. |
| `KUBERNETES_MCP_TOOLSETS` | no | Comma-separated toolsets. Default `core,config,helm`. |

Setup installs pinned, checksum-verified releases: kubectl v1.37.3, Helm v3.22.1, Kustomize v5.8.3, jq 1.8.2, and kubernetes-mcp-server v0.1.3. Choose another release with `KUBECTL_VERSION`, `HELM_VERSION`, `KUSTOMIZE_VERSION`, `JQ_VERSION`, or `KUBERNETES_MCP_VERSION` (`v0.1.3` or `0.1.3`). An override is checked against the official checksum for that release (or the matching `*_SHA256` variable); without a valid checksum the install fails. A tool that is already on `PATH` is kept as it is. If the release download or its checksum check fails, `install-kubectl.sh` and `install-jq.sh` fall back to a signed apt package, and the installers fall back to Homebrew where it exists; those packages can be a different version than the pin.
