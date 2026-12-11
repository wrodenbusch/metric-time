# Earth Metric Time for spreadsheets

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of the
UTC day that has elapsed, as in `2026@346.534`. This directory gives you formulas that turn a spreadsheet
date-time into EMT and back, for LibreOffice Calc, Excel and (in `google-sheets/`) Google Sheets.

| You have | Use | File |
|---|---|---|
| LibreOffice Calc, or any Excel from 2013 | plain formulas, pasted into a cell | [`formulas.md`](formulas.md) |
| Excel 365 | named functions `EMT_STAMP(A2, 3)` … (LAMBDA): paste into the **Workbook** module of the Advanced Formula Environment | [`excel-lambdas.txt`](excel-lambdas.txt) |
| Either, and you want to look first | a ready-made workbook | [`workbook/emt-demo.ods`](workbook/emt-demo.ods), [`workbook/emt-demo.xlsx`](workbook/emt-demo.xlsx) |
| Google Sheets | custom functions (Apps Script) | [`google-sheets/`](google-sheets/) — see its own README and STATUS |

## Five lines

With a **UTC** date-time in `A2` (say 2026-12-10 12:48:57.6) and the LAMBDA names installed:

```
=EMT_STAMP(A2, 3)      2026@346.534        the stamp, as text
=EMT_TIME(A2)          534emt              the time alone
=EMT_WEEK_YEAR(A2)     2026                =EMT_DAY(A2) gives 346 (days elapsed, from 0)
=EMT_WORDS(A2)         the 11th Thursday of Q4 2026      =EMT_WORDS(A2, "display") gives Thursday · week 50 · Q4
=EMT_WORDS(A2, "moon") moon 13, day 11, 2026              the optional four-week moons
=EMT_PARSE("2026@346.534")                 back to a date-time serial (format the cell as a date-time)
```

Durations, with 30 minutes (`=30/1440`, a duration in days) in `B2`:

```
=EMT_DURATION(B2, "cd", 2)     2.08cd         centidays; also "d" (default), "dd", "md", "ud"
=EMT_DURATION_WORDS(B2)        2 centi        the everyday form; "formal" gives 2 centidays
=EMT_UNIT("cd")                0.01           one centiday (14 min 24 s) as a duration in days
```

Without LAMBDA, copy the formula of the same name from `formulas.md`: paste it into row 2 of an empty
column, with your date-times in column A, and copy it down. They are long but self-contained; the `LET`
forms at the end of that file are shorter (Excel 365, LibreOffice 24.8 or later).

In a non-English Excel or LibreOffice, pasted formulas need the localised function names (`WENN` for `IF`,
…) and often `;` between arguments. The easiest route is to open `workbook/emt-demo.xlsx` or `.ods` and copy
the cells from there, because files store language-neutral names; LibreOffice users can instead switch on
*Tools ▸ Options ▸ LibreOffice Calc ▸ Formula ▸ Use English function names*. (Expected behaviour from the
documentation; not tested in Excel.)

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
| `EMT_WEEKDAY(serial)` | 0 = Monday … 6 = Sunday (for arithmetic) | `3` |
| `EMT_WEEK(serial)` | week of the week-year, from 0 (for arithmetic) | `49` |
| `EMT_QUARTER(serial)` | 0–3; 4 = the leap week (for arithmetic) | `3` |
| `EMT_ISO_WEEK(serial)` | week from 1, the ISO week number (for display) | `50` |
| `EMT_ISO_WEEKDAY(serial)` | 1 = Monday … 7 = Sunday | `4` |
| `EMT_QUARTER_NUMBER(serial)` | 1–4; empty text in the leap week | `4` |
| `EMT_WEEK_OF_QUARTER(serial)` | 1–13; empty text in the leap week | `11` |
| `EMT_WEEKDAY_NAME(serial)` | English weekday name | `Thursday` |
| `EMT_WORDS(serial, style = "quarter")` | the date in words; style `"quarter"`, `"season"`, `"year"`, `"week"`, `"day"`, `"moon"` or `"display"` | `the 11th Thursday of Q4 2026`, `the 11th Thursday of Fall 2026`, `the 50th Thursday of 2026`, `Thursday of week 50, 2026`, `2026 day 346`, `moon 13, day 11, 2026`, `Thursday · week 50 · Q4` |
| `EMT_MOON(serial)`, `EMT_DAY_OF_MOON(serial)` | the optional four-week moon (1–13) and its day (1–28); empty text in the leap week | `13`, `11` |
| `EMT_DURATION(duration, unit = "d", digits = 3)` | a duration in days written in units `d`, `dd`, `cd`, `md`, `ud`; truncated toward zero | `0.020d`, `2.08cd` |
| `EMT_DURATION_WORDS(duration, unit = "auto", style = "short", digits = 0)` | a duration in words; `auto` is the largest unit holding one whole; `"short"` (deci, centi, milli, micro — no plural) or `"formal"` | `2 centi`, `2 centidays`, `1 deci`, `0.5 days` |
| `EMT_UNIT(symbol)` | the size of a unit as a duration in days: `d` 1, `dd` 0.1, `cd` 0.01, `md` 0.001, `ud` 0.000001 | `0.01` |
| `EMT_NTH_WEEKDAY_OF_QUARTER(week_year, quarter, n, weekday)` | date of the nth weekday (1 = Monday) of a quarter (1–4); n 1–13, or −1…−13 from the end | `(2026, 1, 3, 1)` → 2026-01-12, `2026@014` |
| `EMT_NTH_WEEKDAY_OF_YEAR(week_year, n, weekday)` | date of the nth weekday of a week-year; n 1–52/53 or negative | `(2026, 50, 4)` → `2026@346` |
| `EMT_NEXT_QUARTERLY(serial, n, weekday)` | date of the next nth weekday of a quarter strictly after the instant | `(A2, 3, 1)` → `2027@014` |
| `EMT_LEAP_WEEK(serial)`, `EMT_LONG_YEAR(serial)` | TRUE / FALSE | |
| `EMT_MJD_DAY(serial)`, `EMT_MILLIDAYS(serial)` | whole numbers | `61384`, `534` |
| `EMT_PARSE(text)` | stamp or restricted form → serial | |

Every function returns `#N/A` for a date outside **1900-03-01 … 9999-12-31**, for an argument it does not
support, and (`EMT_PARSE`) for anything that is not exactly a stamp: other separators, spaces, a day that
does not exist in that year (`2025@364`), more than 8 fraction digits. `EMT_PARSE` therefore also refuses
the valid stamps that name days outside that range: `1900@000` … `1900@058` (January and February 1900)
and `9999@362`, `9999@363` (1 and 2 January 10000). The recurrence functions return a date serial at 00:00
UTC; wrap them in `EMT_DATE` to see the stamp. Reading text back — dates in words, durations such as
`2cd` or "2 centi" — is offered only by the Google Sheets functions (`EMT_PARSE_WORDS`,
`EMT_PARSE_DURATION`, `EMT_PARSE_DURATION_WORDS`), not by these formulas.

**Durations** are numbers of days, as a spreadsheet stores them (a duration cell, or the difference of two
date-times). Like date-times they are taken to the nearest millisecond and then truncated toward zero, never
rounded. Units, as in SPEC §3b: 1 deciday (`dd`, "deci") = 2 h 24 min, 1 centiday (`cd`, "centi") = 14 min
24 s, 1 milliday (`md`, "milli") = 86.4 s, 1 microday (`ud`, "micro") = 0.0864 s. A clock reading such as
`.534` reads digit by digit as 5 deci, 3 centi, 4 milli. `EMT_UNIT` gives each unit as a duration in days,
which is the spreadsheet's own duration type; the exact sizes in integer nanoseconds are
`EMT.DAY` … `EMT.MICRODAY` in the Google Sheets script, or `EMT_UNIT(symbol, "ns")` there.

**Moons** are an optional label for people who want a month-sized unit: 13 moons of four weeks, each
beginning on a Monday (`moon = day / 28 + 1`). The leap week belongs to no moon. Quarters stay the
primary division.

Style names are matched exactly, in lower case (`"Quarter"` gives `#N/A`). In Excel 365 an optional
argument given as an empty cell counts as omitted (it means the default).

## The year is the week-year, not the calendar year

The year in a stamp is the ISO 8601 week-numbering year. It differs from the calendar year on a few days
around most New Years: **1 January 2027 is `2026@368`**, and 30 December 2024 is already `2025@000`.
That is why the function is called `EMT_WEEK_YEAR` and there is no `EMT_YEAR`: never combine it with
`YEAR(A2)`, and never build a stamp from `YEAR()` yourself.

Day numbers count from 0: a day number is a measurement, days elapsed. Weeks, weekdays and quarters are
labels, so for display they count from 1 like every calendar's labels ("week 50", "Q4"): use
`EMT_ISO_WEEK`, `EMT_ISO_WEEKDAY`, `EMT_QUARTER_NUMBER`, `EMT_WEEK_OF_QUARTER` and `EMT_WORDS`. The 0-based
`EMT_WEEK`, `EMT_WEEKDAY` and `EMT_QUARTER` remain for arithmetic.

The spreadsheet's own functions agree with these as follows: `EMT_WEEK = ISOWEEKNUM(A2) - 1`,
`EMT_ISO_WEEK = ISOWEEKNUM(A2)`, `EMT_WEEKDAY = WEEKDAY(A2, 3)`, `EMT_ISO_WEEKDAY = WEEKDAY(A2, 2)`,
`EMT_DAY = (ISOWEEKNUM(A2) - 1) * 7 + WEEKDAY(A2, 3)`. `WEEKNUM` and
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
  0 to 8 digits for serials built by typing, by `DATE() + TIME()` with whole seconds, by
  `date + h/24 + m/1440 + s/86400`, or by importing. `TIME()` ignores fractions of a second: add
  `ms/86400000` separately. Long chains of your own floating-point arithmetic can drift further than
  half a millisecond and are not covered.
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
stamp as a derived column.

Excel has the same kinds of features (not tested here; see `STATUS.md`). Expected: a typed stamp may become
a `mailto:` link through AutoCorrect. To prevent it, untick *File ▸ Options ▸ Proofing ▸ AutoCorrect Options
▸ AutoFormat As You Type ▸ Internet and network paths with hyperlinks*. Stamps produced by a formula are not
turned into links.

## Regenerating and testing

`python3 gen/emt_formulas.py` rewrites `formulas.md` and `excel-lambdas.txt` from the single definition in
`gen/emt_formulas.py`. `test/run.sh` checks everything against `vectors/vectors.json` in a real LibreOffice
(docker); `test/run.sh --workbook` also rebuilds the two workbooks. `STATUS.md` says exactly what that covers.

## Licence

Licensed under either of [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option
(`SPDX-License-Identifier: MIT OR Apache-2.0`). The notice and the project URL are also in the header of
`formulas.md` and `excel-lambdas.txt`, and in the workbooks (row 2 of sheet *Demo* and the file properties),
so they travel with what you copy. Source: https://github.com/wrodenbusch/metric-time (`libs/spreadsheets`).
