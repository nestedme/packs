---
name: helm-release-discovery
description: >-
  Map a service name to its Helm release, namespace, workloads, and running
  pods. Use when you know which service is misbehaving but not which release,
  namespace, or pods serve it — the bridge between "service X is failing" and
  "read logs from pod Y".
---

# Helm Release Discovery

The question answered here: **which pods actually run service X, and which
Helm release owns them?**

## Preconditions

- Cluster access works (`teleport-access` done or `KUBECONFIG` set):
  `helm ls -A` and `kubectl get ns` succeed.
- A service name or strong hint. If the deploy source (repo/chart) is
  unknown, run `github-deploy-evidence` first to learn release-name and
  namespace candidates.

## Step 1 — Find candidate releases

```bash
helm ls -A                                # everything, all namespaces
helm ls -A -f "<service>"                 # name filter (regexp)
helm ls -A -o json | jq -r '.[] | [.name, .namespace, .chart, .status, .updated] | @tsv'
```

Note the chart column: `myservice-1.4.2` tells you the chart name and
version. No match? The workload may not be Helm-managed — jump to
"Not Helm?" below.

## Step 2 — Read the release

```bash
helm get values  <release> -n <ns> -a     # effective values: image tags, replicas, ingress
helm get manifest <release> -n <ns>       # rendered YAML of every managed object
helm get notes   <release> -n <ns>        # chart notes often name the service/ports
```

From the manifest, extract the workload selectors — these are the ground
truth for finding pods:

```bash
helm get manifest <release> -n <ns> \
  | yq '. | select(.kind=="Deployment" or .kind=="StatefulSet") | {name: .metadata.name, labels: .spec.selector.matchLabels}'
```

(`yq` optional; reading the YAML by eye is fine — capture
`spec.selector.matchLabels` for each Deployment/StatefulSet.)

## Step 3 — Resolve to pods

```bash
# Conventional Helm labels work for most charts
kubectl get pods -n <ns> -l app.kubernetes.io/instance=<release> -o wide

# Otherwise use the matchLabels captured from the manifest
kubectl get pods -n <ns> -l app=<name>,release=<release> -o wide
```

Confirm what is *actually* running (values lie when drifted):

```bash
kubectl get pods -n <ns> -l <selector> \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.containers[*].image}{"\n"}{end}'
```

Compare the running image tag with `helm get values` output and with what
GitHub says was deployed last (`github-deploy-evidence`). A mismatch is a
finding.

## Not Helm?

Check how the workload is managed before inventing a release:

```bash
kubectl get deploy,sts -A --show-labels | grep -i "<service>"
# managed-by=Helm            → helm release exists; search harder (other ns/context)
# app.kubernetes.io/... + argocd → GitOps: find the Application
kubectl get applications -A -l app.kubernetes.io/name=<service> 2>/dev/null
kubectl get kustomizations,helmreleases -A 2>/dev/null | grep -i "<service>"   # Flux
```

- **Argo CD**: the `Application` spec (`source.repoURL`, `path`, `helm.values`,
  `destination.namespace`) is the deployment record — and direct GitHub
  evidence for `github-deploy-evidence`.
- **Kustomize/raw**: no release exists; go straight to pods via labels and
  use GitHub for the overlay that produced them.

## Output

Hand downstream skills a concrete map:

```text
service:    payments-api
release:    payments-api (ns: payments, chart: payments-api-1.4.2, status: deployed)
selector:   app.kubernetes.io/instance=payments-api
pods:       payments-api-7d9c… (node-12, restarts=3), …
image:      registry.example.com/payments-api:1.4.2 (values say 1.4.3 → drift?)
```

## Guardrails

- Read-only: `helm ls/get`, `kubectl get/describe`. Never `helm upgrade`,
  `rollback`, or `uninstall` during debugging.
- Multiple clusters behind Teleport: re-run `tsh kube login <cluster>` per
  cluster and re-check `kubectl config current-context` before trusting any
  output.
