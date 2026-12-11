# Changelog: `earthmetrictime` (JavaScript / TypeScript)

Nothing has been published to npm yet; every entry below is part of the first release, 0.1.0.

## Unreleased (0.1.0)

### Specification draft 7
- Units of duration (SPEC §3b): `dd` (deciday) and `cd` (centiday) are read by `parseDuration`
  and can be written by `formatDuration` / `Duration#format`; the default output is unchanged.
- Unit constants `DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` (`bigint` nanoseconds),
  `DURATION_UNITS`, `NS_PER_DECIDAY`, `NS_PER_CENTIDAY`, `Duration.DECIDAY`, `Duration.CENTIDAY`,
  and `decidays` / `centidays` in `Duration.of`.
- Durations in words: `durationWords` ("2 centi", "2 centidays") and the strict
  `parseDurationWords`; `Duration#words`, `Duration.parseWords`.
- Moons: `moon` (1–13) and `dayOfMoon` (1–28) in `labels()` and on `EMT`, `null` in the leap
  week; the `moon` words style ("moon 13, day 11, 2026") and its strict reading.
- `SPEC_VERSION` is `"1.0-draft7"`.

### Specification draft 6
- 1-based display labels: `isoWeek`, `isoWeekday`, `quarterNumber`, `weekOfQuarter`,
  `weekdayName`, `leapWeek` (`labels()`, `EMT` getters).
- Dates in words: `words` / `EMT#words` in the styles `day`, `quarter`, `season`, `year`, `week`,
  `display`; strict `parseWords` / `EMT.fromWords`.
- Recurrences: `nthWeekdayOfQuarter`, `nthWeekdayOfYear`, `nextQuarterly` / `EMT#nextQuarterly`.
- The CLI shows 1-based labels and the date in words, converts a bare value, has `--version`,
  and reports the real reason for a well-formed stamp naming a missing day.

### Packaging (release review)
- Dual licence MIT OR Apache-2.0, both texts in the package; `repository` and `bugs` metadata;
  the ESM-only `browser` field removed; peer ranges narrowed to the tested majors; the version
  is read from `package.json` alone.
