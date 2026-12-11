# Changelog

## 0.1.0 (unreleased)

First release, implementing SPEC draft 7 (`vectors.json` spec_version `1.0-draft7`; `spec_version/0`).

- `%EarthMetricTime{}` instants (integer Unix nanoseconds), conversion to and from `DateTime`,
  `NaiveDateTime` and `Date`, and the 0-based fields (`week_year`, `day`, `week`, `weekday`,
  `quarter`, ...).
- Every written form: `stamp/2`, `date/1`, `restricted/2`, `url/2`, `short/2`, `time/2`,
  `clock/2`, `mjd/2`, `spoken/1`, and the strict parsers `parse/1`, `parse_url/1`,
  `parse_time/1`.
- Durations in decimal days: `format_duration/3`, `parse_duration/1`, `add/3`, `diff/2`.
- `plus_years/3` for instants and for `{week_year, day}` dates, with `overflow: :clamp | :error`.
- Draft 6: 1-based display labels (`labels/1`, `iso_week/1`, `iso_weekday/1`,
  `quarter_number/1`, `week_of_quarter/1`, `weekday_name/1`), dates in words (`words/2`,
  `parse_words/1`, `ordinal/1`) and recurrences (`nth_weekday_of_quarter/4`,
  `nth_weekday_of_year/3`, `next_quarterly/3`).
- Draft 7: decidays (`dd`) and centidays (`cd`) in `format_duration/3`, `parse_duration/1` and
  `add/3`; the unit constants `day_ns/0`, `deciday_ns/0`, `centiday_ns/0`, `milliday_ns/0`,
  `microday_ns/0` and `units/0`; durations in words (`duration_words/2`, short "2 centi" and formal
  "2 centidays", and `parse_duration_words/1`); four-week moons (`moon/1`, `day_of_moon/1`, in
  `labels/1`, the `:moon` words style "moon 13, day 11, 2026", read back by `parse_words/1`).
- `String.Chars`, `Inspect` (the shortest exact stamp), the compile-time-checked `~E` sigil,
  `JSON.Encoder`, and optional `Jason.Encoder` and `Ecto.Type` integrations.
- The `emt` escript, including the cross-language `batch` protocol.
