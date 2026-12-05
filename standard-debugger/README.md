# standard-debugger

Formulas in this pack are schema 2.

Standard Nested **debugger** agent capability pack: everything an agent needs
to investigate production incidents — Jaeger traces, Kubernetes pod logs and
events, Helm release mapping, and GitHub deployment evidence — including
clusters and apps that live **behind Teleport** (Machine ID bot access).

Example: attach this pack to a deployment, bind the secrets, and ask
*"why is payments-api returning 500s since 14:05?"* — the
`incident-investigate` formula mints the Teleport bot identity, finds the
release and pods, cross-checks failing traces against pod logs, and reports a
confirmed root cause with quoted evidence.

## Contents

### Skills (6)

| Skill | Purpose |
|---|---|
| `incident-investigation` | Umbrella loop: scope → locate → gather (traces ∥ logs) → confirm → report, with evidence discipline and read-only guardrails |
| `teleport-access` | Authenticate with a Machine ID bot token (`tbot` one-shot), discover nodes/apps/kube clusters/DBs, `tsh kube login`, app/db proxy tunnels |
| `jaeger-tracing` | Jaeger Query HTTP API: services, operations, trace search (error/duration/tags), span anatomy, pod identity from process tags |
| `kubernetes-logs` | Find pods, read bounded timestamped logs (`--previous` for crashes), JSON log parsing with `jq`, events and `describe` |
| `helm-release-discovery` | Service name → Helm release → namespace → selectors → actual pods; image-drift detection; Argo CD/Flux/raw fallbacks |
| `github-deploy-evidence` | `gh` CLI code search for values files, charts, overlays, Argo CD/Flux manifests, deploy workflows, and last-change evidence |

### Subagents (4)

- `debugging-incident-lead` — scopes the incident, delegates to specialists, synthesizes the root-cause report
- `debugging-trace-analyst` — Jaeger search and span-level forensics
- `debugging-pod-investigator` — Helm→pod mapping, logs, events, restarts
- `debugging-deployment-archaeologist` — GitHub charts/values/CI deploy history

### Formulas (3)

- `incident-investigate` — scope → locate → gather → root-cause report (human gate)
- `service-locate` — GitHub evidence → cluster map → deployment-map report
- `trace-analyze` — fetch (by ID or search) → span analysis → findings

### Setup

Declared in `PACK.yaml` `setup:`; run at agent bootstrap, idempotent, each
installs into `~/.local/bin` (override with `*_INSTALL_PREFIX`):

| Script | Installs | Notes |
|---|---|---|
| `install-teleport.sh` | `tsh`, `tbot`, `tctl` | Teleport 18.11.10, pinned SHA-256. Set `TELEPORT_VERSION` to the cluster version for an older cluster (client must not be newer) |
| `install-kubectl.sh` | `kubectl` | v1.37.3, pinned SHA-256 (or `KUBECTL_VERSION`) |
| `install-helm.sh` | `helm` v3 | v3.22.1, pinned SHA-256 (or `HELM_VERSION`) |
| `install-gh.sh` | `gh` 2.103.3 | Immutable Linux release, SHA-256 verified; no apt/brew or other mutable fallbacks |
| `install-jq.sh` | `jq` | 1.8.2, pinned SHA-256 (or `JQ_VERSION`); for JSON logs and Jaeger API responses |

An install with a `*_VERSION` override is checked against the official
checksum for that release (or `*_SHA256`). Without a valid checksum the
install fails; it never installs an unverified download. If the release download or its checksum check fails, `install-kubectl.sh` and `install-jq.sh` fall back to a signed apt package, and the installers fall back to Homebrew where it exists; those packages can be a different version than the pin.

## Required secrets / env

Declared in `PACK.yaml` `env:` so the deploy UI prompts for bindings. Values
are never stored in the pack.

| Variable | Required | Purpose |
|---|---|---|
| `TELEPORT_BOT_TOKEN` | no | Machine ID bot join token (join method `token`); bot role must list/read nodes, apps, kube clusters, DBs. Needed when the infrastructure sits behind Teleport |
| `TELEPORT_PROXY` | no | Teleport Proxy address `host:port`; bind with `TELEPORT_BOT_TOKEN` |
| `GH_TOKEN` | no | GitHub token for `gh` search across the org's repos; without it the GitHub evidence steps report the gap |
| `JAEGER_URL` | no | Direct Jaeger Query URL; otherwise reached via Teleport app access or port-forward |
| `KUBECONFIG` | no | Existing kubeconfig path; otherwise `tsh kube login` is used |
| `TELEPORT_KUBE_CLUSTER` | no | Default Teleport kube cluster name |

Cluster access needs one of these: Teleport (`TELEPORT_BOT_TOKEN` and
`TELEPORT_PROXY`), a `KUBECONFIG` path, or in-cluster credentials.

Setup installs pinned, checksum-verified releases: kubectl v1.37.3, Helm
v3.22.1, jq 1.8.2, GitHub CLI 2.103.3, and Teleport 18.11.10 (`tsh`, `tbot`,
`tctl`). The Teleport client must not be newer than the cluster: set
`TELEPORT_VERSION` to the cluster's version for an older cluster. An override
is checked against the official `.sha256` file and fails without one.

No MCP servers; all capabilities are CLI + HTTP API based.

## Provenance

Created 2026-08-25. All skills, subagents, formulas, and setup scripts are
authored for this pack. `install-gh.sh` is adapted from `standard-builder`.
