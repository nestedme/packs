---
name: pptx
description: >-
  Create, read, and edit PowerPoint presentations (.pptx) with python-pptx.
  Use whenever the user asks for a slide deck, presentation, slides, pitch
  deck, talk, keynote, or wants to convert notes/docs/markdown into slides,
  apply a template or theme to a deck, add speaker notes, or extract content
  from an existing .pptx. Pair with theme-factory for visual styling and
  typography for slide text.
---

# PowerPoint (pptx)

Build real `.pptx` files with `python-pptx` (installed by the pack setup
script). Never hand-write OOXML unless a feature is missing from the library.

## Workflow (always in this order)

1. **Outline first.** Before touching python-pptx, write the deck outline as
   markdown: one line per slide (`#` title + 3–5 bullets max). Confirm the
   narrative arc: hook → context → meat → payoff → call to action.
2. **Pick the look.** If the user named a brand/theme, use it. Otherwise
   offer the `theme-factory` themes. Fix these constants up front and reuse
   them everywhere: slide size, title font, body font, primary/accent colors.
3. **Generate with a script.** Write one Python script that builds the whole
   deck from the outline. Keep content in data structures (list of dicts) so
   re-generating after feedback is a small edit, not a rewrite.
4. **Verify visually.** Convert to PDF or PNGs (`libreoffice --headless
   --convert-to pdf deck.pptx` when available) and inspect for overflow,
   overlap, and orphaned text. Fix and re-render. Never deliver a deck you
   have not rendered.
5. **Deliver the file path** plus a one-paragraph summary of the structure.

## python-pptx essentials

```python
from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR

prs = Presentation()
prs.slide_width = Inches(13.333)   # 16:9 — always set explicitly
prs.slide_height = Inches(7.5)

blank = prs.slide_layouts[6]       # index 6 is the blank layout in the default template
slide = prs.slides.add_slide(blank)

box = slide.shapes.add_textbox(Inches(0.8), Inches(0.6), Inches(11.7), Inches(1.2))
tf = box.text_frame
tf.word_wrap = True
p = tf.paragraphs[0]
run = p.add_run()
run.text = "Slide title"
run.font.size = Pt(32)
run.font.bold = True
run.font.name = "Arial"
run.font.color.rgb = RGBColor(0x14, 0x14, 0x13)

# Speaker notes — always add them for talk decks
slide.notes_slide.notes_text_frame.text = "What to say, not what to show."

prs.save("deck.pptx")
```

Key objects: `prs.slides`, `slide.shapes`, `shape.text_frame`,
`shape.fill.solid()` / `shape.fill.background()`,
`slide.shapes.add_picture(path, left, top, width=...)`,
`slide.shapes.add_chart(...)` for native charts, `slide.background.fill`
for per-slide backgrounds.

## Slide design rules (non-negotiable)

- **One idea per slide.** If a slide needs two explanations, split it.
- **Max ~6 bullets, max ~8 words per bullet.** Slides are not documents;
  detail belongs in speaker notes.
- **Contrast:** dark text on light backgrounds, light on dark. Check every
  text run against its background color.
- **Consistent geometry:** same title position/size on every content slide;
  same margins; aligned columns.
- **Font sizes:** title ≥ 28pt, body ≥ 18pt, footnotes ≥ 12pt. Anything
  smaller is unreadable in a room.
- **Prefer layouts over textboxes** when working with an existing template
  (`slide.placeholders`) so the deck stays re-themeable.
- **Images:** size by width OR height, never stretch both; keep aspect ratio.
- Apply the `typography` skill to all slide text: real em dashes, curly
  quotes, no double spaces.

## Editing an existing deck

1. Open with `Presentation("existing.pptx")` and inventory first: iterate
   `prs.slides`, print each shape's type, position, and text.
2. Modify in place: edit runs (not `paragraph.text`, which drops run-level
   formatting), duplicate slides by copying shapes, delete via
   `slide.shapes._spTree.remove(shape._element)` only when no API exists.
3. Preserve the template: keep `slide_layout` and placeholders intact.

## Common pitfalls

- **Text overflow** is the #1 defect. Estimate: ~95 chars/line at 18pt in a
  10" box; set `tf.word_wrap = True` and shrink content, never the font below
  minimums. `fit_text()` requires font files on disk — prefer manual sizing.
- **Default template layouts** vary by index across templates; inspect
  `prs.slide_layouts` names before assuming.
- **Colors** must be `RGBColor`, not hex strings.
- **Charts** need `pptx.chart.data.CategoryChartData`; style them to match
  the theme (no default blue/orange Office palette).
- Save atomically: write to a temp file then move, so a crash never leaves a
  corrupt deck.

## If python-pptx is missing

Run the pack setup script (`setup/install-doc-tools.sh`) or
`python3 -m pip install --user python-pptx`. Verify with
`python3 -c "import pptx; print(pptx.__version__)"`.
