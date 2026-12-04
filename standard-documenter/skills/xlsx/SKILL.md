---
name: xlsx
description: >-
  Create, read, and edit Excel spreadsheets (.xlsx) with openpyxl. Use
  whenever the user asks for a spreadsheet, workbook, budget, financial
  model, tracker, data table export, chart sheet, or wants to add
  formulas/formatting/charts to an existing .xlsx, or extract data from one.
  For CSV-only tasks plain Python suffices — use this skill when real
  workbook features (sheets, styles, formulas, charts) are needed.
---

# Excel (xlsx)

Build real `.xlsx` workbooks with `openpyxl` (installed by the pack setup
script). A good workbook is a tool: raw data in, formulas computing, results
formatted for reading.

## Workflow

1. **Design the workbook first.** Decide the sheet layout before coding:
   e.g. `README` (what this is, how to use it) → `Data` (raw inputs) →
   `Calculations` (formulas) → `Dashboard` (summary + charts). Say it back
   to the user in one line per sheet.
2. **Generate with a script.** Keep data in Python structures; write one
   script that produces the whole workbook so regeneration is trivial.
3. **Verify.** Re-open with `openpyxl.load_workbook(path)` and assert sheet
   names, spot-check formulas and formats. Open in LibreOffice headless to
   recalc when formula correctness matters.
4. **Deliver the file path** with a sheet-by-sheet summary.

## openpyxl essentials

```python
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter
from openpyxl.chart import BarChart, Reference

wb = Workbook()
ws = wb.active
ws.title = "Dashboard"

ws["A1"] = "Quarterly Revenue"
ws["A1"].font = Font(bold=True, size=14, color="141413")

ws.append(["Quarter", "Revenue", "Cost"])
for row in data:
    ws.append(row)

# Formulas, not precomputed values — the workbook stays alive
ws["D2"] = "=B2-C2"
ws["B6"] = "=SUM(B2:B5)"

# Number formats and alignment make numbers readable
for cell in ws["B"]:
    cell.number_format = "#,##0.00"

# Column widths + freeze header + autofilter
for i, width in enumerate([14, 12, 12], start=1):
    ws.column_dimensions[get_column_letter(i)].width = width
ws.freeze_panes = "A2"
ws.auto_filter.ref = "A1:D5"

chart = BarChart()
chart.add_data(Reference(ws, min_col=2, min_row=1, max_row=5), titles_from_data=True)
ws.add_chart(chart, "F2")

wb.save("model.xlsx")
```

Key objects: `wb.sheetnames`, `wb.create_sheet(title)`,
`ws.append(iterable)`, `ws.cell(row, column)`, `ws.merge_cells`,
`ws.conditional_formatting`, `ws.data_validations`,
`openpyxl.worksheet.table.Table` for real Excel tables.

## Spreadsheet craft rules

- **Formulas over values.** If a number derives from other cells, write the
  formula (`=SUM(...)`, `=B2*C2`) so the workbook recalculates when inputs
  change. Hardcode only true inputs.
- **Separate data from presentation.** Raw data on its own sheet, formatted
  summary elsewhere. Never mix them in one grid.
- **Header rows:** bold, filled background, frozen panes, and an autofilter
  on any table longer than ~10 rows.
- **Number formats:** currency, percent, and thousands separators via
  `number_format` — never bake "$" into strings (it kills sorting and math).
- **Dates:** write real `datetime` objects with a date `number_format`, not
  strings.
- **Column widths:** set them; default widths truncate headers.
- **One table per sheet region:** leave a blank row/column between unrelated
  tables on the same sheet.

## Editing an existing workbook

1. `load_workbook(path)` (keep `data_only=False`, the default, to preserve
   formulas; `data_only=True` reads cached values but **drops formulas on
   save** — never save a `data_only=True` workbook over the original).
2. Inventory: `wb.sheetnames`, `ws.dimensions`, `ws.max_row/max_column`.
3. Modify cells/styles in place; charts and images survive a load/save
   round-trip but re-verify them.

## Common pitfalls

- **Formula evaluation:** openpyxl writes formulas but never computes them;
  cached values appear only after Excel/LibreOffice opens the file. For
  pipelines that read values back, recalc with LibreOffice headless first.
- **Merged cells:** only the top-left cell holds the value; writing to
  others raises or silently fails.
- **Large data:** use `ws.append` in loops and `write_only=True` workbooks
  for 100k+ rows.
- **Sheet name limits:** ≤ 31 chars, no `[]:*?/\`.

## If openpyxl is missing

Run the pack setup script (`setup/install-doc-tools.sh`) or
`python3 -m pip install --user openpyxl`. Verify with
`python3 -c "import openpyxl; print(openpyxl.__version__)"`.
