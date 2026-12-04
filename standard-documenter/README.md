# standard-documenter

Formulas in this pack are schema 2.

Standard Nested **documenter** agent capability pack: everything an agent
needs to produce documents, presentations, spreadsheets, PDFs, marketing
copy, and internal communications as real files — not prose about files.

Example: attach this pack to a deployment and ask
*"create a presentation about how we built nested-agents"* — the
`presentation-create` formula mines the workspace, designs the narrative,
builds a themed `.pptx` with speaker notes, and render-checks every slide.

## Contents

### Skills (10)

| Skill | Origin | Purpose |
|---|---|---|
| `pptx` | authored (Nested) | Build/edit PowerPoint decks with python-pptx; outline-first workflow, theme discipline, render verification |
| `docx` | authored (Nested) | Build/edit Word documents with python-docx; styles, templates, tables, headers/footers |
| `xlsx` | authored (Nested) | Build/edit Excel workbooks with openpyxl; formulas over values, formatting, charts |
| `pdf` | authored (Nested) | Extract/merge/fill/generate PDFs with pypdf + reportlab |
| `theme-factory` | vendored, Apache-2.0 ([anthropics/skills](https://github.com/anthropics/skills)) | 10 curated color/font themes for decks and docs, or generate a custom one |
| `internal-comms` | vendored, Apache-2.0 ([anthropics/skills](https://github.com/anthropics/skills)) | Status reports, 3P updates, newsletters, FAQs, incident comms in company formats |
| `copywriting` | vendored, MIT ([coreyhaines31/marketingskills](https://github.com/coreyhaines31/marketingskills)) | Conversion copy for pages: headlines, hero, sections, CTAs (PAS/AIDA/FAB) |
| `copy-editing` | vendored, MIT (same) | Systematic editing passes that polish existing copy without rewriting it |
| `content-strategy` | vendored, MIT (same) | Decide what content to create: pillars, topics, editorial planning |
| `typography` | this repo | Screen/print text correctness: curly quotes, dashes, ellipses, hierarchy |

> Anthropic's own `docx`/`pptx`/`xlsx`/`pdf` skills are source-available and
> forbid redistribution, so this pack ships clean-room implementations built
> on the same open-source Python libraries. Vendored skills keep their
> original `LICENSE.txt` next to each `SKILL.md`.

### Subagents (4)

- `content-presentation-designer` — narrative arc → outline → themed deck with speaker notes
- `content-documentation-writer` — reports, proposals, whitepapers, internal comms as md/docx/pdf
- `content-copywriter` — persuasive marketing copy and messaging frameworks
- `content-editor` — six-pass editing gate (structure, accuracy, clarity, brevity, voice, mechanics)

### Formulas (3)

- `presentation-create` — research → outline → slide copy → build .pptx → render-fix → human approval
- `document-create` — research → outline → draft → edit passes → export (markdown/docx/pdf) → approval
- `copy-write` — messaging context → headline options → full page copy → edit → approval

### Setup

- `install-doc-tools.sh` — installs python3 (if needed) + `python-pptx`,
  `python-docx`, `openpyxl`, `pypdf`, `reportlab`, `Pillow` via pip `--user`
  (with a PEP 668 `--break-system-packages` fallback). Idempotent; safe to
  re-run. LibreOffice is optional and used only for render verification.

No MCP servers, no required env/secrets.

## Build & verify

```sh
make -C packs verify PACK=standard-documenter
make -C packs build   PACK=standard-documenter
# → packs/dist/standard-documenter-0.2.0.tar.gz
```

## Provenance

Created 2026-08-25. Vendored skills pinned from
`anthropics/skills@main` (Apache-2.0, LICENSE.txt included per skill) and
`coreyhaines31/marketingskills` (MIT, LICENSE.txt included per skill).
Document-format skills (`docx`, `pptx`, `xlsx`, `pdf`) and all subagents and
formulas are authored for this pack.
