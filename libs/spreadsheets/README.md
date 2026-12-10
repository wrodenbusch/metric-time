# Earth Metric Time for spreadsheets

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of the
UTC day that has elapsed, as in `2026@346.534`. This directory gives you formulas that turn a spreadsheet
date-time into EMT and back, for LibreOffice Calc, Excel and (in `google-sheets/`) Google Sheets.

| You have | Use | File |
|---|---|---|
| LibreOffice Calc, or any Excel from 2013 | plain formulas, pasted into a cell | [`formulas.md`](formulas.md) |
| Excel 365 | named functions `EMT_STAMP(A2, 3)` … (LAMBDA) | [`excel-lambdas.txt`](excel-lambdas.txt) |
| Either, and you want to look first | a ready-made workbook | [`workbook/emt-demo.ods`](workbook/emt-demo.ods), [`workbook/emt-demo.xlsx`](workbook/emt-demo.xlsx) |
| Google Sheets | custom functions (Apps Script) | [`google-sheets/`](google-sheets/) — see its own README and STATUS |

## Five lines

With a **UTC** date-time in `A2` (say 2026-12-10 12:48:57.6) and the LAMBDA names installed:

```
=EMT_STAMP(A2, 3)      2026@346.534        the stamp, as text
=EMT_TIME(A2)          534emt              the time alone
=EMT_WEEK_YEAR(A2)     2026                =EMT_DAY(A2) gives 346, =EMT_WEEKDAY(A2) gives 3 (Thursday; 0 = Monday)
=EMT_MJD(A2, 3)        mjd61384.534        the Modified Julian Date
=EMT_PARSE("2026@346.534")                 back to a date-time serial (format the cell as a date-time)
```

Without LAMBDA, copy the formula of the same name from `formulas.md` (they are long but self-contained),
or the shorter `LET` form at the end of that file (Excel 365, LibreOffice 24.8 or later).

## The functions

`serial` is a date-time cell in UTC. `digits` is the number of fraction digits.

| Function | Result | Example |
|---|---|---|
| `EMT_STAMP(serial, digits = 5)` | stamp text; digits 0–8 | `2026@346.53412` |
| `EMT_DATE(serial)` | date text | `2026@346` |
| `EMT_TIME(serial, digits = 3)` | time alone; digits 3–8 | `534emt`, `534.12emt` |
| `EMT_MJD(serial, digits = 5)` | Modified Julian Date text | `mjd61384.53412` |
| `EMT_RESTRICTED(serial, digits = 5)` | the form for places where `@` is forbidden | `2026emt346.53412` |
| `EMT_WEEK_YEAR(serial)` | the week-year | `2026` |
| `EMT_DAY(serial)` | day of the week-year, from 0 | `346` |
| `EMT_WEEKDAY(serial)` | 0 = Monday … 6 = Sunday | `3` |
| `EMT_WEEK(serial)` | week of the week-year, from 0 | `49` |
| `EMT_QUARTER(serial)` | 0–3; 4 = the leap week | `3` |
| `EMT_LEAP_WEEK(serial)`, `EMT_LONG_YEAR(serial)` | TRUE / FALSE | |
| `EMT_MJD_DAY(serial)`, `EMT_MILLIDAYS(serial)` | whole numbers | `61384`, `534` |
| `EMT_PARSE(text)` | stamp or restricted form → serial | |

Every function returns `#N/A` for a date outside **1900-03-01 … 9999-12-31**, for a digit count it does not
support, and (`EMT_PARSE`) for anything that is not exactly a stamp: other separators, spaces, a day that
does not exist in that year (`2025@364`), more than 8 fraction digits.

## The year is the week-year, not the calendar year

The year in a stamp is the ISO 8601 week-numbering year. It differs from the calendar year on a few days
around most New Years: **1 January 2027 is `2026@368`**, and 30 December 2024 is already `2025@000`.
That is why the function is called `EMT_WEEK_YEAR` and there is no `EMT_YEAR`: never combine it with
`YEAR(A2)`, and never build a stamp from `YEAR()` yourself. Days, weeks, weekdays and quarters count from 0.

The spreadsheet's own functions agree with these as follows: `EMT_WEEK = ISOWEEKNUM(A2) - 1`,
`EMT_WEEKDAY = WEEKDAY(A2, 3)`, `EMT_DAY = (ISOWEEKNUM(A2) - 1) * 7 + WEEKDAY(A2, 3)`. `WEEKNUM` and
`YEAR` do **not** agree.

## Your date-times must be UTC

EMT has no time zones: the formulas read the cell as UTC. A spreadsheet date-time carries no zone, and
`NOW()` is your computer's local time. Convert first, e.g. `=EMT_STAMP(NOW() - 2/24, 3)` at UTC+2.

## Precision: one millisecond, and how the formulas get there

A spreadsheet date-time is a binary floating-point number of days. Near today's dates it is only precise
to about 0.6 microseconds, and a time that should be exactly `.534` of a day is routinely stored as
`.53399999…`: the obvious formula `INT(fraction * 1000)` gives the wrong milliday for 400 of the 1000
millidays of a day (measured). Therefore every formula here first **snaps the serial to the nearest whole
millisecond** (`ROUND(serial * 86400000, 0)`) and then works in exact integer arithmetic, truncating —
never rounding — to the digits you ask for. What that guarantees, and no more:

- An instant that is a whole number of milliseconds gives exactly the right fields and the right stamp at
  0 to 8 digits, however the serial was arrived at (`date + h/24 + m/1440 + s/86400`, `DATE() + TIME()`,
  typed in, imported).
- Any other instant is treated as the nearest millisecond. Sub-millisecond time does not exist here.
- One millisecond is about 1.16 × 10⁻⁸ day, so **8 digits** distinguish every millisecond and more digits
  would be invention; the formulas refuse more than 8.
- `EMT_PARSE` returns the earliest whole millisecond inside the interval the text names (the rule of the
  specification, applied at millisecond resolution), so `EMT_STAMP(EMT_PARSE(text), n)` gives the text
  back for every stamp these formulas can produce, and a millisecond survives a round trip through 8 digits.
- Saving a workbook keeps 15 significant digits of a number (measured with LibreOffice for both `.ods`
  and `.xlsx`). Whole-millisecond instants survive that, for every date up to 9999.

## Date systems and the year 1900

- The formulas find the epoch through `DATE(1970,1,1)`, so they are the same in the 1900 and the 1904 date
  system (tested in LibreOffice with the 1904 setting).
- Excel pretends that 29 February 1900 existed, so its serials before 1900-03-01 are one day off and its
  weekdays there are wrong; LibreOffice has no such day. The formulas refuse everything before 1900-03-01
  in both programs, so that both always give the same answer. (LibreOffice could go back to 1582; Excel
  cannot represent earlier dates at all.)

## Stamps in cells: what the spreadsheet does to them

A stamp looks like an e-mail address to software. What was observed, with a real keyboard, in LibreOffice
Calc with its default settings:

- **Typing `2026@346.534` turns the cell into a `mailto:` hyperlink.** The characters are kept, but a click
  opens the mail program. Formatting the cell as Text beforehand does not prevent it. Switching off
  *Tools ▸ AutoCorrect Options ▸ Options ▸ URL Recognition* does.
- AutoInput completes `2026@346` to a longer stamp already in the column (`2026@346.534`) when you press
  Enter. Switch off *Tools ▸ AutoInput*, or press Delete before Enter.
- AutoCorrect capitalises `mjd61384.534` to `Mjd61384.534`, which is no longer valid.
- `.534` (a clock face) becomes the number 0.534 unless the cell is formatted as Text.
- Stamps that arrive by **formula, CSV import or copy-paste as values are left alone**: text, unchanged, no link.

So: let formulas produce stamps (`EMT_STAMP`), import them, or paste them; if you must type them, turn
URL recognition and AutoInput off for that sheet. Keep the real date-time in its own column and treat the
stamp as a derived column. Excel has the same kinds of features; see `STATUS.md` for what is expected
there and has not been tested.

## Regenerating and testing

`python3 gen/emt_formulas.py` rewrites `formulas.md` and `excel-lambdas.txt` from the single definition in
`gen/emt_formulas.py`. `test/run.sh` checks everything against `vectors/vectors.json` in a real LibreOffice
(docker); `test/run.sh --workbook` also rebuilds the two workbooks. `STATUS.md` says exactly what that covers.
