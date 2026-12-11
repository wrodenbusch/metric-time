# Status — libs/spreadsheets

Google Sheets lives in `google-sheets/` and has its own STATUS; nothing below is about it.

Summary: the formulas, including 1-based week, weekday and quarter labels, moons, dates in words,
recurrences, and durations in deci-, centi-, milli- and microdays with their written-out words, are
**tested in LibreOffice Calc 26.8.3.1** (Debian package, headless, in docker) against the shared vectors of
specification 1.0 draft 7. **Excel has never been run**: everything Excel-specific is UNTESTED and listed
with exact steps below. Reading text back (dates in words, durations) is not offered as a formula, only in
Google Sheets. As of 2026-12-11 nothing has been published.

## What was run

One command, `test/run.sh --workbook` (about 15 minutes; it builds a local `debian:trixie-slim` +
`libreoffice-calc` image on first use, runs uniquely named containers without published ports and removes
them). Result of the last run: exit status 0, 86 checks passed, 0 failed.

### Vectors (specification 1.0 draft 7), LibreOffice Calc

`vectors/vectors.json` has 6576 instants. A serial is a double, and the formulas are specified to answer
for the **nearest whole millisecond**, so:

| Rows | What happened to them |
|---|---|
| 5406 | used. 2487 are whole milliseconds and are compared exactly as they are; 2919 are not, and are compared against the reference applied to the instant rounded to the nearest millisecond |
| 1145 | skipped: outside 1900-03-01 … 9999-12-31, the range the formulas accept |
| 25 | skipped: closer to a half-millisecond tie than a double can resolve at that date, so the double cannot say which millisecond is nearest |

Each cell received the double nearest to the true instant. For those 5406 rows, 97 columns were calculated,
exported to CSV and compared with `reference/emt_ref.py`: **491 946 cells, 0 mismatches**. The columns are:

- every function in its plain form and again in its `LET` form: stamps at 0, 3, 5, 7 and 8 digits, date,
  time at 3, 5 and 8 digits, MJD at 0, 3, 5 and 8 digits, restricted form, week-year, day, weekday, week,
  quarter, leap week, long year, MJD day, millidays, ISO week, ISO weekday, quarter number, week of quarter,
  weekday name, moon, day of moon, and the date in words in all seven styles (plain: one formula per fixed style; `LET`: the
  general formula with the style as an argument);
- `EMT_PARSE` of the vector's `date`, `stamp3`, `stamp5` and `restricted3` strings and of an 8-digit stamp,
  checked two ways: the result in whole milliseconds since 1970 equals the earliest millisecond inside the
  interval the text names (computed independently with exact fractions), and formatting it back gives the
  same text. All five in `LET` form; the 4000-character plain form on the 8-digit column only.

Further checks, all passing:

- **Save and re-open**: the same sheet saved as `.xlsx` and as `.ods`, re-opened, recalculated, exported and
  compared again: 5316 rows, 483 756 cells, 0 mismatches each. 90 rows are left out of this comparison
  because a saved file keeps 15 significant digits of a number and for those rows that is not enough to say
  which millisecond is nearest (23 of them really did read differently after the save). All 2487
  whole-millisecond rows are in the comparison.
- **1904 date system** (LibreOffice document with that setting; serials are negative before 1904):
  5406 rows × 15 columns, 81 090 cells, 0 mismatches; the three recurrence functions also return dates of
  that system.
- **Strict parsing**: all 41 `parse_bad` strings give `#N/A`; of the 29 `parse_ok` strings, the 12 that are
  stamps or restricted forms of the years 1900–9999 with at most 8 digits give the right millisecond and the
  other 17 (MJD forms, other years, more digits) give `#N/A`; plus 19 extra cases (among them the valid
  stamps `1900@000`, `9999@362` and `9999@363`, which name days outside the range and give `#N/A`). Plain and
  `LET` forms.
- **Draft 6 sections** (SPEC §3a). `words`: 375 of 377 rows (the 2 skipped are week-years −1 and 0, outside
  the range); for each, the five label functions, the leap-week flag, every style in its plain and `LET`
  forms, the general plain form with the style read from a cell, and the default style: 7500 cells,
  0 mismatches. `recur_quarter` 60 and `recur_year` 25, plain and `LET`, plus 18 refusals (n = 0, ±14,
  quarter 0 or 5, weekday 0 or 8, n = 1.5, week-years 1899, 1900 before March and 10000, a 53rd weekday in a
  short year) and 4 edge dates: 214 cells, 0 mismatches. `next_quarterly` all 60 rows (none needed skipping
  after the millisecond snap), plus 12 edge cases (on the day itself, in the leap week, at midnight and at
  noon) and 6 refusals: 156 cells, 0 mismatches. Unknown and wrongly capitalised styles give `#N/A`.
  `words_bad` is about reading words, which the formulas do not do; it is covered by the Google Sheets tests.
- **Draft 7 sections**. `units`: `EMT_UNIT` for all five symbols and `µd`, plain and `LET` (14 cells).
  `duration_units`: all 52 rows, a duration in days snapped to the millisecond, in `dd` and `cd` at 0/3/13 and
  0/2/12 digits, plain and `LET`: 624 cells, 0 mismatches (7 rows are whole milliseconds; on those, the 32
  cells the formulas accept equal the vector strings themselves; elsewhere the reference is applied to the
  snapped duration, and `#N/A` is expected where the exact integer arithmetic would need 10^15 or more).
  `duration_words`: all 50 rows × 14 forms, plain and `LET`, plus the general plain form with unit and style
  read from cells: 1450 cells, 0 mismatches (224 equal the vector strings themselves). SPEC §3b examples
  (30 minutes is "2 centi", 3 hours "1 deci", 36 hours "1 day") and refusals of unknown units, styles and digit
  counts: 16 cells. `moons`: 375 of 377 rows (2 are week-years −1 and 0), moon, day of moon and the moon style,
  plain and `LET`: 2250 cells, 0 mismatches. `duration_words_ok`/`_bad`, `moons_bad` and the changed
  `duration_ok`/`_bad` are about reading text, which the formulas do not do; the Google Sheets tests cover them.
- **Documentation examples**: all 40 examples printed in `formulas.md` are calculated and compared.
- **Floating-point traps**: `date + k/1000` for all 1000 millidays gives exactly `k` (the naive
  `INT(fraction*1000)` is wrong on 400 of the 1000); `date + h/24 + m/1440 + s/86400` and `DATE() + TIME()`
  give the exact stamp for 12 343 seconds of a day; nine boundary spot checks (first and last supported day,
  refusal outside the range and of unsupported digit counts, 12:48:57.6 = `.534`, 1 January 2027 = `2026@368`).
- **Workbooks**: `workbook/emt-demo.ods` and `.xlsx` were built by `gen/build_workbook.py`, re-opened in
  LibreOffice, and their 214 demonstration cells (sheets *Demo*, *Recurrences*, *Durations* and *Parse*) agree
  with the reference in each file; the file properties carry the title and the licence notice.
- `formulas.md` and `excel-lambdas.txt` are checked to be exactly what the generator produces.

### What LibreOffice does with stamp text (experiment, pinned by the test)

`test/text_hazards.py` types with real key events (xdotool on a virtual X display) into a visible Calc
window, sets cells through the API, and opens a CSV. A deliberately inserted hyperlink is detected first, so
"no hyperlink" below is a real observation. Findings for `2026@346.534`, `2026@046.534`, `2026@100.5`:

| Way in | Result |
|---|---|
| typed, default settings | characters kept as text, **cell becomes a `mailto:` hyperlink** |
| typed, cell formatted as Text beforehand | **still becomes a `mailto:` hyperlink** |
| typed, AutoCorrect "URL Recognition" off | text, no hyperlink |
| set through the API (`setFormula`) | text, unchanged, no hyperlink |
| CSV import, default options and with "detect special numbers" | text, unchanged, no hyperlink |

Also observed while typing with default settings: AutoInput completed `2026@346` to the `2026@346.534`
already in the column; AutoCorrect changed `mjd61384.534` to `Mjd61384.534`; `.534` was stored as the number
0.534 (as text when the cell was formatted as Text); `@346.534`, `534emt`, `2026emt346.534`, `2026%40346.534`,
`0.0625d` and `62.5md` were stored unchanged as text.

Not examined: Writer, Impress, the mobile and online editions, pasting from a browser, other locales,
other LibreOffice versions.

## Guaranteed precision

One millisecond. Fields are exact; stamps are exact truncations at 0 to 8 fraction digits of the instant
snapped to the nearest millisecond. Nothing finer is claimed: 9 or more digits are refused. The evidence is
the table above. The limits of that evidence: instants that are not whole milliseconds are only tested
through the snap; LibreOffice's 15-digit save leaves an error of at most 0.43 ms for dates after the year
4637 (serials of a million and more), which is inside the half-millisecond snap, but only just.

## UNTESTED: Microsoft Excel

No Excel was available. The plain formulas use only functions Excel documents with the same meaning
(`ROUND INT MOD YEAR DATE ISOWEEKNUM TEXT REPT LEFT MID LEN VALUE EXACT REPLACE IFERROR IF AND OR MAX NA`;
`ISOWEEKNUM` needs Excel 2013 or later; `CHOOSE` for the weekday and season names), and they passed in LibreOffice after a round trip through an
`.xlsx` file — that is evidence about the formulas, not about Excel. Specifically untested:

1. Any formula evaluated by Excel, in either date system, on Windows, Mac or the web.
2. `excel-lambdas.txt`. LibreOffice 26.8 does not implement `LAMBDA` (the probe `=LAMBDA(x;x+1)(41)` gives
   `Err:509`), so no program has executed these definitions. Their bodies are the same `LET` expressions that
   were executed in LibreOffice; the `LAMBDA(...)` wrapper, the optional arguments (`[digits_opt]` with
   `ISOMITTED`, and `ISBLANK` so that an empty cell means the default) and Excel's acceptance of the names are
   unexercised. Names defined in an AFE module other than *Workbook* get a module prefix; the file says so.
3. `workbook/emt-demo.xlsx` opened in Excel (it was written and re-read by LibreOffice only).
4. Excel's behaviour around 1900-01-01 … 1900-02-29: the formulas refuse those dates; the refusal was tested
   in LibreOffice only.
5. What Excel does when a stamp is typed or imported. Expected from Excel's documented features, **not
   observed**: "Internet and network paths with hyperlinks" (AutoFormat As You Type) may turn a typed stamp into
   a `mailto:` link as LibreOffice does; a cell typed as `@346.534` begins with `@`, which Excel reads as the
   start of a formula; `.534` becomes a number; AutoComplete may complete a shorter stamp from the column.

Steps for someone with Excel 365:

1. Open `workbook/emt-demo.xlsx`. On sheet *Demo* every row must read as in `workbook/emt-demo.ods` opened
   in LibreOffice; row 4 must show `2026@346.534`, `534emt`, `mjd61384.53400`, week-year 2026, day 346,
   weekday Thursday, week 50, quarter 4, `the 11th Thursday of Q4 2026`. On sheet *Parse* rows 8–10 must show
   `#N/A`. On sheet *Recurrences* the stamps must read `2027@014 2027@105 2027@196 2027@287` and
   `2027@088 2027@179 2027@270 2027@361`. On sheet *Durations* row 4 (30 minutes) must read `0.020d`,
   `2.08cd`, `2 centi`, `2 centidays`.
2. Install the Excel Labs add-in, open *Advanced Formula Environment ▸ Modules*, paste `excel-lambdas.txt`
   into the *Workbook* module (or use *Import from text*), save. In an empty cell enter `=EMT_STAMP(DATE(2026,12,10)+12/24+48/1440+57.6/86400,3)` → `2026@346.534` (not `TIME(12,48,57.6)`: `TIME` drops the fraction of a second);
   `=EMT_STAMP(DATE(2027,1,1),0)` → `2026@368`; `=EMT_TIME(DATE(2026,12,10)+0.75)` → `750emt`;
   `=TEXT(EMT_PARSE("2026@346.534"),"yyyy-mm-dd hh:mm:ss.000")` → `2026-12-10 12:48:57.600`;
   `=EMT_PARSE("2025@364")` → `#N/A`; `=EMT_STAMP(DATE(1900,2,28))` → `#N/A`;
   `=EMT_WORDS(DATE(2026,12,10))` → `the 11th Thursday of Q4 2026`; `=EMT_WORDS(DATE(2026,12,28),"display")` →
   `Monday · leap week`; `=EMT_QUARTER_NUMBER(DATE(2026,12,28))` → empty;
   `=EMT_DATE(EMT_NEXT_QUARTERLY(DATE(2026,12,10),3,1))` → `2027@014`;
   `=EMT_DATE(EMT_NTH_WEEKDAY_OF_QUARTER(2026,1,-1,5))` → `2026@088`;
   `=EMT_DURATION_WORDS(30/1440)` → `2 centi`; `=EMT_DURATION(30/1440,"cd",2)` → `2.08cd`;
   `=EMT_WORDS(DATE(2026,12,10),"moon")` → `moon 13, day 11, 2026`;
   `=EMT_STAMP(DATE(2026,12,10),A1)` with A1 empty → `2026@346.00000` (an empty cell means the default).
   Around Excel's phantom 29 February 1900 (the guard is reasoned about, not tested):
   `=EMT_DATE(DATE(1900,3,1))` → `1900@059`; `=EMT_DATE(DATE(1900,3,4))` → `1900@062`;
   `=EMT_DATE(DATE(1900,3,5))` → `1900@063`; `=TEXT(EMT_PARSE("1900@059"),"yyyy-mm-dd")` → `1900-03-01`;
   `=EMT_PARSE("1900@058")` → `#N/A`. Repeat these five in a workbook set to the 1904 date system.
3. For the full comparison: run `test/run.sh`, open the `vectors-1900.xlsx` it leaves in its output directory
   (5406 rows × 69 columns of formulas), press Ctrl+Alt+F9, save as CSV and compare with `vectors-1900.csv`
   from the same directory; apart from `1`/`0` versus `TRUE`/`FALSE` in the `let:leap_week` and
   `let:long_year` columns they should be identical, with one expected exception: Excel's `ROUND` applies a
   decimal correction at about 15 significant digits, so a row whose instant lies within about 1 µs of a
   half-millisecond (only possible among the rows that are not whole milliseconds) may legitimately snap to
   the other millisecond in Excel. Whole-millisecond rows must match exactly.
4. Switch the workbook to the 1904 date system (*File ▸ Options ▸ Advanced*), re-enter a date and check a stamp.
5. Type `2026@346.534` into an empty cell and report whether it becomes a link.

## Known limits and choices

- Range 1900-03-01 … 9999-12-31 only, by design, so that Excel and LibreOffice agree; `#N/A` outside. A cell
  holding only a time (a serial below 1) is therefore refused too: add a date.
- `EMT_PARSE` accepts the stamp and the restricted form with 0–8 digits and dates 1900-03-01 … 9999-12-31. It does not
  parse `mjd…`, a time alone or the `%40` form. There are no spreadsheet formulas for the short stamp, the clock
  face, the URL form, the spoken form, or for reading durations or dates in words.
- Durations are numbers of days taken to the nearest millisecond, like date-times; `EMT_DURATION` and
  `EMT_DURATION_WORDS` give `#N/A` where |milliseconds| × 10^(digits + unit power − 5) reaches 10^15 (for
  example a million days in microdays), rather than risk an inexact digit.
- In LibreOffice the logical results (`EMT_LEAP_WEEK`, `EMT_LONG_YEAR`) show as `1`/`0` in the `LET` form and
  as `TRUE`/`FALSE` in the plain form.
- The plain `EMT_PARSE` formula is about 4300 characters and the general plain `EMT_WORDS` about 5300
  (Excel allows 8192). One plain formula nested inside another can exceed LibreOffice's limit (`Err:512`):
  put the inner one in its own cell, as the workbook does.
- `EMT_QUARTER_NUMBER` and `EMT_WEEK_OF_QUARTER` give empty text in the leap week, so a column of them mixes
  numbers and text.
- Formulas are written with `,` between arguments; locales with a decimal comma need `;`. They contain no
  decimal literals and only `0` in number formats, so nothing else depends on the locale. Tested in the
  en-US locale only.
- The workbooks' file metadata contains a title, subject, keywords, the licence notice, the LibreOffice
  version and a creation time.
- Licensed under MIT OR Apache-2.0; see LICENSE-MIT and LICENSE-APACHE.
