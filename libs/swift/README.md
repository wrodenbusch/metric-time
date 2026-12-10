# EarthMetricTime for Swift

Earth Metric Time (EMT) writes any instant as plain decimal numbers that everyone on Earth
reads the same way — `2026@346.534` is year 2026, day 346, 53.4 % of the day gone. This
package converts between Swift's date types and EMT, and formats and parses every written
form in the [specification](../../SPEC.md).

It passes the full shared test suite (`vectors/vectors.json`, 6 576 instants) on Linux; see
[`STATUS.md`](STATUS.md) for exactly what has and has not been run.

## Install

Swift 6.0 toolchain or later (Xcode 16+). iOS 17, macOS 14, watchOS 10, tvOS 17, visionOS 1,
and Linux. No dependencies. The package is not published to any registry yet; add it by path
or by repository URL:

```swift
// Package.swift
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
t.timeAlone()                                             // "534emt"
(t.weekYear, t.day, t.weekday, t.week, t.quarter)         // (2026, 346, 3, 49, 3) — all count from 0
(t + .millidays(466)).stamp(precision: 3)                 // "2026@347.000"
```

## The year number is `weekYear`, not the year

The year in an EMT date is the **ISO 8601 week-numbering year**. It differs from the
Gregorian calendar year on a few days around most New Years: 1 January 2027 is `2026@368`.
For that reason nothing in this package is called plain `year`. Never copy a year number
between EMT and another calendar — convert the instant (`EMTInstant(date)`, `Date(instant)`).

## What is in it

| | |
|---|---|
| `EMTInstant` | An instant to the nanosecond. `Sendable`, `Hashable`, `Comparable`, `Codable`. |
| Fields | `weekYear`, `day`, `nanosecondOfDay`, `weekday` (0 = Monday), `week`, `quarter` (4 = leap week), `isLeapWeek`, `isLongYear`, `mjdDay`; or all at once with `fields`. |
| Formatting | `stamp(precision:)` `2026@346.53412` · `dateStamp` `2026@346` · `timeAlone()` `534emt` · `clockFace()` `.534` · `shortStamp()` `@346.534` · `mjdStamp()` `mjd61384.53412` · `restrictedStamp()` `2026emt346.53412` · `urlStamp()` `2026%40346.53412` |
| Parsing | `EMTInstant(parsing:)` (stamp, restricted, day count) · `EMTInstant(parsingURLForm:)` · `EMTInstant.nanosecondOfDay(parsingTimeAlone:)` · `EMTDuration(parsing:)`. Strict: everything in the vectors' `parse_bad`, `time_bad` and `duration_bad` is rejected. A written value names an interval and parses to the earliest nanosecond inside it, so `format(parse(s), p) == s`, and **14 or more fraction digits carry a nanosecond exactly**; a shorter stamp is a reading, not a lossless encoding. |
| Arithmetic | `+`/`-` with `EMTDuration`; `distance(to:)`; `adding(days:)`, `adding(weeks:)`; `adding(weekYears:overflow:)` (clamps a leap-week day to day 363, or throws with `.reject`); `startOfDay`, `startOfWeek`, `startOfWeekYear`; `truncated(toFractionDigits:)`, `nextBoundary(fractionDigits:)`. |
| `EMTDuration` | `.days(1)`, `.millidays(62)`, `.microdays(10)`, `.weeks(2)`; `formatted(.millidays, precision: 1)` → `62.5md`; `EMTDuration(parsing: "62.5md")` (also `µd`; output is always `ud`). Formatting truncates toward zero, with up to 18 fraction digits in every unit; parsing returns the smallest magnitude that formats back to the same text, so 14 fraction digits of a day carry a nanosecond exactly. No year-length unit. |
| `EMT` | `startUnixDay(ofWeekYear:)`, `length(ofWeekYear:)`, `isLongYear(_:)`, `plusYears(...)`, constants. |

Fractions are **truncated, never rounded**, and all arithmetic is in integers with floor
division; there is no floating point in the core. Precision arguments outside the range a
form allows are a programming error and trap (`precondition`); `EMTFormatStyle` clamps instead.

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
| `ParseableFormatStyle` / `ParseStrategy` | `try Date("2026@346.534", strategy: .emt)` | — | `EMTParseStrategy`; stamp, restricted, URL and day-count forms. |
| `Swift.Duration` | `EMTDuration(duration)`, `EMTDuration(exactly:)` | `Duration(emtDuration)` | Sub-nanosecond parts truncate toward zero. |
| `Clock` / `InstantProtocol` | `EMTClock().now`, `.emt` | `try await clock.sleep(until: instant)` | `EMTInstant` is an `InstantProtocol`; sleeping is delegated to `ContinuousClock`. |
| `Codable` | a 14-digit stamp, `"2026@346.53400000000000"` (lossless) | same | Decoding also accepts shorter stamps, day counts, and a decimal string or integer of Unix nanoseconds. `EMTDuration` is written the same way, as 14-digit decimal days (`"0.06250000000000d"`). |
| Unix time | `EMTInstant(unixNanoseconds:)`, `EMTInstant(unixNanosecondsString:)`, `EMTInstant(unixDay:nanosecondOfDay:)` | `unixNanoseconds`, `unixNanosecondsString`, `unixDay` | |

There is deliberately no adapter to `Calendar`/`DateComponents`: EMT has no months and takes
no time zone. Go through `Date`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. Show stamps with `Text(verbatim:)` in a
monospaced face, never run them through link detection, and never put one directly after
`//` in a URL — use `urlStamp()` in the path or query. Keep machine logs on ISO 8601 and
carry the stamp as an extra field.

## EMTKit

A second library in the same package holds everything the Apple apps need that is not user
interface, so it can be tested without an Apple SDK: `EMTReading` (the strings on a face),
`EMTSpoken` (the specification's spoken form, "five thirty-four E M T", checked against its
1 000 `spoken` vectors), `EMTTickSequence` (when to redraw),
`EMTWidgetTimelinePlanner` (which widget timeline entries to create — see its documentation
for the trade-off), `EMTConverter`, `MyDay`, `EMTExplainer`, and `ClockSetCommand` (builds,
and on request runs, the macOS command that sets the system clock). It is app plumbing
rather than a stable public API.

## Test

```sh
# Linux, from the repository root
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/w -w /w/libs/swift swift:6.1 swift test
# macOS
cd libs/swift && swift test
```

The tests read `vectors/vectors.json` from the repository root, so the package must be
tested from inside the repository.

Licence: not yet chosen by the project owner; no licence is granted by this file.
Earth Metric Time contributors · https://earthmetrictime.com
