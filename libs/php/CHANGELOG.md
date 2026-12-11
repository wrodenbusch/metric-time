# Changelog

## 0.1.0 — unreleased

Initial release for specification 1.0-draft7 (not yet published to Packagist).

- Instants: stamps and every written form of SPEC §3, strict parsing with the earliest-instant rule,
  exact conversion to and from Unix time, `DateTimeImmutable`/`DateTime` and Carbon 3.
- 1-based display labels: `isoWeek()`, `isoWeekday()`, `weekdayName()`, `quarterNumber()`,
  `weekOfQuarter()`, and (draft 7) the optional four-week moons, `moon()` and `dayOfMoon()`.
- Dates in words: `toWords(WordStyle)` in the styles day, quarter, season, year, week, display and
  (draft 7) moon ("moon 13, day 11, 2026"); strict `Emt::parseWords()`.
- Recurrences: `nthWeekdayOfQuarter()`, `nthWeekdayOfYear()`, `nextQuarterly()`.
- Durations: `Duration` in d, dd, cd, md and ud (`µd` accepted), with the unit constants
  `Duration::DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` (integer nanoseconds) and
  `Duration::UNITS`; durations in words, `toWords()` ("2 centi", "2 centidays") and strict
  `Duration::parseWords()`.
- `JsonSerializable` with lossless text for `Emt` and `Duration`; `unserialize()` re-validates.
- Licensed MIT OR Apache-2.0.
