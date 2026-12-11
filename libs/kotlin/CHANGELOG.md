# Changelog — Earth Metric Time for Kotlin

Nothing has been published yet; versions below describe the source tree.

## 0.1.0 (unreleased)

### Spec draft 7
- Units of duration (SPEC §3b): `EmtUnit.DECIDAY` (`dd`) and `EmtUnit.CENTIDAY` (`cd`), parsed and
  formatted; constants `EmtDuration.DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY`;
  `EmtUnit.nanos`, `EmtUnit.duration`, `formalName`, `shortName`.
- Durations in words: `EmtDuration.words` / `EmtSpan.words` ("2 centi", "2 centidays", automatic
  unit) and strict `EmtDuration.parseWords`.
- Moons: `moon` and `dayOfMoon` on `EmtInstant` and `EmtLabels`, `WordsStyle.MOON`
  ("moon 13, day 11, 2026"), read back by `EmtWords.parse`.
- `SPEC_VERSION = "1.0-draft7"`.

### Spec draft 6
- 1-based display labels (`isoWeek`, `isoWeekday`, `quarterNumber`, `weekOfQuarter`, `weekdayName`),
  dates in words and strict reading (`EmtWords`), recurrences (`nthWeekdayOfQuarter`,
  `nthWeekdayOfYear`, `nextQuarterly`).
- Maven Central publishing setup (POM, sources and javadoc jars, signing from environment variables);
  ABI validation; Kotlin 2.4 floor for consumers.
- Fixes from the pre-release review: exact `EmtSpan.toNanosString` for 15-digit day counts,
  `toDuration` throws instead of returning infinity, instant range limited to parseable week-years,
  `toKotlinInstant` never clamps, lossless `toString`, `java.time.Duration` of any size formats.
