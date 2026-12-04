---
name: ieee-830-srs
description: >-
  Write a Software Requirements Specification (IEEE 830 / ISO/IEC/IEEE 29148)
  or a Product Requirements Document when the work is product-facing rather
  than a software module. Use when drafting docs/design/<slug>-srs.md, a PRD,
  or any requirements doc before design or implementation.
---

# IEEE 830 / PRD requirements

Write the requirements document **before** any SDD, scaffold, or code.
Leave `status: draft`. Never set `status: approved` yourself.

## Choose the document

| Intent | Write | Path |
|--------|--------|------|
| Software / system feature (APIs, data, services) | IEEE 830-style **SRS** | `docs/design/<slug>-srs.md` |
| Product / UX / go-to-market without a service module | **PRD**, then an SRS only if the workspace still requires one for scaffold | `docs/design/<slug>-prd.md` (and SRS if required) |

`<slug>` is the feature directory name (kebab-case), not a Go `*mod` suffix.
If the workspace already has an approved SRS/PRD for this slug, update it
instead of creating a second file.

Prefer SRS when the next step is an IEEE 1016 SDD or RonyKIT `scaffold_feature`.

## Skills and tools

1. Read this skill fully before writing.
2. If `ronykit` MCP is available, also read
   `knowledge://ronyup/architecture/design-documents` and
   `knowledge://ronyup/architecture/srs-template`.
3. After the draft, run **`verify-requirements`** against the stated intent.
   Fix gaps before ending the turn.

## Ask only when blocked

Infer from the workspace (code, existing docs, similar features) first.

Ask a clarifying question **only** when a Must-level requirement cannot be
written without guessing (actor, success criterion, constraint, or out-of-scope
boundary). In a formula step, call `nested_request_user_input` and stop — do
not put the question only in prose. Otherwise write the draft and list residual
open questions in the appendix.

## Frontmatter (required)

```yaml
---
feature: <slug>
document: SRS   # or PRD
status: draft
parents: []     # existing design-doc slugs this extends, if any
---
```

## SRS outline (IEEE 830 / 29148)

Match this structure. Number every functional requirement (`FR-001`…) and
every non-functional requirement (`NFR-001`…). Each FR has **priority**
(Must / Should / Could) and **testable acceptance criteria**.

1. **Introduction** — purpose, scope (in / out), definitions, references, overview
2. **Overall description** — product perspective, functions, user classes,
   operating environment, constraints, assumptions
3. **Specific requirements**
   - Functional requirements (table: ID, requirement, priority, acceptance)
   - External interfaces / API operations (name, method + route, auth, summary)
   - Data / persistence
   - Inter-service dependencies
   - Non-functional: performance, security, reliability/idempotency, observability
4. **Appendices** — open questions, future work, revision history

For RonyKIT services, also name API operations, persistence needs, stubbed
neighbors, and requested characteristics (postgres, cache, workflow, i18n, …).

## PRD outline (when not an SRS)

- Problem and audience
- Goals / non-goals
- User stories or jobs-to-be-done with acceptance
- UX / surface constraints
- Success metrics
- Open questions
- Same frontmatter rules (`document: PRD`, `status: draft`)

## Hard rules

- Do not implement, scaffold, or write an SDD in this step.
- Do not invent Must-level requirements. Mark unknowns as open questions.
- Write files on disk. End with the absolute or repo-relative path and a
  one-paragraph coverage summary.
