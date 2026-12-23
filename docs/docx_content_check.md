# DOCX content check on a CC sample

Result of running `script/docx_content_check.rb` (metanorma/metanorma) on the
CalConnect sample `mn-samples-cc/sources/cc-18011.adoc`, compiled with the CC
processor to `:presentation` and `:docx` (`:docx` goes to `Metanorma::Docx`).

Summary line:

    docx-content-check FAIL: headings 102/103 (-1), paragraphs 474/553 (-79),
    tables 5/0, table_rows 39/0, table_cells 78/0, figures 0/0, images 0/0,
    footnotes 2/2, formulas 0/0, math 0/0, out_of_order 3

## Losses

- **Boilerplate heading**: 1 heading is missing, "Warning for Drafts"
  (`_e3328ff2-92f0-4b54-ec59-17aad8ca53db`). Its text is nowhere in the DOCX.
- **Boilerplate paragraphs**: `boilerplate-name` and `boilerplate-address` are
  missing. No copyright text appears in the DOCX. The shared converter leaves
  boilerplate out for every flavor, so this is not specific to CC.
- **Out of order**: 3 blocks (`_8ae07c40-3f7a-a9d4-c024-e3f32fff76f5`,
  `_49996d2b-65c1-916b-9bbf-42b933aa0025`, `ISO8601-1`). The cause was not
  traced.

## Not losses (checker artefacts)

- 37 `symbol-*` terms and their definition paragraphs (about 74 of the 79
  "missing" paragraphs) are in the DOCX, inside a `<w:tbl>`. The symbols
  `<dl>` is rendered as a table, and the checker counts only body paragraphs
  outside tables. This is also why it reports 5 tables where the presentation
  XML has none.
- Footnotes match (2/2). The sample has no figures, images, formulas or math.

A few other missing paragraph ids (about 3) were not traced.
