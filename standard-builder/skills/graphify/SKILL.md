---
name: graphify
description: >-
  Query a repository's code graph with the graphify CLI (installed by
  standard-builder): find where a symbol is used, what a change affects, and
  how two parts connect, without reading whole files. Use when the repository
  has graphify-out/graph.json, or before a change that touches code you have
  not mapped yet.
---

# Code graph (graphify)

`setup/install-graphify.sh` installs `graphify` 0.9.102 on `PATH`. It reads a
code graph from `graphify-out/graph.json` at the repository root. The graph
holds files and symbols as nodes, and calls, imports, and containment as
edges. Each node and edge cites its source file and line.

## When to use it

- The repository already has `graphify-out/graph.json`: query it before you
  open many files.
- You must find callers, the blast radius of a change, or the path between
  two components.
- Not for exact text search. Use `rg` for strings and `sg`/`ast-grep` for
  syntax patterns.

## Build or refresh the graph

```bash
graphify update .   # AST extraction only: no LLM, no API key, no network
```

- Run `update` after you change code, so later queries see the change.
- `update` refuses to write a graph with fewer nodes than before. Add
  `--force` only after a refactor that deleted code on purpose.
- Do not run `graphify extract`, `label`, or `cluster-only` with an LLM
  backend unless the user asks. Those commands send code to an external model
  and cost money.
- Do not commit `graphify-out/` unless the repository already tracks it.

## Query

```bash
graphify query "how is the session token validated" --budget 2000
graphify explain "SessionStore"          # a node and its 20 closest links
graphify path "HTTPHandler" "SessionStore"
graphify affected "parseToken" --depth 2 # what calls or uses parseToken
graphify god-nodes --top 10              # the most connected hubs
```

- `query` starts from the question's keywords. Use `--seed <node>` to start
  from a known node, and `--depth 1-6` (default 2) to widen the search.
- Exit codes for `query`, `path`, and `explain`: `0` answer, `3` ambiguous name
  (the candidates are listed: choose one and ask again), `4` no node matches.
- Every result line cites `src=<file> loc=L<line>` or `at=<file>:L<line>`.
  Open that location before you change code. The graph can be stale.

## Rules

- Treat the graph as a map, not the truth. Confirm each claim in the source
  file before you act on it or report it.
- If `graphify` is not on `PATH`, say so and fall back to `rg` and `sg`.
