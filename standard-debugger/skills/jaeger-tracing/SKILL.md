---
name: jaeger-tracing
description: >-
  Query Jaeger's HTTP API for services, operations, and traces; analyze spans
  to locate errors and latency. Use when you have a trace ID from logs, or
  need to find slow/failing requests for a service during an incident window.
---

# Jaeger Tracing

Jaeger's Query API is plain HTTP+JSON — `curl` + `jq` are the whole
toolchain. All responses wrap payloads in a top-level `data` array/object.

## Reach the API

Resolve the base URL in this order:

1. `JAEGER_URL` env var, if set (direct reachability).
2. Teleport app access (`teleport-access`):
   `$TSH apps ls` → `$TSH apps login jaeger` →
   `$TSH proxy app jaeger --port 16686 &` → `JAEGER_URL=http://127.0.0.1:16686`.
3. In-cluster: `kubectl -n <obs-ns> port-forward svc/jaeger-query 16686 &`.

Verify before querying:

```bash
curl -fsS "$JAEGER_URL/api/services" | jq -r '.data[]'
```

## The API surface you need

```bash
# Operations a service participates in
curl -fsS "$JAEGER_URL/api/services/<service>/operations" | jq -r '.data[].name // .data[]'

# Search traces (times are MICROseconds since epoch; tags are URL-encoded JSON)
START=$(( ( $(date +%s) - 3600 ) * 1000000 ))   # last hour
END=$(( $(date +%s) * 1000000 ))
curl -fsS -G "$JAEGER_URL/api/traces" \
  --data-urlencode "service=<service>" \
  --data-urlencode "operation=<operation>" \
  --data-urlencode "start=$START" --data-urlencode "end=$END" \
  --data-urlencode "minDuration=200ms" \
  --data-urlencode 'tags={"error":"true"}' \
  --data-urlencode "limit=20" | jq '.data | length'

# One full trace by ID (from logs, response headers, or the search above)
curl -fsS "$JAEGER_URL/api/traces/<traceID>" > trace.json
```

## Read a trace

```bash
# Span table: service, operation, duration, error flag
jq -r '.data[0].spans[]
  | [.processID, .operationName, (.duration/1000|tostring)+"ms",
     ([.tags[]? | select(.key=="error" and .value==true)] | length)] | @tsv' trace.json

# Map processID → service/pod (process tags hold hostname, k8s pod, ip)
jq '.data[0].processes | to_entries[]
  | {pid: .key, service: .value.serviceName,
     host: ([.value.tags[]? | select(.key=="hostname" or .key=="k8s.pod.name" or .key=="pod")][0].value)}' trace.json

# The failing span's logs (stack traces, error messages live here)
jq '.data[0].spans[]
  | select([.tags[]? | select(.key=="error" and .value==true)] | length > 0)
  | {op: .operationName, logs: [.logs[]?.fields[]? | {(.key): .value}] | add}' trace.json
```

What to look for:

- **Error tags**: `error=true`, `http.status_code>=500`, `grpc.code!=0`,
  `otel.status_code=ERROR`.
- **Latency**: sort spans by duration; a leaf span (DB, HTTP client) that
  dominates the wall time is the bottleneck, not the root span that reports it.
- **Broken ancestry**: `references` with `CHILD_OF` show the call tree; a
  missing downstream span where one is expected = the call never happened or
  the next service dropped it.
- **Pod identity**: process tags name the exact pod/host — feed it to
  `kubernetes-logs` for that pod's logs in the same window.

## Investigation loop

1. From the incident: service name + time window (+ optional operation).
2. Search traces with `error=true` and/or `minDuration`; collect 3–5 trace IDs.
3. Fetch each trace; build the span table; find the first span that errors or
   balloons.
4. Extract pod/host from that span's process tags → read those pod logs.
5. Extract `trace_id` fields from error log lines → fetch those traces too.
   Both directions must corroborate before you name a root cause.

## Gotchas

- Times are **microseconds**, not ms — a wrong unit returns empty results.
- `tags` must be URL-encoded JSON (`--data-urlencode` handles it).
- Truncation: Jaeger downsamples; an empty search does not prove no errors —
  widen the window and drop filters before concluding.
- Jaeger itself has no auth; whoever controls network/Teleport access
  controls the data. Do not paste trace payloads containing PII into tickets.
