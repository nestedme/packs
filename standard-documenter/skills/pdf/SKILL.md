---
name: pdf
description: >-
  Read, extract, merge, split, fill, and generate PDF files with pypdf and
  reportlab. Use whenever the user asks to extract text or tables from a
  PDF, fill a PDF form, merge or split PDFs, rotate/reorder pages, add
  watermarks or metadata, convert documents to PDF, or generate a new PDF
  from scratch (invoices, reports, certificates, printable one-pagers).
---

# PDF

Work with PDFs using `pypdf` (read/manipulate) and `reportlab` (generate),
both installed by the pack setup script.

## Choosing the right operation

| Goal | Tool |
|---|---|
| Extract text / metadata / page count | pypdf |
| Merge, split, rotate, reorder pages | pypdf |
| Fill AcroForm form fields | pypdf |
| Add watermark / stamp overlay | pypdf + reportlab |
| Generate a new designed PDF | reportlab |
| Convert docx/pptx/html to PDF | LibreOffice headless (`--convert-to pdf`) |

## Reading and manipulating with pypdf

```python
from pypdf import PdfReader, PdfWriter

reader = PdfReader("input.pdf")
print(len(reader.pages), reader.metadata.title)

text = "\n".join(page.extract_text() or "" for page in reader.pages)

# Merge
writer = PdfWriter()
for path in ["a.pdf", "b.pdf"]:
    writer.append(path)
writer.write("merged.pdf")

# Split / reorder / rotate
writer = PdfWriter()
writer.add_page(reader.pages[0])
page = reader.pages[1]
page.rotate(90)
writer.add_page(page)
with open("out.pdf", "wb") as fh:
    writer.write(fh)
```

## Filling PDF forms

```python
from pypdf import PdfReader, PdfWriter

reader = PdfReader("form.pdf")
fields = reader.get_fields()          # ALWAYS inventory field names first
print({k: v.get("/FT") for k, v in (fields or {}).items()})

writer = PdfWriter()
writer.append(reader)
writer.update_page_form_field_values(
    writer.pages[0],
    {"full_name": "Ada Lovelace", "date": "2026-08-25"},
    auto_regenerate=False,            # safer with viewers that regenerate appearances
)
with open("filled.pdf", "wb") as fh:
    writer.write(fh)
```

Rules: inventory fields with `get_fields()` before writing; match field
names exactly (they are case-sensitive); checkboxes need their export value,
not "Yes"/"On" guesses — read `/AP` states when a checkbox will not toggle.

## Generating PDFs with reportlab

Use the `platypus` high-level API for documents (flowables handle pagination
for you); drop to `canvas` only for pixel-precise layouts like badges or
certificates.

```python
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.lib.colors import HexColor
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle

styles = getSampleStyleSheet()
body = ParagraphStyle("body", parent=styles["BodyText"], fontSize=10.5, leading=15)

doc = SimpleDocTemplate(
    "report.pdf", pagesize=A4,
    leftMargin=20*mm, rightMargin=20*mm, topMargin=18*mm, bottomMargin=18*mm,
    title="Quarterly Report", author="Nested",
)

story = [
    Paragraph("Quarterly Report", styles["Title"]),
    Spacer(1, 6*mm),
    Paragraph("Lead with the outcome, then the detail.", body),
    Table(rows, style=TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), HexColor("#141413")),
        ("TEXTCOLOR", (0, 0), (-1, 0), HexColor("#faf9f5")),
        ("GRID", (0, 0), (-1, -1), 0.25, HexColor("#b0aea5")),
    ])),
]
doc.build(story)
```

Craft rules: define a small style sheet up front (title, h1, body, caption)
and reuse it; use real units (`mm`/`inch`) not raw points; repeat table
headers across pages with `Table(..., repeatRows=1)`; embed fonts via
`pdfmetrics.registerFont(TTFont(...))` when the base-14 fonts are not enough.

## Verification (always)

- Re-open every produced PDF with `PdfReader` and assert page count and
  spot-extract text.
- For generated PDFs, render page 1 to an image (`pdftoppm -png -f 1 -l 1`)
  when available and inspect layout.
- Check file size sanity — a 10-page report should not be 40 MB (downscale
  images before embedding).

## Common pitfalls

- `extract_text()` returns `None` for image-only (scanned) pages — detect
  this and tell the user OCR is needed instead of returning empty text.
- Encrypted PDFs: call `reader.decrypt(password)`; an empty-string password
  opens many "protected" files.
- pypdf is pure Python and slow on thousand-page merges — process in chunks.
- Coordinates in `canvas` originate at the **bottom-left**; platypus flows
  top-down. Do not mix mental models.

## If the libraries are missing

Run the pack setup script (`setup/install-doc-tools.sh`) or
`python3 -m pip install --user pypdf reportlab`.
