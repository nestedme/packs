---
name: design-tokens
description: >-
  Architect Nested’s three-layer token system — primitive → semantic →
  component — in OKLCH on Tailwind v4. Use when adding tokens, theming,
  wiring @nested/tokens, or removing hard-coded hex/px from components.
---

# Design Tokens

Tokens are the single source of truth for every visual value. A component never
contains a raw `#14D769` or `16px` — it references a named token.

In the Nested monorepo, primitives live in **`@nested/tokens`**
(`frontend/packages/tokens/src/primitives.css`). Each app (`dashboard`, `app`,
`landing`) only aliases **semantics** and **component** tokens in `globals.css`.
The agent-readable mirror is `docs/design/DESIGN.md` at the repository root;
CSS is normative if the two ever disagree. In another repository, find its
token source first (for example a `tokens` package or the Tailwind theme) and
apply the same three layers there.

The discipline is **three layers**: raw values, what they *mean*, and how a
*component* consumes them.

```
Component   --elevation-glow, --sidebar-width
   ↑
Semantic    --primary, --background, --elevation-0
   ↑
Primitive   --color-sense-400, --space-4, --duration-fast
```

**Rule:** primitives never appear in components. Semantics never hold raw
`oklch()` / px (except an app-only extra such as `--color-sense-aura`). Dark
mode re-points semantics only.

## When to use

- Adding or renaming color, space, radius, shadow, type, or motion values.
- Wiring tokens into Tailwind v4 / shadcn, or light/dark theming.
- Reviewing UI that hard-codes hex, `text-[Npx]`, or ad-hoc `shadow-[…]`.

Also read: `shadcn` (consumption), `dashboard-ui` (ops color discipline),
`typography` (setting type). Nested tables: `references/nested-tokens.md`,
`references/elevation.md`, `references/motion.md`.

## Nested wiring (Tailwind v4)

```css
@import "tailwindcss";
@import "@nested/tokens/primitives.css";
@import "@nested/tokens/theme.css";

:root {
  --background: var(--color-calm);
  --primary: var(--color-sense-deep);      /* light: AA on white */
  --primary-hover: var(--color-sense-800);
  --elevation-0: var(--shadow-hairline);
}

.dark {
  --background: var(--color-ink-night);
  --primary: var(--color-sense);           /* never a light-mode fill */
  --primary-hover: var(--color-sense-300);
  --elevation-0: var(--shadow-hairline-on-dark);
}

@theme inline {
  --color-background: var(--background);
  --color-primary: var(--primary);
}
```

- Colors are full **`oklch(...)`** on primitives. Tailwind v4 `/opacity`
  modifiers work via `@theme inline` (`bg-primary/50`). Do **not** store HSL
  channel triples or add a `tailwind.config.ts` color block.
- Brand names (Sense, Calm, Hurricane) are primitives. `--primary` is the role.
- Light-mode filled buttons use **Sense Deep**, not Sense (`#14D769` fails AA
  on white).
- Three density overlays, not a runtime toggle: dashboard compact (15px / 8px
  radius), app comfortable (16px / 12px), landing editorial (fluid serif).

## Layers

### 1. Primitive — `@nested/tokens`

Numeric ramps (50–950) plus named kit aliases. Spacing on a **4px** grid.
See `references/nested-tokens.md`.

### 2. Semantic — purpose aliases in each app

```css
:root {
  --background: var(--color-calm);
  --foreground: var(--color-solid);
  --primary: var(--color-sense-deep);
  --primary-hover: var(--color-sense-800);
  --success-foreground: var(--color-solid);
  --border-subtle: color-mix(in oklch, var(--color-solid) 8%, transparent);
  --elevation-0: var(--shadow-hairline);
}
```

### 3. Component — only when a control needs its own knob

```css
:root {
  --sidebar-width: 16rem;
  --elevation-glow: 0 24px 70px var(--shell-aura);
}
```

## Dark mode

Re-point semantics. Surfaces step 2–4% lighter (ink-night → raised → panel →
soft). Elevation becomes a **hairline on dark**, not a heavier drop shadow.
Verify contrast in both themes.

## Common mistakes

1. Copying `--color-sense: oklch(...)` into an app `globals.css` — import
   `@nested/tokens` instead.
2. `var(--color-sense)` on a light filled button — use `--primary`
   (Sense Deep).
3. Dark mode overriding primitives or inventing `#121A16`.
4. HSL channel triples / Tailwind v3 `theme.extend.colors`.
5. `text-[11px]` / `text-[10px]` — use `text-2xs` / `text-xs`.
6. Ad-hoc `shadow-[0_24px_70px_…]` — `shadow-glow` or `--elevation-*`.
7. A second JSON/Figma source edited by hand beside `primitives.css`.

## Checklist

- Three layers; apps import `@nested/tokens`; no duplicate brand literals.
- Dark mode overrides semantics only; `on-*` foregrounds exist for status.
- `@theme inline` maps `hsl`-less OKLCH via `var(--semantic)`.
- No stray `#hex` or `text-[Npx]` in components (theme-color meta and xterm
  are the known exceptions).
