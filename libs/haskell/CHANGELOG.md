# Changelog

All notable changes to the Hackage package `earthmetrictime`. Nothing has been published yet.

## 0.1.0.0 (unreleased)

SPEC draft 7 (vectors `1.0-draft7`).

- Instants over `Integer` nanoseconds; every written form of SPEC section 3 formatted and strictly
  parsed; adapters for the `time` package (`UTCTime`, `Day`, `NominalDiffTime`).
- Draft 6: 1-based labels (`labels`, `instantLabels`), dates in words (`dateInWords`, strict
  `parseWords`), recurrences (`nthWeekdayOfQuarter`, `nthWeekdayOfYear`, `nextQuarterly`).
- Draft 7: decidays (`dd`) and centidays (`cd`) in durations; unit constants (`nanosPerDeciday`,
  `nanosPerCentiday`, `nanosPerMilliday`, `nanosPerMicroday`, `unitNanos`); durations in words
  (`durationInWords`, `parseDurationWords`: "2 centi", "2 centidays"); moons (`moon`, `dayOfMoon`,
  the `Moon` words style, "moon 13, day 11, 2026").
- Packaging: dual licence MIT OR Apache-2.0 shipped in the tarball; the conformance vectors ship as
  `test/vectors.json`; the `emt` tool is behind the `cli` flag (off by default).
