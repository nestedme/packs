---
name: kubernetes
description: >-
  Work with a Kubernetes cluster using the kubernetes MCP server, kubectl,
  helm, and kustomize. Use when listing or changing workloads, reading logs
  and events, installing or inspecting Helm releases, or rendering Kustomize
  overlays.
---

# Kubernetes

The `standard-kubernetes` pack installs:

| Tool | Role |
|---|---|
| MCP server `kubernetes` | API-native list, get, logs, exec, apply, scale, and Helm install/list/uninstall |
| `kubectl` | Rollouts, diffs, explain, auth, multi-document apply, port-forward |
| `helm` | Template, upgrade, history, values, and manifest inspection |
| `kustomize` | `kustomize build` for overlays (`kubectl apply -k` also works) |
| `jq` | Filter `kubectl -o json` output |

Prefer the **`kubernetes` MCP tools** for a single resource or a bounded list. Use the CLIs when the MCP tool does not cover the job.

## Cluster access

Check access before the first mutation:

```bash
kubectl cluster-info
kubectl config current-context
kubectl auth can-i --list
```

`KUBECONFIG` may be a file path, a colon-separated list of paths, or the kubeconfig itself (YAML, JSON, or base64). A path is used as-is. Text is saved to `~/.kube/config` and the tools use that file. The file is written again only when the `KUBECONFIG` text changes, so `kubectl config use-context` stays in effect. YAML must keep its line breaks. A kubeconfig saved from a single-line field is one flattened line, and kubectl then fails with `yaml: mapping values are not allowed in this context`. Tell the user to paste it again into the multiline secret value so each line stays on its own line. JSON and base64 may stay on one line. When `KUBECONFIG` is empty, `kubectl`, `helm`, and `kustomize` use `~/.kube/config`. The MCP server uses that file, or the pod service account when the file is absent. The CLIs do not use the pod service account.

Pass `--context <name>` on `kubectl` and `helm` when the kubeconfig has more than one context and the user named one. The MCP server follows the kubeconfig current context.

If those commands fail, say the cluster is unreachable and stop. Do not invent resource names, log lines, or Helm releases.

## Read-only sessions

When `KUBERNETES_MCP_READ_ONLY` is `true` or `1`:

- Use only read-only MCP tools (`*_list`, `*_get`, `pods_log`, `pods_top`, `helm_list`).
- CLI commands stay read-only: `get`, `describe`, `logs`, `auth can-i`, `explain`, `helm list`, `helm get`, `helm template`, `helm history`, `kustomize build`.
- Do not apply, delete, scale, exec, roll out, or upgrade.

When `KUBERNETES_MCP_DISABLE_DESTRUCTIVE` is `true` or `1` (and read-only is off), the MCP server hides delete and uninstall tools. Still avoid `kubectl delete` and `helm uninstall` unless the user named that exact object.

## Which tool

| Job | Use |
|---|---|
| List or get pods, events, or any resource | MCP `pods_*` / `resources_*` |
| Pod logs, previous container, or a short exec | MCP `pods_log`, `pods_exec` |
| Create or update one resource | MCP `resources_create_or_update` with the **full** object. Omitted fields this tool previously set are removed. `resources_get` first, edit, then send the whole object. |
| Scale a Deployment or StatefulSet | MCP `resources_scale` |
| Install, list, or uninstall a Helm release | MCP `helm_install`, `helm_list`, `helm_uninstall` |
| Render a chart, diff an upgrade, read history or values | `helm` CLI |
| Multi-document apply, server dry-run, rollout, explain, port-forward | `kubectl` |
| Render a Kustomize overlay | `kustomize build`, then apply with `kubectl` |

`KUBERNETES_MCP_TOOLSETS` defaults to `core,config,helm`. Extra toolsets (for example `tekton`) appear only when that variable lists them.

Page large MCP lists with `limit` and `continue` (Helm uses `limit` and `offset`). A list that exceeds the server response cap fails until you page it.

## kubectl

```bash
kubectl get pods -n <ns> -l <selector> -o wide
kubectl get events -n <ns> --sort-by=.lastTimestamp
kubectl logs -n <ns> <pod> -c <container> --timestamps --since=1h --tail=500
kubectl logs -n <ns> <pod> -c <container> --previous --timestamps --tail=500
kubectl describe deploy -n <ns> <name>
kubectl rollout status deploy/<name> -n <ns>
kubectl diff -f <file> -n <ns>
kubectl apply --dry-run=server -f <file> -n <ns>
kubectl explain deploy.spec.strategy --recursive=false
```

- Always pass `--timestamps` on logs. Prefer `--since` over a huge `--tail`.
- `--previous` is the first read when `restartCount > 0`.
- Do not use `-f` / `--follow`.
- JSON logs: `kubectl logs ... | jq -R 'fromjson? // .'`

Apply only after a server dry-run, and only when the user asked for the change:

```bash
kubectl apply --dry-run=server -f <file> -n <ns>
kubectl apply -f <file> -n <ns>
kubectl apply -k <overlay>
```

## Helm

```bash
helm ls -A -o json | jq -r '.[] | [.name, .namespace, .chart, .status, .app_version] | @tsv'
helm get values <release> -n <ns> -a
helm get manifest <release> -n <ns>
helm history <release> -n <ns>
helm template <release> <chart> -n <ns> -f values.yaml
helm upgrade <release> <chart> -n <ns> -f values.yaml --dry-run=server
```

MCP `helm_install` is for a new release from an `oci://` or `https://` chart (or a repo/chart name). Use the `helm` CLI for upgrades, rollbacks, and rendered diffs. `file://` and `http://` chart URLs are rejected by the MCP server.

Map a release to pods with the standard labels:

```bash
kubectl get pods -n <ns> -l app.kubernetes.io/instance=<release> -o wide
```

## Kustomize

```bash
kustomize build <overlay>
kustomize build <overlay> | kubectl apply --dry-run=server -f -
kubectl apply -k <overlay>
kubectl diff -k <overlay>
```

## Safety

- Name the namespace and the object in every mutating command.
- Do not delete a namespace, a CRD, a PersistentVolume, or anything in `kube-system` unless the user asked for that exact object.
- Do not drain or cordon nodes, and do not change cluster RBAC, unless that was the request.
- A delete or uninstall needs the user's explicit object name. "Clean this up" is not that name.
- Quote the command output you relied on. Do not summarize a log line you did not read.
