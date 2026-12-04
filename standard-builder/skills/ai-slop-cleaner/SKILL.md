---
name: ai-slop-cleaner
description: >-
  Clean AI-generated code slop and structural bloat with a regression-safe,
  deletion-first workflow, fallback-code triage, and optional reviewer-only
  mode. Use when the user says deslop, de-slop, unslop, anti-slop, AI slop,
  humanize code, or code cleaning; when code works but feels noisy, repetitive,
  over-engineered, over-commented, or full of defensive theater; or as a bounded
  post-implementation cleanup pass on changed files before opening a PR.
---

# AI Slop Cleaner & Code Simplifier

Clean AI-generated code slop and structural noise without drifting scope or
changing intended behavior. AI slop is not merely ugly formatting — it is code
that passes a happy-path check while degrading the repository: reimplementing
existing helpers, wrapping one-time calls in speculative abstractions, adding
blanket `try/catch` or fallback shims that mask real bugs, littering functions
with narrating comments, and shipping tautological tests.

**Goal:** the smallest, clearest code that does *exactly* what the original did,
written in the repository's own idioms as a senior engineer would write it.

## When to Use

- The user explicitly says `deslop`, `de-slop`, `unslop`, `anti-slop`, `AI slop`,
  `humanize code`, or asks for `code cleaning` / `slop cleanup`.
- Working code feels bloated, repetitive, over-abstracted, or obviously
  machine-generated.
- A follow-up pass after feature implementation left duplicate helpers, dead
  code, single-use wrapper layers, boundary leaks, fallback shims, or weak
  regression tests.
- Tightening a branch diff (`git diff origin/main...HEAD`) or explicit file list
  before committing or opening a pull request.
- Running a reviewer-only anti-slop audit via `--review` (scan and report
  without editing).

## When Not to Use

- The request is primarily a new feature build, bug fix, or product behavior
  change.
- The user wants a broad architectural redesign rather than incremental,
  behavior-preserving simplification.
- The task is pure formatting or whitespace normalization (use `code-formatting`
  and let the formatter/linter own style).

## Iron Rules & Execution Posture

1. **Behavior is frozen — no silent exceptions.** Same inputs must produce the
   same outputs, side effects, public signatures, error types, and error timing.
   Untested behavior is still behavior that callers may rely on. If removing a
   construct (such as a reachable swallowed exception or public `_v2` alias)
   could alter runtime behavior for any input, **do not silently change it** —
   flag it in the report for maintainer decision.
2. **Lock behavior with regression tests first.** Before editing, run the
   narrowest targeted tests covering the scope. If behavior is untested and
   tests can be added safely, write characterization tests first (see
   `working-with-legacy-code` and `go-testing` / `frontend-testing`) covering
   both the primary path and any preserved compatibility/fail-safe fallback. If
   no runnable test oracle exists, restrict edits to provably dead/no-op
   constructs or switch to `--review` mode, and state the verification gap.
3. **Write a cleanup plan before touching code.** Bound the pass to the
   requested files, branch diff, or session changed-file list. Never silently
   expand a scoped cleanup into a repository-wide refactor. Order work from
   safest deletion to riskier consolidation.
4. **Deletion first, reuse second, new code last (YAGNI ladder).**
   - Prefer deleting dead or redundant code over restructuring it.
   - Search the repository inward before keeping or extracting any helper
     (check `pkg/`, shared utils, stdlib, and RonyKit `x/rkit`, `rony/errs`,
     `x/*` packages). Never keep a local reimplementation of an existing
     workspace helper.
   - Do not introduce new dependencies or single-caller abstractions. Three
     similar lines beat a premature helper.
5. **Clarity over brevity — never overshoot into code golf.** Do not replace
   readable control flow with nested ternaries, dense one-liners, or clever
   tricks just to shave lines. Prefer flat guard clauses and early returns over
   deep nesting.

## Operating Modes

| Mode | Trigger | Behavior |
|------|---------|----------|
| **Standard (Writer)** | Default (`/ai-slop-cleaner <scope>`) | Plan → test-lock → fallback gate → 4 ordered smell passes → verify gates → report. |
| **Review (`--review`)** | `--review` flag or "scan/report only" | Read-only audit. Preserves strict **writer/reviewer separation** — never edits files and never self-approves a writer pass in the same step. Outputs ranked findings (`severity 0–4`, `file:line`, `behavior risk`) and required follow-ups. |
| **Guard (Post-Impl / Diff)** | Pre-PR or post-task handoff on changed files | Scoped strictly to `git diff origin/main...HEAD` (or the session's modified files), while searching the *whole* repo to catch duplicate helpers. |

## Smell Taxonomy & Severity Scale

Score each candidate finding before editing. Detailed patterns, language-specific
signals (Go, TypeScript/React, Python), and before/after examples live in
[references/slop-taxonomy.md](references/slop-taxonomy.md).

**Severity scale:**
- **4 (Critical slop):** Masks failures, corrupts state, leaks across layer boundaries, or introduces security/contract hazards.
- **3 (Clear structural debt):** Duplicated repo helpers, single-implementation abstractions, `_v2` clones, phantom defensive wrappers, or mock-only tests.
- **2 (Noise):** Narrating comments, boilerplate docstrings, dead imports, unused locals, section banners.
- **1 (Present but justified — EXEMPT):** Legitimate boundary validation, documented migration shims, dynamic plugin registries, or benchmarked hot-path copies. **Do not remove Severity 1 items; list them under "Kept Deliberately".**
- **0 (Clean):** No slop detected.

### The 8 Slop Categories

1. **Fallback & Defensive Theater** — Blanket `try/catch` or `_ = err` that
   swallows errors or returns silent fake defaults; null/nil/type-probing chains
   (`hasattr`/`typeof`/`isinstance` ladders) on trusted internal paths; casts to
   `any` or `unsafe` just to silence the type checker; guarding against
   impossible states guaranteed by types or callers. *Rule: validate at trust
   boundaries (HTTP, CLI, DB, external APIs, user input); trust internal
   invariants.*
2. **Duplication & Vanilla Reinvention** *(the signature AI tell)* — Writing a
   new private helper that duplicates an existing function in the repo, stdlib,
   or RonyKit (`x/rkit`, `rony/errs`); `_v2` / `enhanced_` / `new_` parallel
   clones created because the agent hesitated to edit the original; copy-pasted
   handler/service blocks that should share one path.
3. **Needless Abstraction & Speculative Generality** — Interfaces, ABCs,
   factories, or registries with a single implementation; pass-through wrapper
   functions/classes that only delegate with identical arguments; config knobs,
   option structs, or feature flags consulted from a single call site; dead
   "for future extensibility" parameters.
4. **Dead Weight & Implementation Debris** — Unused imports, variables,
   parameters, or unreferenced exports; unreachable branches (`else` after
   return, duplicate conditions); commented-out code; leftover debug logs
   (`console.log`, `fmt.Println`); stale `TODO`s resolved in the same diff;
   backwards-compatibility re-exports or shims with zero consumers across the
   repo.
5. **Boundary & Layer Violations** — Business rules placed in HTTP/RPC transport
   handlers (`api/`), SQL/ORM details leaking into domain or use-case layers
   (`internal/app` importing `sqlc` or transport packages directly), or bypassed
   port interfaces (see `clean-architecture`).
6. **Comment & Prose Noise** — Comments that narrate or restate the next line of
   code; decorative section banners (`// ===== HELPERS =====`); docstrings that
   merely repeat the function name and parameter types; AI marketing adjectives
   (*robust, comprehensive, seamless, flexible*); reviewer-directed notes
   (`// fixed per review`). *Keep only comments that explain non-obvious **why**:
   invariants, subtle constraints, rejected alternatives, or bug workarounds.*
7. **Test Slop** — Tests that assert only that mocks were called rather than
   verifying observable behavior; tautological assertions (`expect(true).toBe(true)`,
   asserting non-nil immediately after construction); assertion roulette with
   unexplained magic numbers; shallow getter/setter tests that inflate coverage
   without testing business rules.
8. **UI & Design Slop** *(when frontend files are in scope)* — Unrequested
   purple/blue (`#3B82F6`) gradients or glow effects; gratuitous box shadows on
   every surface; repetitive eyebrow + title + description + paragraph stacks;
   emoji used as UI icons (`✨ 🚀`); uniform 3- or 4-column card grids where the
   content needs hierarchy; `transition-all` instead of explicit compositor
   properties; tiny unreadable body copy (e.g., 11–12px body text, especially in
   CJK/dense layouts where ≥14px is needed). Pair with `ui-polish` and
   `ux-quality`, and preserve intentional brand or design-system tokens.

## Step-by-Step Cleanup Workflow

```
Task Progress:
- [ ] Step 1: Scope & Behavior Lock (run baseline tests, read neighboring files)
- [ ] Step 2: Fallback Triage & Cleanup Plan (classify fallbacks, rank smells)
- [ ] Step 3: Pass 1 — Dead code & comment noise deletion
- [ ] Step 4: Pass 2 — Duplication & reinvention consolidation
- [ ] Step 5: Pass 3 — Abstraction inlining, naming & boundary/error cleanup
- [ ] Step 6: Pass 4 — Test reinforcement
- [ ] Step 7: Quality Gates & Evidence-Dense Report
```

### Step 1: Protect Current Behavior & Index Context

1. **Bound the scope:**
   - Branch/PR diff: `git diff origin/main...HEAD` (touch only changed files).
   - Explicit file list or module: restrict edits strictly to those paths.
2. **Run the baseline oracle:** Execute the targeted test, typecheck, and lint
   commands for the touched area before making any edit.
3. **Read 2–3 neighboring files & search existing helpers:** Note the repository's
   actual conventions (error wrapping, logging, naming, helper granularity) and
   grep for existing utilities (`pkg/`, `internal/`, `x/rkit`, `utils/`) so you
   can spot reinvented helpers.

### Step 2: Fallback-Like Code Resolution Gate & Cleanup Plan

Before editing, inventory every fallback-like construct in scope (`try/catch`
returning defaults, `if err != nil { return nil }`, `_v2` shims, `try-import`
blocks, `any` casts, `// fallback` or `// workaround` branches) and classify each:

| Classification | Criteria | Action |
|----------------|----------|--------|
| **Masking fallback slop** | Hides failure evidence, bypasses contracts, suppresses validation, swallows errors, silently resets corrupt state, or adds untested workaround paths. | Repair root cause, delete the masking branch, or surface explicit error/log evidence (when safe under Iron Rule 1). |
| **Grounded compatibility / fail-safe fallback** | Narrow at a real external, version, platform, or runtime boundary; documents its rationale; preserves failure evidence; tests both primary and fallback paths. | **Preserve (Severity 1 exempt).** Ensure primary and fallback paths are covered by tests. |
| **Ambiguous / behavior-changing fallback** | Removing or tightening the fallback would change observable error types, return values, or public contracts callers may depend on. | Lock current behavior with a test and **escalate/flag in the report** rather than silently mutating behavior. |

Write a concise cleanup plan listing the target files, fallback classifications,
and the specific smells to remove, ordered from safest deletion to consolidation.
In `--review` mode, stop after producing the full audit and verdict.

### Step 3–6: Run One Smell-Focused Pass at a Time

Execute the four passes sequentially. **Re-run targeted tests/typecheck after
each pass**; if a check turns red, revert that edit immediately rather than
"fixing forward" into unrelated code.

- **Pass 1: Dead code & comment noise deletion**
  - Remove unused imports, dead locals/helpers (grep repo-wide including scripts
    and templates first), unreachable branches, commented-out blocks, debug
    prints, narrating comments, and decorative banners.
- **Pass 2: Duplication & reinvention consolidation**
  - Replace hand-rolled utilities with existing repo helpers, stdlib functions,
    or RonyKit `x/rkit` helpers (`ronyup lint` / `check_rkit_usage`).
  - Collapse `_v2` / `new_` clones and copy-pasted branches into a single
    authoritative implementation.
- **Pass 3: Abstraction inlining, naming & boundary/error cleanup**
  - Inline single-use wrappers, premature interfaces, and one-caller config
    indirection.
  - Flatten deep conditional nesting with early-return guard clauses.
  - Remove internal paranoid nil/type checks that duplicate boundary guarantees;
    replace `any` bypasses with concrete types.
  - Fix internal symbol names (`processData`, `handleStuff`, `enhancedFoo`) to
    match domain vocabulary (never rename exported/public API symbols without
    explicit request).
- **Pass 4: Test reinforcement**
  - Replace tautological assertions and over-mocked scaffolding tests with clear,
    table-driven or behavior-focused assertions. Ensure all preserved paths stay
    locked.

### Step 7: Run Quality Gates & Emit Evidence Report

1. Run the full verification suite for the touched area:
   - **Go / RonyKit backend:** `gofmt`, `go test ./...`, `golangci-lint run`,
     `ronyup lint` (`make verify` / `make lint` when applicable).
   - **Frontend (TypeScript/React):** `pnpm typecheck`, `pnpm lint`, `pnpm test`
     (`make -C frontend verify` when applicable).
   - **Self-audit question:** Re-read `git diff` and ask: *"Would a senior
     engineer reading this file from scratch still spot an AI tell, or did any
     simplification make the code harder to read?"* Fix any remaining tell or
     over-compressed line.
2. Close with the structured **AI Slop Cleanup Report**:

```markdown
## AI Slop Cleanup Report
- **Scope:** [files / branch diff]
- **Mode:** [Standard | Review (`--review`) | Guard]
- **Behavior Lock:** [baseline & regression test commands run before/after]
- **Fallback Triage:**
  - [file:line] -> [Masking slop | Grounded fail-safe | Escalated] -> [action taken or rationale]
- **Simplifications by Pass:**
  - Pass 1 (Dead weight & comments): [summary + lines removed]
  - Pass 2 (Duplication & reuse): [helpers consolidated / replaced with repo or rkit utils]
  - Pass 3 (Abstractions, naming & boundaries): [wrappers inlined, guard clauses, type fixes]
  - Pass 4 (Tests): [test improvements or coverage locks added]
- **Quality Gates:** [Tests / Lint / Typecheck / Static checks — PASS/FAIL with command output]
- **Kept Deliberately (Severity 1 Exemptions):** [load-bearing boundary checks, grounded fallbacks, or intentional patterns left untouched and why]
- **Flagged / Remaining Risks:** [behavior-changing candidates or architectural items left for maintainer decision]
```

## Additional Resources

- Detailed 8-category slop taxonomy, fallback matrix, and before/after code
  examples (Go, TypeScript, Python): [references/slop-taxonomy.md](references/slop-taxonomy.md)
- Companion skills in `standard-builder`:
  - `refactoring-patterns` — catalog-based structural refactorings (Extract/Inline, Move, Guard Clauses).
  - `working-with-legacy-code` — characterization tests and seams when test coverage is missing.
  - `clean-architecture` — layer boundaries (`handler` → `app` → `repo.Port`).
  - `code-review` — full PR correctness, security, and design review.
  - `code-formatting` — language formatters and linters.

## Attribution

Synthesized from [`Yeachan-Heo/oh-my-claudecode`](https://github.com/Yeachan-Heo/oh-my-claudecode)
and [`Yeachan-Heo/oh-my-codex`](https://github.com/Yeachan-Heo/oh-my-codex)
(`ai-slop-cleaner`, `minimal-code-discipline`, `code-simplifier`),
[`LeonardNJU/code-humanizer`](https://github.com/LeonardNJU/code-humanizer),
[`1Mangesh1/deslop`](https://github.com/1Mangesh1/deslop), and
[`golovatskygroup/deai-code`](https://github.com/golovatskygroup/deai-code) (MIT).
