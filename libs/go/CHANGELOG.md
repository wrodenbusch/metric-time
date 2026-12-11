# Changelog — Go (`earthmetrictime.org/go/emt`, `emtpgx`, `emtgorm`)

All notable changes to the Go modules. The project follows semantic versioning; before 1.0 a minor
release may change the API. Release tags are `libs/go/vX.Y.Z`, `libs/go/emtpgx/vX.Y.Z` and
`libs/go/emtgorm/vX.Y.Z` (see [RELEASING.md](RELEASING.md)).

## 0.1.0 — unreleased

First release, implementing specification 1.0 draft 7 (`emt.SpecVersion`).

- `emt.Instant`: conversion to and from `time.Time`, Unix nanoseconds (`int64` or `*big.Int`) and
  Unix days, covering week-years −999,999,999 to 999,999,999; every EMT field; all written forms of
  SPEC §3 with strict parsing; text, JSON, `database/sql`, `slog` adapters; spoken English times.
- Draft 6 (SPEC §3a): 1-based display labels (`Labels`, `DayLabels`), dates in words in six styles
  (`Words`), strict `ParseWords`, and the recurrences `NthWeekdayOfQuarter`, `NthWeekdayOfYear`,
  `NextQuarterly`.
- Draft 7 (SPEC §3b): `Deciday` and `Centiday` join the `Day`, `Milliday` and `Microday` constants;
  `dd` and `cd` are read by `ParseDuration` and written with the `Decidays`/`Centidays` units;
  durations in words (`DurationWords` with `DurationShort` "2 centi" or `DurationFormal`
  "2 centidays", `AutoUnit`), strict `ParseDurationWords`/`ParseBigDurationWords`.
- Draft 7 (SPEC §3a): optional four-week moons — `Labels.Moon` and `Labels.DayOfMoon`, the
  `StyleMoon` words style ("moon 13, day 11, 2026") and its reading in `ParseWords`.
- Parse errors are a `*ParseError` naming the input and wrapping `ErrSyntax` or `ErrRange`.
  Unknown `Form`, `Unit` or `Style` arguments return `ErrStyle`.
- `Scan` also reads SQL and RFC 3339 timestamp text, as returned by MySQL without `parseTime` and
  by SQLite.
- `emtpgx` (pgx v5) and `emtgorm` (GORM) adapter modules, Go 1.25+, with licence texts included.
- `cmd/emt` command-line tool: `now`, `format`, `parse`, `time`, `fields`, `words`, `readwords`
  and a tab-separated `batch` protocol shared with the C++ and Rust tools.
