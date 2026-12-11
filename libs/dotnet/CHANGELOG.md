# Changelog — EarthMetricTime for .NET

Nothing has been published to nuget.org yet; all entries are unreleased work toward 0.1.0.

## Unreleased (0.1.0)

### SPEC draft 7
- Durations accept `dd` (deciday) and `cd` (centiday); `ToString(EmtDurationUnit.Decidays | Centidays, p)` and the
  format strings `dd3`, `cd2` write them. The default output (`0.062d`) is unchanged. New enum values are appended
  (`Decidays = 3`, `Centidays = 4`).
- `EmtUnits`: `Day`, `Deciday`, `Centiday`, `Milliday`, `Microday` as `long` nanoseconds; `EmtDuration.FromDecidays`,
  `FromCentidays`.
- Durations in words: `EmtDuration.ToWords(style, unit, precision)` ("2 centi", "2 centidays", auto unit) and strict
  `ParseWords` / `TryParseWords`.
- Moons: `Moon` (1–13) and `DayOfMoon` (1–28) on `EmtLabels` and `EmtInstant` (null in the leap week);
  `EmtWordsStyle.Moon` ("moon 13, day 11, 2026"), read back by `EmtWords.Parse`.

### SPEC draft 6
- 1-based labels (`QuarterNumber`, `WeekOfQuarter`, `WeekdayName`, `Labels`), dates in words (`EmtWords`,
  `ToWords`, `ParseWords`), recurrences (`NthWeekdayOfQuarter`, `NthWeekdayOfYear`, `NextQuarterly`).

### Pre-release review fixes
- `EmtDuration` serialises losslessly to JSON (`EmtDurationJsonConverter`); before, it read back as zero.
- Duration integer parts are limited to 30 digits (`EmtDuration.MaxIntegerDigits`), so hostile input parses fast.
- Arithmetic leaving the supported range always throws `OverflowException`.
- Both packages carry the MIT OR Apache-2.0 licence, ship both licence texts, repository metadata, Source Link and
  symbol packages; the NodaTime package has its own README.
