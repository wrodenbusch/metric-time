# Changelog

## 0.1.0 — unreleased

Initial release of `org.earthmetrictime:emt` (and `emt-jackson`, `emt-jackson3`, `emt-joda`) for
specification 1.0-draft7: `EmtInstant` over `java.time.Instant`, every written form, strict parsing,
durations, display labels, dates in words, recurrences, and adapters for java.time, java.util/java.sql,
Jackson 2 and 3 and Joda-Time.

Draft 7: duration units `dd` (deciday) and `cd` (centiday) in `EmtDuration.Unit`; the constants
`EmtDuration.DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY`; durations in words
(`EmtDuration.formatWords` / `parseWords`: "2 centi", "2 centidays"); moons (`getMoon`, `getDayOfMoon`,
`EmtWords.Style.MOON`: "moon 13, day 11, 2026").
