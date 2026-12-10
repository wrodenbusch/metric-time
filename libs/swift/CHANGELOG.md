# Changelog — EarthMetricTime (Swift)

## 0.1.0 — unreleased

First release, against specification `1.0-draft6`.

- `EMTInstant` (nanoseconds, week-years ±1 000 000 000), fields, every written form of SPEC §3,
  strict parsing, `EMTDuration`, week-year arithmetic.
- SPEC §3a: 1-based display labels (`isoWeek`, `isoWeekday`, `quarterNumber`,
  `weekOfQuarter`, `weekdayName`, `EMTLabels`), dates in words (`words(_:)`, six styles) and
  their strict reading (`EMT.parseWords`), recurrences (`nthWeekdayOfQuarter`,
  `nthWeekdayOfYear`, `nextQuarterly`).
- Adapters: `Date`, `FormatStyle`/`ParseStrategy`, `Duration`, `Clock`/`InstantProtocol`,
  `Codable`, Unix nanoseconds (`Int64`, decimal string, `Int128`).
- Before release, from the pre-release review: out-of-range durations throw instead of
  trapping (also through `Decodable`); `EMTParseStrategy` rounds up so parsed text formats
  back identically; year arithmetic throws on overflow; platform minimums lowered to
  iOS 16 / macOS 13 / watchOS 9 / tvOS 16; the apps' `EMTKit` is no longer a product of this
  package.
