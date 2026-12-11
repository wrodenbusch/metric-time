# Changelog — EarthMetricTime.jl

Nothing has been released; versions below describe the state of the repository.

## Unreleased (0.1.0)

### SPEC draft 7
- Decidays (`dd`) and centidays (`cd`): `parseduration` accepts them and `formatduration` writes them
  with `unit=:dd` / `unit=:cd`. The default output (days, three decimals) is unchanged.
- Unit constants `DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` (`Dates.Nanosecond`) and `UNITS`.
- Durations in words: `durationwords` (`style=:short`, "2 centi"; `style=:formal`, "2 centidays";
  `unit=:auto` or a unit symbol; `precision`) and strict `parsedurationwords` / `tryparsedurationwords`.
- Moons: `moon` (1–13) and `day_of_moon` (1–28) in `labels` and as instant properties (`nothing` in
  the leap week); `words(t; style=:moon)` gives "moon 13, day 11, 2026", read back by `parsewords`.
- `SPEC_VERSION == "1.0-draft7"`.
- Command line: `words -style moon`; the batch `duration` request accepts `dd` and `cd`.

### SPEC draft 6
- 1-based display labels `iso_week`, `iso_weekday`, `quarter_number`, `week_of_quarter`,
  `weekday_name`; `labels`, `ordinal`.
- Dates in words: `words` (styles `:day`, `:quarter`, `:season`, `:year`, `:week`, `:display`) and strict
  `parsewords` / `tryparsewords`.
- Recurrences: `nthweekdayofquarter`, `nthweekdayofyear`, `nextquarterly`.
- `[compat]` bounds for the test dependencies; licence texts (MIT OR Apache-2.0) in the package.

### Earlier
- `EMTInstant` (`Int128` nanoseconds), stamps, MJD, times of day, durations, spoken form, strict
  parsing, `Dates` adapters and the `TimesDates` extension (SPEC drafts 1–5).
