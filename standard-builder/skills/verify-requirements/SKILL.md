---
name: verify-requirements
description: >-
  Verify that an SRS (IEEE 830 / 29148) or PRD covers the stated intent:
  scope, actors, functional and non-functional requirements, acceptance
  criteria, and open questions. Use after writing or reviewing a requirements
  document, before an SDD, or when a formula check asks whether the
  spec is complete.
---

# Verify requirements against intent

Use this after a draft SRS/PRD exists on disk. Read the **intent** (formula
vars, user request, parent task) and the **document file** — not a chat
summary. Do not approve the document (`status` stays `draft` unless the
human already set `approved`).

## Inputs

- Intent: what the requester asked for, including constraints they stated
- Document path: `docs/design/<slug>-srs.md` or `…-prd.md`

If the file is missing or empty, **fail**.

## Checklist

Walk every item. A miss on a Must item is a fail.

### Intent coverage

- [ ] Every capability in the intent appears as an FR (or an explicit out-of-scope)
- [ ] Stated constraints appear as NFRs or design constraints
- [ ] Actors / user classes match who will use or operate the change
- [ ] Success is testable (acceptance criteria, not “should work”)
- [ ] No silent scope expansion beyond the intent (flag extras as Should/Could or out of scope)

### IEEE 830 / PRD completeness

- [ ] Purpose, in-scope, and **out-of-scope** are written
- [ ] Definitions for project-specific terms
- [ ] FRs are numbered, prioritized, and have acceptance criteria
- [ ] External interfaces / API operations listed when the change has a contract
- [ ] Data and inter-service needs listed when relevant
- [ ] NFRs: at least security + reliability/idempotency; add performance and
      observability when the intent implies them
- [ ] Open questions are explicit (no hidden TBDs in FR text)
- [ ] Frontmatter present: `feature`, `document`, `status: draft` (or already
      `approved` by a human)

### Quality

- [ ] No placeholder prose (“TBD” inside a Must FR)
- [ ] Requirements are implementation-free (what, not how) — design belongs in the SDD
- [ ] Conflicts and duplicates resolved or called out

## Result

End with a verdict the formula gate can parse:

```json
{"pass": true, "path": "docs/design/<slug>-srs.md", "gaps": []}
```

or

```json
{"pass": false, "path": "docs/design/<slug>-srs.md", "gaps": ["FR missing for …", "NFR-002 has no acceptance"]}
```

If this skill runs **inside the write-srs step**, fix the document and only
then emit `{"pass": true}`. If it runs as a separate check and you cannot
edit, emit `{"pass": false}` with gaps.
