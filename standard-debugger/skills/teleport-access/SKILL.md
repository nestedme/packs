---
name: teleport-access
description: >-
  Authenticate to Teleport with a Machine ID bot token and discover/access
  resources behind Teleport (kube clusters, apps, databases, SSH nodes). Use
  before any kubectl, helm, Jaeger, or service call that targets
  Teleport-protected infrastructure.
---

# Teleport Access

Everything behind Teleport is unreachable until the bot identity exists. Do
this first; every other debugging skill depends on it.

## Required environment

| Variable | Purpose |
|----------|---------|
| `TELEPORT_BOT_TOKEN` | Machine ID bot join token (join method `token`). Secret — never print it. |
| `TELEPORT_PROXY` | Proxy Service address, `host:port` (e.g. `teleport.example.com:443`). |
| `TELEPORT_KUBE_CLUSTER` | Optional default kube cluster for `tsh kube login`. |

If `TELEPORT_BOT_TOKEN` or `TELEPORT_PROXY` is unset, Teleport is not
configured for this deployment. For Kubernetes, use `KUBECONFIG` or the pod's
in-cluster credentials instead (`kubectl auth can-i list pods -A`). Stop and
tell the operator to bind the Teleport variables only when the target is
reachable only through Teleport. Do not probe or guess credentials.

## Step 1 — Mint the bot identity (Machine ID, one-shot)

```bash
mkdir -p "$HOME/.tbot" && chmod 700 "$HOME/.tbot"
tbot start --oneshot \
  --join-method=token \
  --token="$TELEPORT_BOT_TOKEN" \
  --proxy-server="$TELEPORT_PROXY" \
  --destination-dir="$HOME/.tbot"
```

This writes an identity file at `$HOME/.tbot/identity` (short-lived client
certificate). On very new tbot builds that reject the legacy flags, use the
service form instead:

```bash
tbot start identity --oneshot \
  --join-method=token \
  --token="$TELEPORT_BOT_TOKEN" \
  --proxy-server="$TELEPORT_PROXY" \
  --output "$HOME/.tbot"
```

Bot certificates are short-lived (often ~1h). When `tsh` starts failing with
expired-cert or unauthorized errors mid-investigation, re-run the one-shot.

Export a helper for the session so later commands stay short:

```bash
export TSH="tsh -i $HOME/.tbot/identity --proxy $TELEPORT_PROXY"
```

The identity file **is** a credential: keep it under `$HOME/.tbot`, never copy
it into workspaces, repos, tickets, or chat output.

## Step 2 — Discover what exists behind Teleport

Always list before assuming names; bot roles see only what they are allowed
to see, so an empty list usually means missing RBAC, not missing resources.

```bash
$TSH ls --format=json          # SSH nodes
$TSH apps ls --format=json     # protected apps (Jaeger, Grafana, Argo CD, ...)
$TSH kube ls --format=json     # Kubernetes clusters
$TSH db ls --format=json       # databases
$TSH status                    # who the bot is, cert expiry
```

Sanity-check reachability first when discovery fails:

```bash
curl -fsS "https://${TELEPORT_PROXY}/webapi/ping" | jq .
```

## Step 3 — Open the access path the task needs

### Kubernetes (feeds the kubernetes-logs and helm-release-discovery skills)

```bash
$TSH kube login "<cluster>"        # merges a context into ~/.kube/config
kubectl config current-context     # confirm
kubectl get ns
```

Use `$TELEPORT_KUBE_CLUSTER` when the task does not name a cluster. Re-run
`kube login` after re-minting the identity.

### Apps over a local tunnel (Jaeger, Argo CD, internal UIs/APIs)

```bash
$TSH apps login "<app>"
$TSH proxy app "<app>" --port 16686 &   # background; speaks plain HTTP locally
curl -fsS http://127.0.0.1:16686/api/services | jq .   # example: Jaeger
```

Kill the background tunnel when done. If `apps login` fails with an RBAC or
`app not found` error, re-check `$TSH apps ls` and the bot role.

### Databases and SSH (rare in debugging, same pattern)

```bash
$TSH db login "<db>" && $TSH proxy db "<db>" --port 5432 &
$TSH ssh <user>@<node> -- <command>    # only when the task explicitly needs a node shell
```

## Failure playbook

| Symptom | Likely cause | Action |
|---------|--------------|--------|
| `token not found or expired` | join token consumed/rotated or wrong join method | ask operator for a fresh bot token; confirm join method is `token` |
| `access denied` on `ls`/`kube login` | bot role lacks the resource | report which resource kind failed; request role widening — do not retry loops |
| connection timeout to proxy | wrong `TELEPORT_PROXY` or egress blocked | verify `webapi/ping`; report network path |
| cert expired mid-task | short bot TTL | re-run the one-shot `tbot start`, then re-`kube login` |
| client/server version mismatch | tsh newer than cluster | report it; operator should pin `TELEPORT_VERSION` and rebuild/redeploy |

## Rules

- Never echo, log, or persist `TELEPORT_BOT_TOKEN` or the identity file.
- Read-only by default: `ls`, `status`, `kube login`, `proxy`, `apps login`.
  No `tctl` mutations, no role edits, no token creation.
- One investigation may need several tunnels; name local ports after the app
  (`--port 16686` for Jaeger) and close them when finished.
