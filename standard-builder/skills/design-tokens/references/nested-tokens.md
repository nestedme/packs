# Nested primitive table

Canonical literals: `frontend/packages/tokens/src/primitives.css`.
Do not copy these into app CSS.

## Named brand aliases

| Token | Ramp step | Kit |
| --- | --- | --- |
| `--color-sense` | Sense 400 | `#14D769` — mark / dark primary only |
| `--color-sense-wire` | 500 | `#00B45A` — focus / success |
| `--color-sense-deep` | 700 | `#008743` — **light-mode primary** (AA on white) |
| `--color-sense-soft` | 100 | tinted fill |
| `--color-sense-muted` | 900 | dark accent surface |
| `--color-force` | 400 | `#FF8264` warning |
| `--color-force-wire` | 600 | `#FF0014` |
| `--color-force-deep` | 700 | `#E00012` light destructive |
| `--color-pending` | 500 | `#3296FF` info |
| `--color-calm` | Neutral 100 | `#F0F5F2` page |
| `--color-breeze` | 300 | `#CED9D3` border |
| `--color-wind` | 400 | muted on dark |
| `--color-storm` | 500 | muted on light |
| `--color-hurricane` | 600 | `#476152` secondary emphasis |
| `--color-solid` | 950 | `#0A0F0C` text |
| `--color-snow` | — | tinted paper (landing cards) |
| `--color-snow-pure` | — | white (dashboard / app cards) |
| `--color-snow-soft` | — | near-white |
| `--color-ink-night` / `raised` / `panel` / `soft` | 900–700 | dark surfaces |

Sense 50–950, Force 50–950, Pending 50–950, Neutral 50–950 exist for hover /
pressed (`--primary-hover` → Sense 800 light, Sense 300 dark).

## Space (4px)

`--space-1` 0.25rem … `--space-4` 1rem … `--space-8` 2rem … `--space-24` 6rem.

## Type

`--font-size-2xs` 10px through `--font-size-2xl` 30px, plus
`--font-size-display` (fluid). Apps overlay density on `--font-size-base` /
`--font-size-sm`. `--letter-spacing-caps` `0.08em`, `--letter-spacing-display`
`-0.02em`. No `text-[Npx]` in components.

## Density overlays

| App | Base | Radius | `--card` |
| --- | --- | --- | --- |
| dashboard | 15px | 8px | `--color-snow-pure` |
| app | 16px | 12px | `--color-snow-pure` |
| landing | 18px | 8px | `--color-snow` |
