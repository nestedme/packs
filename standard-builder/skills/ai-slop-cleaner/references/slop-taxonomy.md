# AI Slop Taxonomy & Before/After Reference

Two tests govern every pattern in this reference:

1. **The Senior-Engineer Test (Detection):** *Would an experienced engineer,
   writing this file from scratch with full knowledge of this repository, have
   written this line?* If no, it is a candidate slop finding.
2. **The Behavior-Freeze Test (Safety):** *Does removing or rewriting this line
   change observable behavior (outputs, side effects, error types/timing, public
   contracts) or obscure non-obvious intent?* If yes, keep it and either mark it
   **Severity 1 (Exempt)** or **Flag for Maintainer**.

---

## 1. Fallback & Defensive Theater

Coding agents hedge against uncertainty by wrapping internal calls in blanket
`try/catch` blocks, probing types dynamically, and returning silent fallback
defaults. This turns loud, debuggable failures into silent data corruption.

### The Boundary vs. Internal Rule

- **At trust boundaries** (HTTP/RPC handlers, CLI args, env/config loading, file
  I/O, database/network calls, third-party webhooks): validate inputs strictly,
  handle expected failure modes, and return structured errors.
- **Inside the trust boundary** (domain methods, internal helpers, typed
  use-case functions): trust the type system and upstream invariants. Do not
  re-validate non-nullable parameters or catch exceptions that cannot occur.

### Fallback Classification Matrix

| Pattern | Classification | Why / What to Do |
|---------|----------------|------------------|
| `catch (e) { return []; }` or `if err != nil { return DefaultVal, nil }` on a DB/API read | **Masking fallback slop** (or **Escalate** if callers rely on it) | Converts an operational outage into "empty data." Flag if changing error semantics affects callers; otherwise propagate the error. |
| Corrupt state parse failure silently resets state to `{}` | **Masking fallback slop** | Destroys failure evidence and state history. Quarantine or surface a warning/error. |
| `try { import fast_lib } catch { import std_lib }` with no optional-dep declaration or fallback test | **Masking fallback slop** | Leaves two paths where only one is ever tested. Use the declared dependency directly. |
| Graceful degradation when an optional external tool (e.g., `tmux`, `graphify`, cache) is absent, with debug logging and tests for both paths | **Grounded fail-safe fallback (Severity 1 — Exempt)** | Legitimate runtime boundary resilience. Keep and ensure both primary and fallback paths have test coverage. |
| Env/config variable precedence falling back to a documented default constant | **Grounded fail-safe fallback (Severity 1 — Exempt)** | Standard configuration contract. Keep untouched. |

### Example: Defensive Probing & Error Theater (TypeScript)

```typescript
// BEFORE (AI Slop — probing types the compiler already knows + nested try/catch theater)
export async function getUserDisplayName(user: User | null | undefined): Promise<string> {
  try {
    if (!user || typeof user !== "object") {
      return "Anonymous";
    }
    const rawName = "name" in user && typeof user.name === "string" ? user.name : "";
    try {
      const trimmed = rawName.trim();
      return trimmed.length > 0 ? trimmed : "Anonymous";
    } catch (trimErr) {
      console.error("Failed to trim user name:", trimErr);
      return "Anonymous";
    }
  } catch (err) {
    console.error("Unexpected error in getUserDisplayName:", err);
    return "Anonymous";
  }
}

// AFTER (Clean — typed input, direct logic, zero theater)
export function getUserDisplayName(user: User): string {
  return user.name.trim() || "Anonymous";
}
```

### Example: `any` Cast Bypasses (TypeScript)

```typescript
// BEFORE (AI Slop — casting to any to silence a missing property instead of using the real type)
const tenantId = (req as any).context?.tenant?.id ?? (req as any).tenantId ?? "";

// AFTER (Clean — use the actual typed request contract)
const tenantId = req.auth.tenantId;
```

---

## 2. Duplication & Vanilla Reinvention

Coding agents write from the prompt outward rather than from the repository
inward. They frequently reimplement helpers that already exist a few files away
or in standard/workspace libraries.

### Signals to Scan For

1. **Reinvented workspace or stdlib helpers:**
   - **In RonyKit / Go workspaces:** hand-rolled slice contains/map/filter loops,
     default-value `if val == "" { val = def }`, `strconv.Itoa` / `slices.Contains`
     / `cmp.Or`, custom `must`/`deref`/`coalesce`, or raw `json.Marshal` casts
     where `x/rkit` already provides `rkit.Contains`, `rkit.Or`, `rkit.ToStr`,
     `rkit.Map`, `rkit.ByteToStr`, etc. (Run `ronyup lint` / `check_rkit_usage`.)
   - **In general Go / TS / Python:** bespoke URL parsing, manual retry loops,
     hand-rolled date parsing, or deep-clone via `JSON.parse(JSON.stringify(x))`
     instead of `structuredClone(x)`.
2. **`_v2` / `enhanced_` / `new_` clones:**
   - `processOrder` and `processOrderV2` both alive because the agent feared
     editing the original function. Merge into one authoritative function unless
     a documented external migration requires both.
3. **Refactoring avoidance (copy-pasted blocks):**
   - Three or more near-identical handlers or test setups pasted with one field
     changed instead of extracting a shared table or helper.

### Example: Reinventing Workspace Helpers (Go / RonyKit)

```go
// BEFORE (AI Slop — hand-rolling slice filter, coalesce, and string conversion)
func formatActiveIDs(items []Item, fallbackLabel string) []string {
	label := fallbackLabel
	if label == "" {
		label = "default"
	}
	var out []string
	for _, item := range items {
		if item.Active {
			out = append(out, fmt.Sprintf("%s:%d", label, item.ID))
		}
	}
	return out
}

// AFTER (Clean — idiomatic RonyKit / Go using x/rkit)
func formatActiveIDs(items []Item, fallbackLabel string) []string {
	label := rkit.Or(fallbackLabel, "default")
	var out []string
	for _, item := range items {
		if item.Active {
			out = append(out, label+":"+rkit.IntToStr(item.ID))
		}
	}
	return out
}
```

---

## 3. Needless Abstraction & Speculative Generality

LLMs over-apply textbook design patterns (Strategy, Factory, Registry, Manager)
to simple, single-caller operations.

### Signals to Scan For

- **Single-implementation interfaces / ABCs:** An interface or abstract base
  class with exactly one concrete implementation and one production caller (note:
  repository port interfaces at genuine architectural boundaries like RonyKit's
  `internal/repo/port.go` are **Severity 1 — Exempt** because they invert
  persistence dependencies and enable unit testing).
- **Pass-through wrappers:** Functions or methods whose entire body is a single
  call to another function with the same arguments.
- **Speculative config / option sprawl:** Option structs, boolean flags, or
  callback hooks consulted from a single call site that always passes the same
  value.
- **Premature extraction:** Splitting a 6-line operation into three 2-line
  private functions that are each called once and force the reader to jump
  around the file.

### Example: Textbook Over-Engineering vs. Direct Code (Go)

```go
// BEFORE (AI Slop — Strategy + Factory + Manager for a single validation rule)
type EmailValidationStrategy interface {
	Validate(email string) error
}

type RegexEmailValidator struct{}

func (v *RegexEmailValidator) Validate(email string) error {
	if !strings.Contains(email, "@") {
		return ErrInvalidEmail
	}
	return nil
}

type ValidatorFactory struct{}

func (f *ValidatorFactory) CreateEmailValidator() EmailValidationStrategy {
	return &RegexEmailValidator{}
}

// AFTER (Clean — one direct function)
func validateEmail(email string) error {
	if !strings.Contains(email, "@") {
		return ErrInvalidEmail
	}
	return nil
}
```

---

## 4. Dead Weight & Implementation Debris

### Signals to Scan For

- Unused imports, unreferenced local variables, or unread struct fields.
- Unreachable branches (`else` after `return`, duplicate `case` conditions,
  checks on a boolean that was already narrowed).
- Commented-out code blocks or `// old implementation` leftovers (Git history
  preserves old code; delete it).
- Leftover debugging artifacts (`console.log("HERE")`, `fmt.Printf("debug: %+v")`).
- Stale `// TODO:` comments describing work that was already completed in the
  same function.
- **Compat slop:** Re-export aliases (`export { Foo as LegacyFoo }`), unused
  deprecated wrappers, or `_unusedParam` shims added "for backwards
  compatibility" on brand-new or internal-only code. *Always grep the entire
  repository (including templates, configs, and scripts) to confirm zero
  consumers before deleting.*

---

## 5. Boundary & Layer Violations

### Signals to Scan For

- Transport concerns (HTTP status codes, raw headers, framework contexts) leaking
  into domain or application use-case layers.
- Persistence details (raw SQL queries, `sqlc` generated types, ORM models)
  imported directly into `internal/app` or UI components instead of staying
  behind repository ports.
- Circular dependencies or sideways imports between sibling feature modules
  instead of using generated client stubs.

---

## 6. Comment & Prose Noise

90–100% of unreviewed AI code contains inline comments that narrate *what* the
next line does rather than *why* a non-obvious decision was made.

### Delete Immediately

- **Narrating comments:** `// Initialize slice`, `// Loop over users`,
  `// Return the result`.
- **Signature-echo docstrings:** Doc comments that repeat the function name and
  parameter types without adding contract, invariant, or error information.
- **Decorative section banners:** `// ==================== HELPERS ====================`.
- **AI marketing prose:** Words like *robust, comprehensive, seamless,
  production-grade, flexible, effortlessly* in code comments.
- **Conversation echoes:** Comments talking to the user or reviewer
  (`// Added null check as requested`, `// Refactored for cleanliness`).

### Keep Deliberately (Severity 1)

- **Why comments:** Explanations of hardware/protocol constraints, units
  (`// timeout in milliseconds, max 30s per upstream SLA`), non-obvious ordering
  requirements, links to RFCs/issues, or why a simpler-looking alternative fails.
- **Linter/compiler directives:** `//nolint:...` or `//rkitcheck:ignore ...` when
  paired with a specific reason.

---

## 7. Test Slop

### Signals to Scan For

1. **Mock-only tautologies:** Mocking every collaborator and asserting only that
   the mock was called with the arguments the test just wired up.
2. **Assertions that cannot fail:** `expect(true).toBe(true)`, asserting a newly
   constructed struct is non-nil when the constructor cannot return nil.
3. **Assertion roulette & magic numbers:** Dozens of unexplained literal assertions
   in a single test function with no subtest names or failure context.
4. **Implementation-detail lock-in:** Testing private helper call counts instead
   of observable input/output behavior, causing tests to break on every safe
   refactoring.

---

## 8. UI & Design Slop (Frontend Scope)

When cleaning React, Next.js, or CSS files, check for generic AI visual habits
(while preserving the project's approved design system and tokens):

- **Hardcoded raw colors / AI palette defaults:** Arbitrary `#3B82F6` blue or
  purple-to-indigo gradients (`bg-gradient-to-r from-indigo-500 to-purple-600`)
  instead of semantic design tokens.
- **Shadow & border clutter:** Heavy drop shadows on every nested card, badge,
  and icon instead of subtle elevation or `1px` structural borders.
- **Copy & badge stuffing:** Eyebrow badge + `✨` emoji + title + subtitle +
  helper paragraph where a single heading and short description suffice.
- **Motion slop:** `transition-all` on interactive elements, `scale(0)` entrances,
  or `ease-in` curves on UI controls (see `ui-polish`).
- **Readability floors:** Body copy set at `10–12px` (`text-[11px]`, `text-xs`
  for primary reading text) — especially harmful for dense data or CJK/RTL
  scripts where `≥14px` (`text-sm` / `text-base`) is required.
