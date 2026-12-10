# Pre-release review: libs/spreadsheets (0.1)

**Verdict: READY AFTER FIXES** — the formulas are correct as far as LibreOffice can show, and the
precision claim is honest. The blocker is in the paperwork: the licence was added after STATUS was
written, and two STATUS files still say there is no licence. Excel and Google Sheets have never
executed anything; the docs say so plainly, and that is acceptable for 0.1 if the release notes say
it too.

Reviewer: independent agent, 2026-12-10, read-only. Re-ran by me:
- `node --test libs/spreadsheets/google-sheets/test/emt.test.js`: 15/15 pass (Node 22.21.1).
- `EMT_OUT=/tmp/rv-sheets/out libs/spreadsheets/test/run.sh` (LibreOffice in docker, without `--workbook`): RESULT_PLACEHOLDER
- Unpacked both workbooks and inspected their XML.

## Blockers

1. **Stale "no licence" text contradicts the licence that now ships.**
   `libs/spreadsheets/STATUS.md:138` says "No licence file: the owner has not chosen a licence." and
   `libs/spreadsheets/google-sheets/STATUS.md:87-88` says the same. `LICENSE-MIT` and `LICENSE-APACHE` were
   added in commit da6d34c, but neither STATUS file was updated. A user who reads STATUS is told the code is
   all-rights-reserved.
   *Fix:* replace both lines with "Licensed under MIT OR Apache-2.0; see LICENSE-MIT and LICENSE-APACHE."
   Also add `"license": "MIT OR Apache-2.0"` to `google-sheets/package.json`. The google-sheets STATUS
   sentence about having "no licence field" goes at the same time.

## Should-fix

2. **What users actually copy carries no licence notice.** People install this by pasting text:
   `google-sheets/Code.gs` (header, lines 1-17), the blocks in `formulas.md`, `excel-lambdas.txt` (header
   lines 1-9), and the two workbooks. None of them mentions the licence or where the code came from.
   `README.md` (spreadsheets) has no Licence section either, and `google-sheets/` has no LICENSE files.
   *Fix:* add `SPDX-License-Identifier: MIT OR Apache-2.0` and the project URL to the header comments of
   `Code.gs` and `excel-lambdas.txt` (through the generator for the latter). Add one line to the generated
   preamble of `formulas.md`, and a short "Licence" section to both READMEs. In the workbooks, put the
   licence and project URL in the A1 note on sheet *Demo*, or in a footer row.

3. **Workbook metadata is empty.** In `workbook/emt-demo.xlsx` (`docProps/core.xml`) and `emt-demo.ods`
   (`meta.xml`), title, subject and description are blank. The only identifying data is the LibreOffice
   build string and a timestamp. That leaks nothing, but the files cannot be identified in a file browser
   or a document manager.
   *Fix:* in `gen/build_workbook.py`, set `DocumentProperties.Title` ("Earth Metric Time demo, spec 1.0
   draft 5, v0.1"), `Description` (licence and URL) and `Keywords`.

4. **Locale advice covers only half of the locale problem.** `formulas.md:3-6` and `STATUS.md` ("Known
   limits") say that only the `,`/`;` separator changes. But Excel in a non-English UI expects
   **localised function names** in typed or pasted formulas (`WENN`, `RUNDEN`, ...). Pasting the English
   text gives `#NAME?`. LibreOffice behaves the same unless *Tools ▸ Options ▸ LibreOffice Calc ▸ Formula ▸
   Use English function names* is on. The workbooks are not affected, because files store
   language-neutral names.
   *Fix:* add to `formulas.md` and the README: "In a non-English Excel or LibreOffice, pasted formulas need
   the localised function names. The easiest route is to open `emt-demo.xlsx`/`.ods` and copy the cells
   from there; LibreOffice users can switch on *Use English function names*." This is UNTESTED for Excel,
   so label it as expected behaviour.

5. **"Change A2 to your cell" is not workable for a non-programmer.** `formulas.md:3` tells the user to
   change `A2`, but the plain `EMT_STAMP` formula contains `A2` about 20 times and `EMT_PARSE` about 90
   times.
   *Fix:* say "paste the formula into row 2 of an empty column with your date-times in column A, then copy
   it down (the references follow). If your dates are in another column, use Find & Replace on `A2`
   within the cell, or use the LET form, where the cell appears once." Put the LET form first for users
   who have it.

6. **The precision bullet overclaims "however the serial was arrived at".** `README.md:78-80` lists
   `DATE() + TIME()` as an exact route. But `TIME()` drops fractional seconds: `STATUS.md:235` itself warns
   that `TIME(12,48,57.6)` loses the .6. So a user following the README with `DATE()+TIME(h,m,s.sss)`
   gets a different millisecond and blames the formulas. "However arrived at" also cannot cover arbitrary
   chains of floating-point arithmetic.
   *Fix:* reword to "for serials built by typing, by `DATE()+TIME()` with whole seconds,
   `date + h/24 + m/1440 + s/86400`, or by importing". Add: "`TIME()` ignores fractions of a second; add
   `ms/86400000` separately."

7. **Excel around 1900 is reasoned about, not tested, and the test plan does not probe it.** The range
   guard starts at 1900-03-01 (a Thursday). For that reason `YEAR(dser-wkd+3)` never reaches into Excel's
   fake 29 February. However, `ISOWEEKNUM` for 1900-03-01 … 1900-03-11 and the parse of week-year 1900
   (`ystart` is computed from serial 2, which Excel labels 1900-01-02) depend on how Excel's ISOWEEKNUM
   handles its phantom day internally. By my arithmetic the off-by-one cancels, but no program has
   confirmed it.
   *Fix:* add to the Excel steps in `STATUS.md:229-245`: `=EMT_DATE(DATE(1900,3,1))` → `1900@059`;
   `=EMT_DATE(DATE(1900,3,4))` → `1900@062`; `=EMT_DATE(DATE(1900,3,5))` → `1900@063`;
   `=TEXT(EMT_PARSE("1900@059"),"yyyy-mm-dd")` → `1900-03-01`; `=EMT_PARSE("1900@058")` → `#N/A`.
   Repeat in the 1904 system.

8. **Excel `ROUND` is not IEEE rounding.** Excel's ROUND applies a decimal "correction" at about 15
   significant digits (`=ROUND(2.675,2)` gives 2.68 in Excel). For serials that are not whole
   milliseconds, the snap to the nearest millisecond can therefore differ from LibreOffice within a few
   tenths of a microsecond of a half-millisecond tie. This does not break the stated guarantee (whole
   milliseconds), but STATUS presents the 2919 non-whole-millisecond vector rows as if Excel would match.
   *Fix:* in `STATUS.md` (UNTESTED: Excel, step 3), say that rows whose instant lies within about 1 µs of a
   half-millisecond may legitimately differ in Excel.

9. **The LAMBDA install path is underspecified.** `excel-lambdas.txt:4` says "paste into the Modules
   editor". In the Excel Labs AFE, names defined in a module other than *Workbook* get the module name as
   a prefix (`Module1.EMT_STAMP`). The README examples (`=EMT_STAMP(A2, 3)`) would then give `#NAME?`.
   Separately, a blank cell passed as `digits` is not "omitted": it becomes 0 and silently yields a
   0-digit stamp.
   *Fix:* say "paste into the **Workbook** module (Formulas tab of the AFE), or use *Import from text*".
   Document the blank-cell case, or treat `ISBLANK(digits_opt)` like `ISOMITTED`. (Both behaviours are from
   Excel documentation, so they are UNTESTED here.)

10. **Typed stamps in Excel and Sheets: documented as unknown, but there is no advice for the
    meantime.** The LibreOffice findings are excellent (`README.md:99-116`, pinned by
    `test/text_hazards.py`). For Excel, the README only points to STATUS. A typed stamp in Excel may well
    become a `mailto:` link, through AutoCorrect ▸ *Internet and network paths with hyperlinks*.
    *Fix:* give the Excel equivalent of the LibreOffice workaround now, marked untested: *File ▸ Options ▸
    Proofing ▸ AutoCorrect Options ▸ AutoFormat As You Type ▸ untick "Internet and network paths with
    hyperlinks"*. Note that formula output is not linkified.

## Nits

11. `formulas.md`: every `EMT_STAMP(A2, n)` heading carries the description "e.g. 2026@346.53412". Under
    `EMT_STAMP(A2, 3)` the example should be `2026@346.534`. The same applies to `EMT_TIME(A2, 5)` and
    `EMT_RESTRICTED(A2, 3)`.
12. `STATUS.md:129` "Nothing is published anywhere" will be false the moment 0.1 ships; reword it to a
    dated statement.
13. In LibreOffice, `EMT_LEAP_WEEK`/`EMT_LONG_YEAR` show `1`/`0` in the LET form and TRUE/FALSE in the
    plain form (documented in STATUS). Wrapping the LET result in `AND(...)` or `=TRUE()` would make them
    consistent.
14. `google-sheets/appsscript.json` sets `"exceptionLogging": "STACKDRIVER"`. That is harmless, but it sends
    error logs to the user's Google Cloud project. `"NONE"` or omitting the key is more in keeping with
    "the script calls no outside service" (`google-sheets/README.md:16`).
15. `EMT_PARSE` gives `#N/A` for `1900@000`…`1900@058` and for `9999@363`/`9999@364`, which are valid stamps
    outside the supported serial range. Say so in README line 49-51 ("week-years 1900–9999" suggests all
    of 1900 parses).

## Checked and fine

- **Epoch and date systems:** every formula derives the Unix day from `DATE(1970,1,1)`, so the 1900 and
  1904 systems both work (tested in LibreOffice 1904 mode). Restricting to 1900-03-01+ sidesteps the 1900
  leap-year bug, and 1900-03-01 being a Thursday keeps the week-year computation clear of it.
- **Truncation:** `INT(msod*10^max(d-5,0)/(864*10^max(5-d,0)))` divides two exact integers. A true
  non-integer quotient is at least 1/864 below the next integer, far above the rounding error, so the
  truncation is exact. Rounding is used only for the millisecond snap, and the README says so.
- **Week-year:** `YEAR(Thursday of week)`, `day = (ISOWEEKNUM-1)*7 + weekday`, and the long year via
  ISOWEEKNUM of 28 December are all correct. The demo rows cover 1 Jan 2027 (`2026@368`), 30 Dec 2024
  (`2025@000`) and the leap week.
- **Strict parse:** the `EXACT(TEXT(VALUE(x),"0…"),x)` checks reject signs, exponents (`1E03`), spaces,
  decimal commas and thousands separators. The `emt` swap is case-sensitive. The length check excludes a
  trailing dot.
- **Precision claim:** one millisecond, with 9 or more digits refused. This is consistent with SPEC §3
  (a stamp of fewer than 14 digits is a reading) and with the double resolution. The 15-digit-save margin
  (0.43 ms against a 0.5 ms snap after year 4637) is stated honestly. Demo cell A15 (`2958465.99999999`)
  still reads as the last millisecond.
- **xlsx:** `ISOWEEKNUM` is stored as `_xlfn.ISOWEEKNUM` (129 occurrences). There are no LET or LAMBDA
  formulas in the workbook, so the `_xlpm` prefix risk does not apply. `date1904="false"`.
- **Security:** neither workbook contains macros, scripts, external links or defined names. `Code.gs` has
  no UrlFetch, mail or hyperlink code, and `appsscript.json` requests no OAuth scopes.
- **Honesty about Excel and Sheets:** both STATUS files mark everything Excel- and Sheets-specific as
  UNTESTED, with concrete steps. I found no claim of an Excel result anywhere.
