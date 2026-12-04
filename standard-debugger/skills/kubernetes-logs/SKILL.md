---
name: kubernetes-logs
description: >-
  Find the right pods and read their logs, events, and state in Kubernetes.
  Use when investigating crashes, errors, restarts, or behavior of a specific
  service — after cluster access exists (teleport-access or KUBECONFIG) and
  the release mapping is known (helm-release-discovery).
---

# Kubernetes Logs

Log reading is evidence collection: bounded, timestamped, and tied back to a
hypothesis. Never tail-follow without limits.

## Preconditions

- Cluster access works: `kubectl get ns` succeeds. If not, do
  `teleport-access` first (or honor a provided `KUBECONFIG`).
- You know the namespace and label selector (from `helm-release-discovery`)
  or at least a name fragment.

## Find the pods

```bash
# By conventional Helm labels (preferred)
kubectl get pods -n <ns> -l app.kubernetes.io/instance=<release> -o wide

# By chart/name label
kubectl get pods -A -l app.kubernetes.io/name=<service> -o wide

# Last resort: name fragment across all namespaces
kubectl get pods -A | grep -i "<service>"
```

Record node, pod IP, and restart count — restarts are a signal, not noise:

```bash
kubectl get pods -n <ns> -l <selector> \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.containerStatuses[*].restartCount}{"\t"}{.status.phase}{"\n"}{end}'
```

## Read the logs (bounded, timestamped)

```bash
# Current container logs, last hour, capped
kubectl logs -n <ns> <pod> -c <container> --timestamps --since=1h --tail=1000

# All containers of a pod when unsure which one fails
kubectl logs -n <ns> <pod> --all-containers --timestamps --tail=500

# The previous container instance — the answer for CrashLoopBackOff
kubectl logs -n <ns> <pod> -c <container> --previous --timestamps --tail=500

# A whole deployment at once (prefix shows which pod spoke)
kubectl logs -n <ns> -l <selector> --all-containers --prefix \
  --since=30m --tail=200 --max-log-requests=10
```

Rules of thumb:

- Always pass `--timestamps`; correlating with traces depends on it.
- Prefer `--since`/`--since-time` over huge `--tail` values.
- `--previous` is the first thing to check when `restartCount > 0`.
- Avoid `-f/--follow` in agent sessions; use repeated bounded reads instead.

## Make JSON logs readable

```bash
# Pass through non-JSON lines untouched
kubectl logs -n <ns> <pod> --since=30m | jq -R 'fromjson? // .'

# Only errors
kubectl logs -n <ns> <pod> --since=1h \
  | jq -R 'fromjson? // empty | select(.level=="error" or .severity=="ERROR")'

# Extract trace/span IDs to hand to the jaeger-tracing skill
kubectl logs -n <ns> <pod> --since=1h \
  | jq -R 'fromjson? // empty | [.time, .level, .msg, .trace_id // .traceID // .trace] | @tsv' \
  | grep -i error
```

## State and events around the pods

```bash
kubectl describe pod -n <ns> <pod>          # conditions, probes, last state, events
kubectl get events -n <ns> --sort-by=.lastTimestamp | tail -n 30
kubectl get pod -n <ns> <pod> -o json \
  | jq '.status.containerStatuses[] | {name, restartCount, lastState}'
```

Watch for: OOMKilled (`lastState.terminated.reason`), probe failures, image
pull errors, eviction, and `FailedScheduling` events.

## Correlate

- Logs → traces: pull `trace_id`/`traceID` fields from error lines, then use
  `jaeger-tracing` to fetch the full trace.
- Traces → logs: span process tags (`hostname`, `k8s.pod.name`, `pod`) name
  the exact pod; read that pod's logs with the commands above.
- Time-align everything: log timestamps, event `lastTimestamp`, and trace
  start times must overlap the incident window before you conclude anything.

## Guardrails

- Read-only: `get`, `describe`, `logs`. No `delete`, `rollout restart`,
  `exec` into production containers, or `apply` unless the operator
  explicitly asks.
- Secrets live in env vars and mounted files — do not dump `env` output or
  `secret` objects into the report.
