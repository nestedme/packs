---
name: ieee-1016-sdd
description: >-
  Write a Software Design Description (IEEE 1016-2009) from an existing SRS
  or PRD. Use when drafting docs/design/<slug>-sdd.md, designing module
  layout, API contracts, domain model, or persistence before implementation.
---

# IEEE 1016 Software Design Description

Write the SDD **from the SRS/PRD on disk**. Do not invent requirements here —
change the SRS first if the design needs new Must behavior.

Leave `status: draft`. Never set `status: approved` yourself.

IEEE 1016-2009 is the SDD standard (viewpoint + view). ISO/IEC/IEEE 42010
applies when you need extra architecture viewpoints.

## Preconditions

1. Read **`ieee-830-srs`** only if you must interpret the SRS structure.
2. Open the SRS/PRD **file** (path from the prior step or
   `docs/design/<slug>-srs.md`). If it is missing, stop and fail.
3. If `ronykit` MCP is available, read
   `knowledge://ronyup/architecture/design-documents` and
   `knowledge://ronyup/architecture/sdd-template`.
4. Do not implement, scaffold, or write application code.

## Frontmatter (required)

```yaml
---
feature: <slug>
document: SDD
status: draft
parents:
  - <slug>-srs
---
```

Document control must cite the SRS path and version.

## SDD outline (IEEE 1016 viewpoints)

1. **Design overview** — purpose, scope, constraints; SRS reference
2. **Architecture** — module tree, context diagram (mermaid OK),
   **requirement traceability** (every FR/NFR → design element + path)
3. **Interface / API view** — operations, routes, input/output fields, errors
4. **Logical / domain view** — entities, value objects, invariants, domain errors
5. **Application view** — use-cases / `App` methods mapped to FRs
6. **Information / persistence view** — ports, tables, queries, migrations
7. **Deployment / configuration view** — settings keys, runtime deps
8. **Testing design** — app unit tests, repo `x/testkit` integration, fx graph
9. **Open issues and revision history**

For RonyKIT features, map views onto
`api/`, `internal/app/`, `internal/domain/`, `internal/repo/`, `internal/settings/`.
Use RonyKIT packages (`x/rkit`, `rony/errs`, `flow`, …) — do not design
forbidden substitutes.

## Traceability (required)

| SRS ID | Design element | Location |
|--------|----------------|----------|
| FR-001 | … | `internal/app/…` |

Every Must FR and every NFR must appear. Untraced Must FRs mean the SDD is
incomplete.

## Hard rules

- Design the system that satisfies the SRS — no extra product scope.
- If the SRS is ambiguous, list an open issue; do not guess a Must design.
- Write the file on disk. End with the repo-relative path and a short
  traceability summary (FR count covered / total).
