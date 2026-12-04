# Motion

Primitives in `@nested/tokens`:

| Token | Value | Use |
| --- | --- | --- |
| `--duration-fast` | 120ms | hover / focus color |
| `--duration-base` | 180ms | sheets, messages, coachmarks |
| `--duration-slow` | 280ms | larger layout (stay ≤ 400ms) |
| `--ease-out` | `cubic-bezier(0.16, 1, 0.3, 1)` | enter |
| `--ease-in` | `cubic-bezier(0.3, 0, 1, 0.3)` | exit (~60–70% of enter) |
| `--ease-standard` | `cubic-bezier(0.2, 0, 0, 1)` | state-to-state |

Utilities: `duration-fast`, `ease-out`, … Animate `transform` / `opacity` only.
Gate non-essential motion with `prefers-reduced-motion` (and the app’s
`data-motion="off"`).
