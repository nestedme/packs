---
name: docx
description: >-
  Create, read, and edit Word documents (.docx) with python-docx. Use
  whenever the user asks for a Word document, report, proposal, memo, letter,
  spec, whitepaper, formatted documentation export, or wants to fill a .docx
  template, convert markdown/notes into a styled document, or extract text
  and tables from an existing .docx. Pair with typography for body text and
  theme-factory for color/font choices.
---

# Word (docx)

Build real `.docx` files with `python-docx` (installed by the pack setup
script). Documents are styled, structured files — not dumped plain text.

## Workflow

1. **Structure first.** Draft the outline as markdown headings before writing
   code: title, sections, subsections, tables, figures. Confirm audience and
   tone (internal memo vs. external proposal read very differently).
2. **Choose the base.** Prefer a user-provided template `.docx`
   (`Document("template.docx")` preserves its styles, headers, footers, and
   theme). Only start from the default template when no template exists.
3. **Generate with a script.** One script builds the whole document from
   structured content (list of section dicts). Re-runs after feedback edit
   data, not layout code.
4. **Verify.** Re-open the saved file and dump paragraph styles + table
   counts to confirm structure; render to PDF via LibreOffice when available
   for a visual check.
5. **Deliver the file path** with a summary of sections.

## python-docx essentials

```python
from docx import Document
from docx.shared import Pt, Inches, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT

doc = Document()

# Use built-in styles — they are what makes navigation panes and TOCs work
doc.add_heading("Executive Summary", level=1)
p = doc.add_paragraph()
run = p.add_run("Lead with the outcome. ")
run.bold = True
p.add_run("Then the supporting detail.")

doc.add_paragraph("First bullet", style="List Bullet")
doc.add_paragraph("First step", style="List Number")

table = doc.add_table(rows=1, cols=3)
table.style = "Light Grid Accent 1"     # pick a real table style, not default borders
hdr = table.rows[0].cells
hdr[0].text = "Metric"

doc.add_picture("chart.png", width=Inches(6.0))
doc.add_page_break()

doc.save("report.docx")
```

Key objects: `doc.paragraphs`, `doc.tables`, `doc.sections` (margins, page
size, headers/footers via `section.header.paragraphs`), `doc.styles`
(modify `styles["Normal"].font` to restyle the whole document at once),
`paragraph.style`, `run.font` (size, bold, italic, color, name).

## Document craft rules

- **Style hierarchy:** exactly one `Title`, `Heading 1` for sections,
  `Heading 2` for subsections. Never fake headings with bold paragraphs —
  it breaks navigation and TOC generation.
- **Set the base font once** via `doc.styles["Normal"].font` (name + 11pt)
  instead of formatting every run.
- **Line length & spacing:** body text 11–12pt, line spacing 1.15–1.5,
  space after paragraphs instead of empty paragraphs.
- **Tables:** always style them (`table.style`), bold the header row, keep
  column count ≤ 5 for portrait pages; repeat header row on page breaks via
  `row.repeat_header` where supported.
- **Headers/footers:** put document title + page numbers in the footer of
  anything longer than two pages.
- Apply the `typography` skill: curly quotes, em/en dashes, real ellipses,
  no double spaces after periods.

## Editing an existing document

1. Inventory first: iterate `doc.paragraphs` printing `style.name` and text
   previews; list `doc.tables` with dimensions.
2. Edit runs in place to preserve formatting; use
   `paragraph.insert_paragraph_before()` to insert content.
3. To replace text across the document, walk `doc.paragraphs` AND
   `doc.tables` (cells contain their own paragraphs) — body iteration alone
   misses table content.
4. Never rebuild a user's document from scratch when they asked for an edit;
   preserve their styles, sections, and headers.

## Common pitfalls

- **Lost formatting:** assigning `paragraph.text = ...` deletes all runs and
  their formatting — edit `run.text` instead.
- **Missing style names:** style names differ across templates
  ("List Bullet" vs "ListBullet"); list `doc.styles` before assuming.
- **Images:** always set `width` or `height` (not both) to keep aspect ratio;
  large images overflow the page otherwise.
- **TOC:** python-docx cannot auto-generate a table of contents; insert a TOC
  field via XML only when explicitly required, and note it needs a field
  refresh (F9) in Word.

## If python-docx is missing

Run the pack setup script (`setup/install-doc-tools.sh`) or
`python3 -m pip install --user python-docx`. Verify with
`python3 -c "import docx; print(docx.__version__)"`.
