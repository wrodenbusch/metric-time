# EarthMetricTime for Swift

Earth Metric Time (EMT) writes any instant as plain decimal numbers that everyone on Earth
reads the same way — `2026@346.534` is year 2026, day 346, 53.4 % of the day gone. This
package converts between Swift's date types and EMT, and formats and parses every written
form in the [specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md).

It passes the full shared test suite (`vectors/vectors.json`, specification draft 7: 6 576
instants, dates in words, recurrences, duration units and moons) on Linux and on macOS; see [`STATUS.md`](STATUS.md)
for exactly what has and has not been run.

## Install

Swift 6.0 toolchain or later (Xcode 16+). iOS 16, macOS 13, watchOS 9, tvOS 16, visionOS 1,
and Linux. No dependencies.

**Not yet published.** The package will be published from its own repository (SwiftPM and the
Swift Package Index need `Package.swift` at a repository root, which this monorepo cannot
offer). Once that repository exists and is tagged, this is the line that will work:

```swift
// Package.swift — once published (TODO(owner): create github.com/wrodenbusch/metric-time-swift and tag 0.1.0)
dependencies: [.package(url: "https://github.com/wrodenbusch/metric-time-swift", from: "0.1.0")],
targets: [.target(name: "MyApp", dependencies: [.product(name: "EarthMetricTime", package: "metric-time-swift")])]
```

Until then, depend on a checkout by path:

```swift
dependencies: [.package(path: "../metric-time/libs/swift")],
targets: [.target(name: "MyApp", dependencies: [.product(name: "EarthMetricTime", package: "swift")])]
```

(In Xcode: File → Add Package Dependencies… → Add Local…, and choose `libs/swift`.)

## Five lines

```swift
import EarthMetricTime
import Foundation

Date.now.formatted(.emt)                                  // "2026@346.53412"
let t = try EMTInstant(parsing: "2026@346.534")           // strict; the first instant of that milliday
t.words(.display)                                         // "Thursday · week 50 · Q4"
t.words()                                                 // "the 11th Thursday of Q4 2026"
(t + .millidays(466)).stamp(precision: 3)                 // "2026@347.000"
```

Weeks, weekdays and quarters are **labels** and are shown counted from 1 (`isoWeek` 50,
`isoWeekday` 4 = Thursday, `quarterNumber` 4, `weekOfQuarter` 11). The fields `week`,
`weekday` and `quarter` count from 0 and are for arithmetic: `(t.week, t.weekday, t.quarter)`
is `(49, 3, 3)`. The day number counts from 0 because it is a measurement (days elapsed).

Durations and moons (draft 7):

```swift
let d = try EMTDuration(parsing: "2cd")                   // two centidays: 28 min 48 s
d.words()                                                 // "2 centi"   (everyday, no plural)
d.words(style: .formal)                                   // "2 centidays"
try EMTDuration(parsingWords: "1 deciday") == .deciday    // true
t.moon; t.dayOfMoon; t.words(.moon)                       // 13, 11, "moon 13, day 11, 2026"
```

The five units are constants — `EMTDuration.day`, `.deciday`, `.centiday`, `.milliday`,
`.microday` (and as integer nanoseconds `EMT.nanosecondsPerDeciday` etc., or per unit
`EMTDuration.Unit.centidays.nanoseconds`). Read a clock digit by digit: `.534` is 5 deci,
3 centi, 4 milli. Moons are four-week labels (1–13, day 1–28, none in the leap week); quarters
stay the primary division.

## The year number is `weekYear`, not the year

The year in an EMT date is the **ISO 8601 week-numbering year**. It differs from the
Gregorian calendar year on a few days around most New Years: 1 January 2027 is `2026@368`.
For that reason nothing in this package is called plain `year`. Never copy a year number
between EMT and another calendar — convert the instant (`EMTInstant(date)`, `Date(instant)`).

## What is in it

| | |
|---|---|
| `EMTInstant` | An instant to the nanosecond. `Sendable`, `Hashable`, `Comparable`, `Codable`. |
| Fields | `weekYear`, `day`, `nanosecondOfDay`, `weekday` (0 = Monday), `week`, `quarter` (4 = leap week), `isLeapWeek`, `isLongYear`, `mjdDay`; or all at once with `fields`. These count from 0, for arithmetic. |
| Display labels (SPEC §3a) | `isoWeek` (1–53), `isoWeekday` (1 = Monday), `quarterNumber` (1–4, nil in the leap week), `weekOfQuarter` (1–13, nil in the leap week), `moon` (1–13) and `dayOfMoon` (1–28, both nil in the leap week), `weekdayName`; all at once with `labels` (`EMTLabels`), also on `EMTFields` and from `EMT.labels(weekYear:day:)`. |
| Dates in words | `t.words(.day)` `2026 day 346` · `.quarter` `the 11th Thursday of Q4 2026` · `.season` `the 11th Thursday of Fall 2026` · `.ofYear` `the 50th Thursday of 2026` · `.week` `Thursday of week 50, 2026` · `.display` `Thursday · week 50 · Q4` · `.moon` `moon 13, day 11, 2026`; leap week `leap Thursday 2026`, `Thursday · leap week`. `EMT.words(weekYear:day:style:)`, `EMT.ordinal(_:)`. Strict reading: `EMT.parseWords(_:)` → `(weekYear, day)`, `EMTInstant(parsingWords:)`; exact casing, spacing and ordinal suffix, "Autumn" accepted. English only. |
| Recurrences | `EMT.nthWeekdayOfQuarter(weekYear:quarterNumber:n:isoWeekday:)` (n = 1…13 or −1…−13; "every third Monday of the quarter" is days 014, 105, 196, 287 every year) · `EMT.nthWeekdayOfYear(weekYear:n:isoWeekday:)` · `EMT.nextQuarterly(after:n:isoWeekday:)` / `t.nextQuarterly(n:isoWeekday:)`, the start of the next one strictly after an instant. |
| Formatting | `stamp(precision:)` `2026@346.53412` · `dateStamp` `2026@346` · `timeAlone()` `534emt` · `clockFace()` `.534` · `shortStamp()` `@346.534` · `mjdStamp()` `mjd61384.53412` · `restrictedStamp()` `2026emt346.53412` · `urlStamp()` `2026%40346.53412` |
| Parsing | `EMTInstant(parsing:)` (stamp, restricted, day count) · `EMTInstant(parsingURLForm:)` · `EMTInstant.nanosecondOfDay(parsingTimeAlone:)` · `EMTDuration(parsing:)`. Strict: everything in the vectors' `parse_bad`, `time_bad` and `duration_bad` is rejected. A written value names an interval and parses to the earliest nanosecond inside it, so `format(parse(s), p) == s`, and **14 or more fraction digits carry a nanosecond exactly**; a shorter stamp is a reading, not a lossless encoding. |
| Arithmetic | `+`/`-` with `EMTDuration`; `distance(to:)`; `adding(days:)`, `adding(weeks:)`; `adding(weekYears:overflow:)` (clamps a leap-week day to day 363, or throws with `.reject`); `startOfDay`, `startOfWeek`, `startOfWeekYear`; `truncated(toFractionDigits:)`, `nextBoundary(fractionDigits:)`. |
| `EMTDuration` | `.days(1)`, `.decidays(1)`, `.centidays(2)`, `.millidays(62)`, `.microdays(10)`, `.weeks(2)`; constants `.day`, `.deciday`, `.centiday`, `.milliday`, `.microday`; `formatted(.millidays, precision: 1)` → `62.5md`, also `.decidays` (`dd`) and `.centidays` (`cd`); `EMTDuration(parsing: "2cd")` (units `d dd cd md ud`, also `µd`; output is always `ud`). In words: `words(_:style:precision:)` → `2 centi` / `2 centidays` (unit nil = the largest unit holding one whole), read strictly by `EMTDuration(parsingWords:)`. Formatting truncates toward zero, with up to 18 fraction digits in every unit; parsing returns the smallest magnitude that formats back to the same text, so 14 fraction digits of a day carry a nanosecond exactly. No year-length unit. |
| `EMT` | `startUnixDay(ofWeekYear:)`, `length(ofWeekYear:)`, `isLongYear(_:)`, `plusYears(...)`, constants. |

Fractions are **truncated, never rounded**, and all arithmetic is in integers with floor
division; there is no floating point in the core.

Errors: everything that reads outside input — parsing, `Decodable`, decimal strings,
`EMT.parseWords` — **throws** (`EMTError`) and never traps. Two things trap, as integer overflow
does, because they are programming errors rather than bad data: a precision argument outside
the range a form allows (`stamp(precision: 19)`; `EMTFormatStyle` clamps instead), and
`+`/`-` results beyond the supported range (`adding(_:)` throws instead). `EMTDuration`'s range
is ±4 000 000 000 000 days exactly, symmetric, so negation never traps.

### Why two integers and not one

The canonical value is an integer count of nanoseconds since the Unix epoch. A 64-bit count
only reaches the years 1677–2262, the specification's vectors run from −5000 to 20000, and
`Int128` needs iOS 18 / macOS 15. So `EMTInstant` stores the pair (Unix day, nanosecond of
the day), always normalised, which behaves exactly like the single integer and needs nothing
newer than `Int64`. Nanoseconds rather than attoseconds because that is the specification's
canonical unit and every vector is stated in it. The full value is available as a decimal
string (`unixNanosecondsString`, the form `vectors.json` uses), as `Int64?`
(`unixNanoseconds`, nil outside 1677–2262) and, on new enough systems, as `Int128`
(`unixNanoseconds128`). `Codable` writes a lossless 14-digit stamp (`losslessStamp`). Supported range: week-years
−1 000 000 000 … 1 000 000 000.

## Adapters

Every conversion goes through the instant.

| Platform type | To EMT | From EMT | Notes |
|---|---|---|---|
| `Foundation.Date` | `EMTInstant(date)`, `EMTInstant(exactly:)`, `date.emtInstant` | `Date(instant)`, `instant.date(rounding:)` | Floored to the nanosecond with exact integer arithmetic on the `Double`. A `Date` near the present resolves ~0.2 µs, so nanoseconds do not survive a round trip. Use `date(rounding: .up)` to schedule something *at* a boundary. |
| `FormatStyle` | `date.formatted(.emt)`, `.emt.precision(3)`, `.emt.form(.clockFace)` | — | `EMTFormatStyle`; also `instant.formatted(.emt)` with no trip through `Date`. Locale-independent by design. |
| `ParseableFormatStyle` / `ParseStrategy` | `try Date("2026@346.534", strategy: .emt)` | — | `EMTParseStrategy`; stamp, restricted, URL and day-count forms. Rounds the `Date` up, so `Date(s, strategy: .emt).formatted(.emt.precision(p)) == s`. (`Date(instant)` is the *nearest* `Date`, which can read one reading earlier at a boundary.) |
| `Swift.Duration` | `EMTDuration(duration)`, `EMTDuration(exactly:)` | `Duration(emtDuration)` | Sub-nanosecond parts truncate toward zero. |
| `Clock` / `InstantProtocol` | `EMTClock().now`, `.emt` | `try await clock.sleep(until: instant)` | `EMTInstant` is an `InstantProtocol`; sleeping is delegated to `ContinuousClock`. |
| `Codable` | a 14-digit stamp, `"2026@346.53400000000000"` (lossless) | same | Decoding also accepts shorter stamps, day counts, and a decimal string or integer of Unix nanoseconds. A JSON *number* is read as whole nanoseconds (so `1.0` is 1 ns) and many JSON producers lose precision above 2^53: exchange strings. `EMTDuration` is written the same way, as 14-digit decimal days (`"0.06250000000000d"`). |
| Unix time | `EMTInstant(unixNanoseconds:)`, `EMTInstant(unixNanosecondsString:)`, `EMTInstant(unixDay:nanosecondOfDay:)` | `unixNanoseconds`, `unixNanosecondsString`, `unixDay` | |

There is deliberately no adapter to `Calendar`/`DateComponents`: EMT has no Gregorian months
(its optional four-week moons are labels, `t.moon`) and takes no time zone. Go through `Date`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. Show stamps with `Text(verbatim:)` in a
monospaced face, never run them through link detection, and never put one directly after
`//` in a URL — use `urlStamp()` in the path or query. Keep machine logs on ISO 8601 and
carry the stamp as an extra field.

## Not in this package

The Apple apps' own plumbing (the strings on a face, spoken forms, widget timelines, the
code that sets a Mac's clock) is a separate, unpublished package at
[`apps/apple/EMTKit`](https://github.com/wrodenbusch/metric-time/tree/main/apps/apple/EMTKit) in the main repository. It is not part of this library's API.

## Test

```sh
# Linux, from the repository root
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/w -w /w/libs/swift swift:6.1 swift test
# macOS
cd libs/swift && swift test
```

The tests read the full `vectors/vectors.json`, found by walking up from the test sources (the
repository root here, or the copy `tools/split-repository.sh` puts at the root of the
stand-alone repository); set `EMT_VECTORS=/path/to/vectors.json` to use another copy.

## Licence

Licensed under either of the [MIT licence](LICENSE-MIT) or the
[Apache License, Version 2.0](LICENSE-APACHE), at your option. Unless you explicitly state
otherwise, any contribution intentionally submitted for inclusion in this package by you, as
defined in the Apache-2.0 licence, shall be dual licensed as above, without any additional
terms or conditions.

Earth Metric Time contributors · https://earthmetrictime.org ·
[source and issues](https://github.com/wrodenbusch/metric-time)
