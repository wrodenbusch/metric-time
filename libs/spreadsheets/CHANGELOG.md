# Changelog

All notable changes to the Earth Metric Time spreadsheet formulas (`formulas.md`,
`excel-lambdas.txt`, the demo workbooks) and the Google Sheets script (`google-sheets/Code.gs`).

## 0.1.0 (unreleased)

First release, implementing Earth Metric Time SPEC 1.0 draft 7.

Formulas (LibreOffice Calc, Excel 2013+; LAMBDA definitions for Excel 365):

- Stamps, date, time alone, MJD and the restricted form, at 0–8 digits; the fields (week-year, day,
  0-based week, weekday and quarter, leap week, long year, MJD day, millidays); strict `EMT_PARSE`.
- 1-based display labels: `EMT_ISO_WEEK`, `EMT_ISO_WEEKDAY`, `EMT_QUARTER_NUMBER`,
  `EMT_WEEK_OF_QUARTER`, `EMT_WEEKDAY_NAME`; moons `EMT_MOON` and `EMT_DAY_OF_MOON` (draft 7).
- Dates in words, `EMT_WORDS`, styles `quarter`, `season`, `year`, `week`, `day`, `moon`, `display`.
- Recurrences: `EMT_NTH_WEEKDAY_OF_QUARTER`, `EMT_NTH_WEEKDAY_OF_YEAR`, `EMT_NEXT_QUARTERLY`.
- Durations (draft 7): `EMT_DURATION` in d, dd, cd, md and ud; `EMT_DURATION_WORDS` ("2 centi",
  "2 centidays"); `EMT_UNIT` for the size of each unit.
- Demo workbooks (`.ods`, `.xlsx`) with sheets Demo, Recurrences, Durations, Parse and Formulas.

Google Sheets (Apps Script): all of the above as custom functions, plus strict reading of every
written form (`EMT_PARSE_WORDS`, `EMT_PARSE_DURATION`, `EMT_PARSE_DURATION_WORDS`), the unit
constants `EMT.DAY` … `EMT.MICRODAY` as BigInt nanoseconds, and the spoken form.

Dual-licensed MIT OR Apache-2.0.
