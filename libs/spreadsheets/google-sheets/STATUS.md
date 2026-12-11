# Status — libs/spreadsheets/google-sheets

**UNTESTED inside Google Sheets.** The JavaScript in `Code.gs` was executed and tested under Node 22; it has
never been run by Apps Script, and no spreadsheet has ever called these functions. Everything about the
behaviour of Sheets itself in this directory comes from documentation and memory, not from observation.

## What was run

`node --test libs/spreadsheets/google-sheets/test/emt.test.js` (Node 22.21.1, no npm dependencies): **25 tests,
25 pass, 0 skipped.** The tests `require` the shipped `Code.gs` unchanged, so the file a user pastes is the
file that was tested. They read the whole of `vectors/vectors.json` (specification 1.0 draft 7), with every
section size pinned.

- **Core logic (`EMT` object, BigInt nanoseconds):** all **6576** instants field-for-field and in all fourteen
  written forms, none skipped; `parse_ok` 29; `parse_bad` 41 rejected; `parse_url_ok` 3; `time_ok` 9; `time_bad`
  17 rejected; `years` 863; `plus_years` 9 (clamp and strict); `durations` 9; `roundtrip` 407 × 3 precisions;
  `duration_ok` 27 (including `dd` and `cd`); `duration_bad` 26 rejected; `duration_roundtrip` 200 × 5 forms; `spoken` 1000.
- **Draft 6 (SPEC §3a), core logic:** `words` all **377** rows: the six 1-based labels, all six written styles,
  the default style, and strict reading of the five readable forms back to the same day (1885 readings, plus
  "Autumn" for every Q4 row); `words_bad` all **17** refused, plus 13 refusals of our own; `recur_quarter` **60**;
  `recur_year` **25**; `next_quarterly` all **60** at nanosecond resolution; argument errors for every recurrence.
- **Draft 7:** `units` 5 (the BigInt constants, `EMT.UNITS` and `EMT_UNIT`); `duration_units` 52 rows × 6 forms
  (formatting in `dd` and `cd` and reading back); `duration_words` 50 rows × all 14 forms, each read back and,
  where not `auto`, formatted again to the same words, and through `EMT_DURATION_WORDS` wherever a number of days
  holds the duration exactly; `duration_words_ok` 19; `duration_words_bad` 24 rejected; `moons` 377 (labels,
  the moon style, reading it back, and `EMT_MOON`, `EMT_DAY_OF_MOON`, `EMT_WORDS(…, "moon")` on `Date`s);
  `moons_bad` 14 rejected.
- **Draft 6, custom functions:** the label functions, `EMT_WORDS` in every style and `EMT_PARSE_WORDS` on all
  377 `words` rows (as `Date`s at 18:00 UTC; none is outside the range of a `Date`); `EMT_NTH_WEEKDAY_OF_QUARTER`
  and `EMT_NTH_WEEKDAY_OF_YEAR` on all 85 recurrence rows; `EMT_NEXT_QUARTERLY` on all 60 `next_quarterly` rows
  with the instant floored to the millisecond (0 rows skipped: the flooring never changes the answer), plus
  "strictly after" on the day itself, the leap week, ranges and errors.
- **Custom functions called with `Date` arguments** (what Apps Script passes for a date-time cell): all **6576**
  instants. A `Date` has millisecond resolution and a range of ±8.64 × 10^15 ms: **0 rows are outside the range**;
  **2767 rows are whole milliseconds**. For the other 3809 the test passes the instant floored to the millisecond
  and compares the fields and every form of five digits or fewer (which that flooring cannot change); the
  nine-digit stamp is compared on the 2767 whole-millisecond rows only.
- **`EMT_PARSE` at millisecond resolution:** on all 1221 round-trip cases the result equals the earliest
  millisecond inside the written interval, else the floor of its start, with the expected value derived in the
  test from the written digits (not by truncating the nanosecond result); both branches occur.
  `EMT_PARSE(EMT_STAMP(date, 8))` returns the same `Date` on all 6576 rows.
- **Wrappers:** single values, 2-D ranges in and out, blank cells, serial-number input, stamp-text input,
  result types, and 21 error cases (bad digits, invalid dates, non-stamps, out-of-range values, a bad cell in a
  range, wrong units).
- **Naming and help:** no `EMT_YEAR`; each of the 40 public functions has a JSDoc block with `@customfunction`;
  helper functions end in `_` (private to Apps Script); the source is pure ASCII.
- **SPEC §4:** `EMT_IS_STAMP` recognises `2026@346.534`, `2026@046.534` and `2026@100.5` and does not claim
  ordinary addresses; the script has no mail, URL-fetch or hyperlink code.

## Not verified (needs a Google account and a spreadsheet)

1. That Apps Script (V8 runtime) loads the file at all: BigInt literals (`0n`) and `**` on BigInt are used.
2. **Time-zone conversion of date-time cells.** The README states that a cell is converted to a `Date` using
   the spreadsheet time zone and recommends setting both spreadsheet and script time zones to UTC. Which of the
   two settings governs the conversion was not observed.
3. What a custom function really receives for: a duration-formatted cell (assumed a `Date`, hence the advice to
   use `N(cell)` — also unverified), a date-only cell, a time-only cell, a blank cell passed singly (assumed `""`).
4. That a `Date` returned by `EMT_PARSE` is shown as a date-time without setting the cell format, and with what
   precision (Sheets displays milliseconds only with a custom format such as `yyyy-mm-dd hh:mm:ss.000`).
5. The help pop-ups generated from the JSDoc, and the 30-second custom-function time limit on large ranges.
6. How often `EMT_NOW()` recalculates.
7. Whether Sheets auto-links or otherwise decorates `2026@346.534` typed into a cell (as an e-mail address or a
   people chip). From memory, Sheets links text it takes for an e-mail address or URL in a general-format cell
   and does not in a plain-text cell; `2026@346.534` has no letters in its "domain", so it may or may not be
   matched. **Unverified.** Text *returned by a formula* is not linkified.

### Steps to check it

1. New spreadsheet → File → Settings → Time zone: `(GMT+00:00) GMT`. Extensions → Apps Script → paste
   `Code.gs` → Project Settings → Time zone GMT, tick "Show appsscript.json", confirm `"runtimeVersion": "V8"` → save.
2. Enter and compare:

   | Cell | Enter | Expect |
   |---|---|---|
   | A2 | `2026-12-10 12:48:57.600` (format: Date time) | |
   | B2 | `=EMT_STAMP(A2, 3)` | `2026@346.534` |
   | C2 | `=EMT_TIME(A2)` | `534emt` |
   | D2 | `=EMT_MJD(A2, 3)` | `mjd61384.534` |
   | E2 | `=EMT_WEEK_YEAR(A2)` | `2026` |
   | F2 | `=EMT_DAY(A2)` | `346` |
   | G2 | `=EMT_WEEKDAY(A2)` | `3` (Thursday) |
   | H2 | `=EMT_PARSE("2026@346.534")` (format: `yyyy-mm-dd hh:mm:ss.000`) | `2026-12-10 12:48:57.600` |
   | I2 | `=EMT_DATE(DATE(2027,1,1))` | `2026@368` |
   | J2 | `=EMT_SPOKEN(A2)` | `five thirty-four E M T` |
   | K2 | `=EMT_STAMP(A2+0.5, 3)` | `2026@347.034` |
   | L2 | `=EMT_PARSE_DURATION("62.5md")` | `0.0625` |
   | M2 | `=EMT_DURATION(0.0625, "md", 1)` | `62.5md` |
   | N2 | `=EMT_PARSE("2025@364")` | `#ERROR!` (2025 is a short year) |
   | O2 | `=EMT_WORDS(A2)` | `the 11th Thursday of Q4 2026` |
   | P2 | `=EMT_WORDS(A2, "display")` | `Thursday · week 50 · Q4` |
   | Q2 | `=EMT_DATE(EMT_PARSE_WORDS("the 1st Thursday of Spring 2026"))` | `2026@094` |
   | R2 | `=EMT_DATE(EMT_NEXT_QUARTERLY(A2, 3, 1))` | `2027@014` |
   | S2 | `=EMT_QUARTER_NUMBER(DATE(2026,12,28))` | empty (the leap week has no quarter) |
   | T2 | `=EMT_WORDS(A2, "moon")` | `moon 13, day 11, 2026` |
   | U2 | `=EMT_DURATION_WORDS(30/1440)` | `2 centi` |
   | V2 | `=EMT_PARSE_DURATION_WORDS("2 centidays")` | `0.02` |
   | A3:A5 | three more date-times; B3: `=EMT_STAMP(A3:A5, 3)` | three stamps, spilling down |

3. Change the spreadsheet time zone to `America/Chicago`: B2 should become `2026@346.784` and C2 `784emt`
   (12:48:57.6 read as Chicago time is 18:48:57.6 UTC), while K2 — a number, always read as UTC — changes by
   the same amount only if Sheets passes `A2+0.5` as a date rather than a number. Record what happens; the
   README's "Time zones" section should be corrected to match.
4. Type `2026@346.534` into a general-format cell and into a plain-text cell and note whether either is linked.

## Notes

- Week-years in parsed text are limited to nine digits; `EMT_PARSE` results must also fit a JavaScript `Date`.
- Numbers of days passed to `EMT_DURATION`, and serial numbers, are taken to the nearest millisecond: this is a
  conversion from the sheet's floating-point number, not an EMT fraction, which is always truncated.
- Licensed under MIT OR Apache-2.0; see LICENSE-MIT and LICENSE-APACHE (copies of the files in
  `libs/spreadsheets/`). The notice and the project URL are in the header of `Code.gs`. `package.json` exists
  only so that `npm test` works; it has no dependencies, is marked private, and carries the licence field.
- `appsscript.json` no longer sets `exceptionLogging`, so errors are not sent to a Google Cloud project.
- Nothing is published: the script is installed by pasting `Code.gs` (as of 2026-12-10 there is no
  Marketplace add-on, and none is planned for 0.1).
- Nothing here sets a clock; `EMT_NOW` only reads it.
