# Earth Metric Time for Google Sheets

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of the
UTC day elapsed, as in `2026@346.534`. This Apps Script file adds custom functions (`EMT_STAMP`,
`EMT_PARSE`, …) that convert between a sheet's date-times and EMT.

## Install

1. In the spreadsheet: **Extensions → Apps Script**.
2. Replace the contents of `Code.gs` with this directory's [`Code.gs`](Code.gs) and save.
3. Set the time zones to UTC (see "Time zones" below): **File → Settings → Time zone → (GMT+00:00) GMT**
   in the spreadsheet, and in the script editor **Project Settings → Time zone**, or use this directory's
   `appsscript.json` (it says `"timeZone": "Etc/UTC"` and `"runtimeVersion": "V8"`).
4. Back in the sheet, type `=EMT_STAMP(A2)`.

Nothing is installed from a marketplace and the script calls no outside service.

## Example

```
A2: 2026-12-10 12:48:57.600        (a date-time cell)
=EMT_STAMP(A2; 3)                  2026@346.534
=EMT_TIME(A2)                      534emt
=EMT_WEEK_YEAR(A2) & " / " & EMT_DAY(A2)      2026 / 346
=EMT_WORDS(A2)                     the 11th Thursday of Q4 2026
=EMT_WORDS(A2; "display")          Thursday · week 50 · Q4
=EMT_WORDS(A2; "moon")             moon 13, day 11, 2026
=EMT_DURATION_WORDS(30/1440)       2 centi                   (30 minutes; =EMT_DURATION(30/1440; "cd"; 2) gives 2.08cd)
=EMT_PARSE("2026@346.534")         2026-12-10 12:48:57.600   (format the cell as date-time)
```

(Use `,` instead of `;` between arguments if your locale does.) Every function also takes a range and
returns a range of the same shape: `=EMT_STAMP(A2:A100; 3)`. Blank cells stay blank.

## `EMT_WEEK_YEAR`, never a plain year

The year number is the ISO 8601 week-numbering year. It differs from the calendar year on a few days
around most New Years: 1 January 2027 is `2026@368`. There is deliberately **no `EMT_YEAR`**, and
`EMT_WEEK_YEAR(A2)` is not `YEAR(A2)`; the matching built-in is `ISOWEEKNUM`'s year, in UTC. Day
numbers count from 0 (the stamp says how many days have passed). Weeks, weekdays and quarters exist
twice: counted from 0 for arithmetic (`EMT_WEEK`, `EMT_WEEKDAY` with 0 = Monday, `EMT_QUARTER`) and
counted from 1 for display, the way people say them (`EMT_ISO_WEEK` = the ISO week number,
`EMT_ISO_WEEKDAY` with 1 = Monday, `EMT_QUARTER_NUMBER` 1–4, `EMT_WEEK_OF_QUARTER` 1–13). The leap week
(days 364–370 of a long year) belongs to no quarter.

## Functions

`datetime` is a date-time cell, a range of them, a serial day number, or text holding a stamp.
`digits` is the number of fraction digits (fractions are truncated, never rounded).

| Function | Result | Example |
|---|---|---|
| `EMT_STAMP(datetime, [digits=5])` | stamp, text | `2026@346.53412` |
| `EMT_DATE(datetime)` | date, text | `2026@346` |
| `EMT_TIME(datetime, [digits=3])` | time alone, text (digits ≥ 3) | `534emt`, `534.12emt` |
| `EMT_MJD(datetime, [digits=5])` | Modified Julian Date, text | `mjd61384.53412` |
| `EMT_WEEK_YEAR(datetime)` | number | `2026` |
| `EMT_DAY(datetime)` | number, from 0 | `346` |
| `EMT_WEEKDAY(datetime)` | number, 0 = Monday | `3` |
| `EMT_WEEK(datetime)` | number, from 0 | `49` |
| `EMT_QUARTER(datetime)` | number 0–3; 4 = the leap week | `3` |
| `EMT_ISO_WEEK(datetime)` | number, from 1 (the ISO week) | `50` |
| `EMT_ISO_WEEKDAY(datetime)` | number, 1 = Monday | `4` |
| `EMT_QUARTER_NUMBER(datetime)` | number 1–4; empty in the leap week | `4` |
| `EMT_WEEK_OF_QUARTER(datetime)` | number 1–13; empty in the leap week | `11` |
| `EMT_WEEKDAY_NAME(datetime)` | English name | `Thursday` |
| `EMT_WORDS(datetime, [style="quarter"])` | the date in words; styles `quarter`, `season`, `year`, `week`, `day`, `moon` (`moon 13, day 11, 2026`), `display` | `the 11th Thursday of Q4 2026`, `the 11th Thursday of Fall 2026`, `the 50th Thursday of 2026`, `Thursday of week 50, 2026`, `2026 day 346`, `Thursday · week 50 · Q4` |
| `EMT_PARSE_WORDS(text)` | date (00:00 UTC) from any of those forms except `display`; strict, `Autumn` accepted for `Fall` | |
| `EMT_NTH_WEEKDAY_OF_QUARTER(week_year, quarter, n, weekday)` | date of e.g. the 3rd Monday of Q1 (n 1–13, or −1…−13 from the end; weekday 1 = Monday) | `2026, 1, 3, 1` → 2026-01-12 = `2026@014` |
| `EMT_NTH_WEEKDAY_OF_YEAR(week_year, n, weekday)` | date of the nth weekday of a week-year (n 1–52/53, or negative) | `2026, 50, 4` → `2026@346` |
| `EMT_NEXT_QUARTERLY(datetime, n, weekday)` | date of the next nth weekday of a quarter strictly after the instant | `A2, 3, 1` → `2027@014` |
| `EMT_LEAP_WEEK(datetime)`, `EMT_LONG_YEAR(datetime)` | TRUE/FALSE | |
| `EMT_MJD_DAY(datetime)` | number | `61384` |
| `EMT_UNIX_MS(datetime)` | Unix milliseconds, number | `1796906937600` |
| `EMT_PARSE(text)` | date-time (stamp, restricted, `%40` or `mjd…` text; strict) | |
| `EMT_PARSE_TIME(text, ["days"\|"ns"])` | fraction of a day (number), or exact ns as text | `0.534` |
| `EMT_IS_VALID(text)`, `EMT_IS_STAMP(text)` | TRUE/FALSE | |
| `EMT_DURATION(days, ["d"\|"dd"\|"cd"\|"md"\|"ud"], [digits=3])` | duration, text | `0.062d`, `2.08cd`, `62.5md` |
| `EMT_PARSE_DURATION(text, ["days"\|"ns"])` | days (number), or exact ns as text; accepts d, dd, cd, md, ud | `0.0625` |
| `EMT_DURATION_WORDS(days, [unit="auto"], [style="short"], [digits=0])` | duration in words: `short` (deci, centi, milli, micro, no plural) or `formal` (decidays, centidays, …); `auto` = the largest unit holding one whole | `2 centi`, `2 centidays`, `0.5 days` |
| `EMT_PARSE_DURATION_WORDS(text, ["days"\|"ns"])` | strict reading of those forms | `"2 centi"` → `0.02` |
| `EMT_UNIT(symbol, ["days"\|"ns"])` | size of `d`, `dd`, `cd`, `md`, `ud` in days, or exact ns as text | `"cd"` → `0.01` |
| `EMT_MOON(datetime)`, `EMT_DAY_OF_MOON(datetime)` | optional four-week moon 1–13 and its day 1–28; empty in the leap week | `13`, `11` |
| `EMT_SPOKEN(datetime or millidays)` | English words | `five thirty-four E M T` |
| `EMT_NOW([digits=5])` | stamp of the current instant | |
| `EMT_RESTRICTED`, `EMT_URL`, `EMT_SHORT`, `EMT_CLOCK` | the other written forms | `2026emt346.534`, `2026%40346.534`, `@346.534`, `.534` |

How each kind of cell value is read:

| Cell value | Read as |
|---|---|
| date-time (Apps Script receives a `Date`) | the instant `Date.getTime()` — see "Time zones" |
| number | a serial day number **in UTC** (day 0 = 1899-12-30), to the nearest millisecond |
| text | an EMT stamp, restricted form or `mjd…` day count, parsed strictly (ISO text is refused) |
| blank | blank |

## Time zones — read this once

EMT has no time zones, but a Sheets date-time cell has no zone either: it is a wall-clock reading. When a
custom function receives it, Apps Script turns it into an instant using a time zone setting (the
spreadsheet's, **File → Settings**; the script project has its own, which should be set the same). So:

- **With the time zones set to UTC/GMT**, a cell showing `2026-12-10 12:48:57.6` is that UTC instant, and
  `EMT_PARSE` results display as UTC. This is the configuration to use.
- **With any other time zone**, the cell is taken as local wall-clock time there. `12:48` in a
  `America/Chicago` spreadsheet is 18:48 UTC, so `EMT_TIME` gives `784emt`, not `534emt`. That is correct if
  the cell really was Chicago time, wrong if you meant it as UTC. `EMT_PARSE` results are shown in that
  zone, and wall-clock times inside a daylight-saving gap or overlap are ambiguous.
- A **number** (a serial, for instance the result of `A2 + 0.5`) is always read as UTC, whatever the
  settings. With non-UTC settings, numbers and date-time cells therefore disagree by the zone offset.

## Precision

- A date-time passed to a custom function carries **milliseconds**, so results are exact to the millisecond
  and no more; digits beyond the eighth of a stamp made from a cell carry no information.
- `EMT_PARSE` returns the earliest millisecond inside the interval the text names (or the start of the
  interval, floored, if it is shorter than a millisecond and contains none). `EMT_PARSE(EMT_STAMP(x; 8))`
  gives `x` back exactly; with fewer digits you get the start of the named interval.
- `EMT_PARSE_TIME` and `EMT_PARSE_DURATION` return ordinary spreadsheet numbers (binary floating point,
  about 15 significant digits); pass `"ns"` for the exact integer as text.
- The units of duration are in the script as BigInt nanoseconds: `EMT.DAY`, `EMT.DECIDAY` (2 h 24 min),
  `EMT.CENTIDAY` (14 min 24 s), `EMT.MILLIDAY` (86.4 s), `EMT.MICRODAY` (0.0864 s), and `EMT.UNITS`.
- Inside the script everything is integer arithmetic (`BigInt` nanoseconds); only the hand-over to and
  from cells uses the sheet's own number and date types.

## Stamps are not e-mail addresses

`2026@346.534` has the shape of `user@host`. The functions return plain text and the script contains no
e-mail or link handling. Keep stamps in cells formatted as **plain text** when typing them by hand, never
feed a stamp column to a mail-merge or e-mail validation rule, and use `EMT_IS_STAMP` to recognise one.
Whether Sheets itself decorates a typed stamp as a link or a people-chip has not been verified here
(see `STATUS.md`). Where `@` is not allowed use `EMT_RESTRICTED`; inside URLs use `EMT_URL`.

See [`STATUS.md`](STATUS.md) for exactly what has and has not been tested.

## Licence

Licensed under either of [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option
(`SPDX-License-Identifier: MIT OR Apache-2.0`). The same notice is at the top of `Code.gs`, so it travels
with the pasted script. Source: https://github.com/wrodenbusch/metric-time (`libs/spreadsheets/google-sheets`).
