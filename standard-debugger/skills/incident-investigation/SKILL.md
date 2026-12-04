---
name: incident-investigation
description: >-
  Orchestrate a production incident investigation end to end — scope the
  symptom, locate the service's deployment via GitHub and Helm, gather trace
  and log evidence through Teleport, and produce a root-cause report. Use
  when asked to debug "why is X failing/slow/down" in a live environment.
---

# Incident Investigation

The umbrella skill. It sequences the other debugging skills into one
hypothesis-driven loop and enforces evidence discipline.

## The loop

```text
scope ──► locate ──► gather (traces ∥ logs ∥ events) ──► hypothesize ──► confirm ──► report
              ▲                    │
              └────── new leads ◄──┘
```

### 1. Scope the symptom

Pin down before touching any system:

- **What**: exact error, status code, latency regression, or crash.
- **When**: incident window (start–end). Everything you query is filtered by
  this window; convert once to epoch microseconds for Jaeger and RFC3339 for
  kubectl `--since-time`.
- **Where**: service name(s), environment (staging/prod), cluster if known.

If the request is vague ("it's slow"), ask one sharp question or pick the
smallest concrete signal (e.g. "5xx on /checkout since 14:05") and state your
assumption.

### 2. Locate the deployment

1. `teleport-access` — mint the bot identity, list kube clusters and apps.
2. `github-deploy-evidence` — repo, chart/overlay, release-name and namespace
   candidates, last deploy commit.
3. `helm-release-discovery` — confirm release → namespace → selectors →
   **actual pods** and running image tags.

Result: a deployment map (service → repo → release → pods). No log or trace
work before this map exists — reading the wrong namespace is the most common
wasted hour.

### 3. Gather evidence (traces and logs cross-check each other)

- `jaeger-tracing`: search `error=true` / high-duration traces in the window;
  identify the first failing or ballooning span and its pod.
- `kubernetes-logs`: that pod's logs in the same window; `--previous` when
  restarts > 0; events and `describe` for OOM/probe/scheduling causes.
- Cross-correlate: trace IDs from log lines → traces; pod names from span
  process tags → logs. Both directions must agree.

### 4. Hypothesize and confirm

- One hypothesis at a time, stated as "if X is the cause, we should observe
  Y" — then go observe Y.
- Distinguish **fact** (command output, quoted) from **inference**. Label
  them in your notes.
- A recent deploy inside the window (from GitHub evidence) plus errors that
  start at the same minute is confirmation, not coincidence — but still quote
  the failing log line or span.

### 5. Report

```text
## Summary          — one paragraph: what broke, where, since when
## Impact           — affected operations/endpoints, error rate, duration
## Root cause       — the confirmed mechanism, with the decisive evidence quoted
## Evidence         — commands run + key outputs (trace IDs, pod names, SHAs)
## Timeline         — deploy 14:02 → first error trace 14:05 → ...
## Suggested fix    — smallest change that addresses the cause
## Follow-ups       — monitoring gaps, same-class risks elsewhere
```

## Evidence discipline

- Keep a running log of every command and its conclusion; you will need it
  for the report and for handoff.
- Time-align everything; a log line outside the window is a different story.
- Absence of evidence (empty Jaeger search, no events) is a finding — say it
  explicitly instead of skipping it.

## Guardrails

- **Read-only by default.** No restarts, rollbacks, deletions, `helm
  upgrade`, or `kubectl apply` without explicit operator approval. Propose,
  don't mutate.
- Secrets (`TELEPORT_BOT_TOKEN`, `GH_TOKEN`, identity files, env dumps) never
  appear in output or reports.
- If access is missing (bot RBAC, unbound env), report the exact gap and
  stop — do not loop retries.
