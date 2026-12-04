# Elevation

Prefer a **1px hairline** at ~8% foreground over drop shadows (Linear / Vercel).
Dark mode lightens surfaces 2–4% OKLCH; it does not pile on shadow.

| Token | Light | Dark | Utility |
| --- | --- | --- | --- |
| `--elevation-0` | `--shadow-hairline` | `--shadow-hairline-on-dark` | `shadow-elevation-0` |
| `--elevation-1` | `--shadow-raised` | hairline on dark | `shadow-elevation-1` |
| `--elevation-overlay` | `--shadow-overlay-stack` | hairline on dark | `shadow-overlay` |
| `--elevation-glow` | Sense aura (app) | same | `shadow-glow` |

`--elevation-glow` / `--elevation-composer` are **app component** tokens for
chat chrome. Do not invent `shadow-[0_24px_70px_…]` in JSX.

Overlays: `--z-sticky` 20, `--z-dropdown` 40, `--z-overlay` 60, `--z-modal` 80,
`--z-toast` 100 → utilities `z-sticky` … `z-toast`.
