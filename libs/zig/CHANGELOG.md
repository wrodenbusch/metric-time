# Changelog — emt.zig

Nothing has been published yet; 0.1.0 will be the first release.

## 0.1.0 (unreleased)

### SPEC draft 7
- Units of duration: `Unit` gains `.dd` (deciday) and `.cd` (centiday); `parseDuration` reads `dd` and
  `cd`, `formatDuration` writes them on request (the default output is unchanged).
- `emt.units.day`, `.deciday`, `.centiday`, `.milliday`, `.microday`: integer nanoseconds (`i64`);
  `Unit.ns()`.
- Durations in words: `durationWords` (styles `.short` "2 centi" and `.formal` "2 centidays", automatic
  or explicit unit, precision), `autoUnit`, strict `parseDurationWords`.
- Moons: `Labels.moon` (1–13) and `Labels.day_of_moon` (1–28), null in the leap week; `WordsStyle.moon`
  ("moon 13, day 11, 2026"), read back by `parseWords`.
- `emt.spec_version` = `"1.0-draft7"`.

### SPEC draft 6
- 1-based display labels (`labels`, `Labels`), dates in words (`words`, `WordsStyle`), strict
  `parseWords`, recurrences (`nthWeekdayOfQuarter`, `nthWeekdayOfYear`, `nextQuarterly`).

### Pre-release review fixes
- `Instant.format` is the `std.fmt` `{f}` hook; the old formatting method is `Instant.render`.
- An `Instant` built directly with an out-of-range `unix_ns` is clamped by every method instead of
  trapping.
- Named `Order` and `UnixSeconds` types; narrower error sets (`ParseError`, `RangeError`,
  `PrecisionError`, `PlusYearsError`); `default_precision`, `default_time_precision`.
- CLI: `std.c.timespec` (correct on 32-bit glibc); over-long batch lines answer `ERR`.
- Licence files ship in the package; SPDX lines in every source file; release-tarball recipe.
