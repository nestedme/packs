---
name: code-refactoring
description: >-
  Surgical, behavior-preserving refactoring: diagnose code smells, plan a
  multi-file refactor before touching code, execute it in small verified
  phases, and roll back safely. Use when asked to clean up, restructure, or
  refactor existing Go/TypeScript code across more than one file. Pair with
  refactoring-patterns for the transformation catalog, working-with-legacy-code
  when tests are missing, and go-testing for the safety net.
license: MIT
metadata:
  author: github/awesome-copilot (refactor, refactor-plan), adapted
  version: "1.0.0"
---

# Code Refactoring

Improve the internal structure of existing code **without changing observable
behavior**. Refactoring is gradual evolution, not revolution — never a rewrite
in disguise.

## When to Use

- Code is hard to understand or maintain; adding features is difficult due to structure.
- Functions, methods, or types are too large; code smells need addressing.
- A refactor will span multiple files and needs a safe sequence.
- User asks: "clean up this code", "refactor this", "improve this structure".

For single-file, well-tested cleanups you may skip the written plan and follow
the Safe Refactoring Process directly. For anything multi-file or risky, plan
first (below).

## Golden Rules

1. **Behavior is preserved** — you change how the code is organized, never what it does.
2. **Small steps** — one tiny transformation, verify, commit, repeat.
3. **Tests are the safety net** — without tests you are not refactoring, you are
   editing. No tests? Run `working-with-legacy-code` first to build a harness
   (seams, characterization tests).
4. **One thing at a time** — never mix refactoring with feature or behavior changes.
5. **Version control is your friend** — commit (or stash a clean checkpoint)
   before starting and after every green state.

## When NOT to Refactor

- Code that works, is stable, and will not change again ("if it ain't broke…").
- Critical production paths with no tests — add tests first.
- Under a tight deadline where only a behavior fix is required.
- "Just because" — every refactor needs a concrete purpose you can state.

---

## Multi-File Refactor Planning Protocol

For any refactor touching more than one file: **investigate first, write the
plan, then stop and wait for confirmation before editing code.**

1. Do not edit files while preparing the plan.
2. Search the codebase: read enough implementation, tests, configuration, and
   docs to make the plan specific to this repository — not generic advice.
3. Identify affected files, ownership boundaries (package, feature module,
   bounded context), dependencies, and likely hidden coupling (shared types,
   reflection, DI wiring, generated code, serialization contracts).
4. Plan changes in a safe sequence — **contracts and types first, then
   implementations, then callers, then tests, then cleanup.**
5. Include verification steps between phases and a final validation command
   (`go build ./... && go test ./...`, `pnpm lint && pnpm test`, etc.).
6. Include rollback or recovery steps for the riskiest phases.
7. Output the plan in the format below.
8. Stop after the plan and ask for confirmation. If the user already asked you
   to implement, still produce the plan first and wait, unless they explicitly
   said to continue without review.

If the request is too ambiguous to plan safely, ask concise clarifying
questions instead of editing files.

### Plan Output Format

```markdown
## Refactor Plan: [title]

### Current State
[Brief description of how things work now]

### Target State
[Brief description of how things will work after]

### Affected Files
| File | Change Type | Dependencies |
|------|-------------|--------------|
| path | modify/create/delete | blocks X, blocked by Y |

### Execution Plan

#### Phase 1: Types and Interfaces
- [ ] Step 1.1: [action] in `file.go`
- [ ] Verify: [how to check it worked]

#### Phase 2: Implementation
- [ ] Step 2.1: [action] in `file.go`
- [ ] Verify: [how to check]

#### Phase 3: Tests
- [ ] Step 3.1: Update tests in `file_test.go`
- [ ] Verify: Run `go test ./...`

#### Phase 4: Cleanup
- [ ] Remove deprecated code
- [ ] Update documentation

### Rollback Plan
If something fails:
1. [Step to undo]
2. [Step to undo]

### Risks
- [Potential issue and mitigation]
```

After presenting the plan, ask: **"Shall I proceed with Phase 1?"**

---

## Safe Refactoring Process

Whether planned or small, execute in this loop:

```
1. PREPARE   Tests exist (write them if missing) → commit current state → feature branch
2. IDENTIFY  The smell, what the code actually does, the intended end state
3. REFACTOR  One small transformation → run tests → commit if green → repeat
4. VERIFY    All tests pass → manual check if needed → performance not regressed
5. CLEAN UP  Update comments and docs → final commit
```

Never let the working tree sit red for more than one step. If a step breaks
tests you cannot fix quickly, revert it and take a smaller step.

---

## Code Smells and Fixes

For the full transformation catalog (mechanics of each refactoring operation),
use `refactoring-patterns`. The most common smells and their direction of
travel:

| Smell | Direction of fix |
|---|---|
| Long method/function | Extract function; each does one thing (< ~50 lines) |
| Duplicated code | Extract the common logic; single source of truth |
| Large class/module ("god object") | Split by responsibility; one reason to change |
| Long parameter list | Introduce parameter object / options struct |
| Feature envy | Move logic to the type that owns the data |
| Primitive obsession | Domain types / value objects (`Email`, `PhoneNumber`, `Money`) |
| Magic numbers/strings | Named constants / enums at package scope |
| Nested conditionals ("arrow code") | Guard clauses / early returns; table-driven dispatch |
| Dead code | Delete it — git history keeps it |
| Inappropriate intimacy | Ask, don't tell; expose intent-revealing methods |
| Switch on type | Replace conditional with polymorphism (Go: interface + registry/strategy) |

### Nested conditionals → guard clauses

```go
// BAD: arrow code
func process(o *Order) error {
	if o != nil {
		if o.User != nil {
			if o.User.IsActive {
				if o.Total > 0 {
					return processOrder(o)
				} else {
					return errs.InvalidArgument("total")
				}
			} else {
				return errs.PermissionDenied("inactive user")
			}
		} else {
			return errs.InvalidArgument("user")
		}
	}
	return errs.InvalidArgument("order")
}

// GOOD: guard clauses
func process(o *Order) error {
	if o == nil {
		return errs.InvalidArgument("order")
	}
	if o.User == nil {
		return errs.InvalidArgument("user")
	}
	if !o.User.IsActive {
		return errs.PermissionDenied("inactive user")
	}
	if o.Total <= 0 {
		return errs.InvalidArgument("total")
	}
	return processOrder(o)
}
```

### Switch on type → polymorphism

```go
// BAD: grows one branch per shipping method, forever
func calculateShipping(o *Order, method string) float64 {
	switch method {
	case "standard":
		if o.Total > 50 {
			return 0
		}
		return 5.99
	case "express":
		if o.Total > 100 {
			return 9.99
		}
		return 14.99
	default:
		return 29.99
	}
}

// GOOD: strategy — each method is a small type; adding one means adding a type
type ShippingStrategy interface {
	Calculate(o *Order) float64
}

type StandardShipping struct{}

func (StandardShipping) Calculate(o *Order) float64 {
	if o.Total > 50 {
		return 0
	}
	return 5.99
}

// ... ExpressShipping, OvernightShipping

func calculateShipping(o *Order, s ShippingStrategy) float64 {
	return s.Calculate(o)
}
```

---

## Design Patterns as Refactoring Targets

Reach for a named pattern only when the smell is real and recurring:

- **Strategy** — a switch/branch set that keeps growing by variant. In Go:
  an interface with a registry or constructor map; keep wiring at the edge
  (composition root), not deep in app logic.
- **Chain of responsibility** — a growing list of sequential validations;
  in Go prefer a simple ordered `[]Validator` slice over deep inheritance.
- **Null object** — pervasive nil checks for a default case; provide a safe
  no-op implementation (Go: zero-value struct that satisfies the interface).

Keep modules deep, not shallow: hide the mechanics behind a small, expressive
API rather than wrapping every call in a pass-through abstraction.

---

## Refactoring Checklist

**Code quality**
- [ ] Functions are small and do one thing; names reveal intent
- [ ] No duplicated logic; no magic numbers/strings; dead code removed
- [ ] No new lint or vet warnings

**Structure**
- [ ] Related code is together; clear package/module boundaries
- [ ] Dependencies flow in one direction; no new import cycles

**Type safety**
- [ ] Public APIs fully typed; no unjustified `any`/untyped escapes
- [ ] Zero values and nil handling made explicit

**Verification**
- [ ] Refactored code is covered; edge cases still covered
- [ ] All tests pass; final validation command run green
- [ ] Behavior diff reviewed: no observable change leaked in

---

## Common Refactoring Operations

Extract Method/Function · Extract Type/Class · Extract Interface · Inline
Method · Pull Up / Push Down Method · Rename (method, variable, type) ·
Introduce Parameter Object · Replace Conditional with Polymorphism · Replace
Magic Number with Constant · Decompose Conditional · Consolidate Conditional ·
Replace Nested Conditional with Guard Clauses · Introduce Null Object ·
Replace Type Code with Enum/Value Type · Replace Inheritance with Delegation
(Go: embed interfaces, not structs you don't control).
