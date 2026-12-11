# Status — libs/swift

**Passes the full specification draft 7 test suite on Linux (Swift 6.1.3 and 6.0.3); not yet published.** 60 tests, 0 failures, including every case in `vectors/vectors.json` (6 576 instants; weeks, quarters, moons and dates in words; recurrences; the duration units `dd` and `cd` and durations in words; and all parse, format, duration and round-trip sections). The draft 6 version also passed natively on macOS 15 (Xcode 16.4); draft 7 has not yet been run on a Mac. The package's own repository has to be created by the owner before it can be fetched by URL or listed on the Swift Package Index.

## What was run

Linux, the official Docker images, as an unprivileged user:

```sh
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/w -w /w/libs/swift swift:6.1 swift test
```

- `swift:6.1` (Swift 6.1.3, x86_64): `swift build` with no warnings; **60 tests, 0 failures**
  against draft 7 (2026-12-11).
- `swift:6.0` (Swift 6.0.3, the manifest's minimum): the same 60 tests, 0 failures, run in the
  stand-alone repository produced by `tools/split-repository.sh` (2026-12-11).
- Draft 6 only (not yet re-run for draft 7): macOS 15.8.2, Xcode 16.4, Swift 6.1.2 on GitHub's hosted runner (https://github.com/wrodenbusch/metric-time/actions/runs/48648483445, 2026-12-10): `swift test`
  natively, **54 tests, 0 failures** (the 53 above plus the Darwin-only `NSDataDetector` test). The same
  run compiled the package for the iOS 18.5 and watchOS 11.5 simulators and macOS as part of the apps.

Swift 6 language mode: complete strict-concurrency checking, violations are errors.

### The shared vectors (`vectors/vectors.json`, spec `1.0-draft7`, read in full)

| Section | Cases | Result |
|---|---|---|
| `instants` | 6 576 | all pass field-for-field: 9 fields and 14 written forms each, plus parse round trips. **0 skipped.** 1 279 of them lie outside 64-bit nanoseconds and are checked through the wide path. |
| `parse_ok` | 29 | pass |
| `parse_bad` | 41 | all rejected |
| `parse_url_ok` | 3 | pass |
| `time_ok` | 9 | pass |
| `time_bad` | 17 | all rejected |
| `years` | 863 | pass (start day, length, long-year flag) |
| `plus_years` | 9 | pass, in both clamp and reject modes |
| `durations` | 9 | pass (5 formats each) |
| `roundtrip` | 407 | pass at 12, 14 and 18 digits |
| `duration_ok` | 27 | pass (draft 7 added `dd`/`cd` cases) |
| `duration_bad` | 26 | all rejected |
| `duration_roundtrip` | 200 | pass |
| `words` (draft 6) | 377 | pass: all six labels, all six written styles, each style read back to the same day (and "Autumn" for "Fall"), through `EMT`, `EMTInstant` and `EMTFields` |
| `words_bad` (draft 6) | 17 | all rejected |
| `recur_quarter` (draft 6) | 60 | pass |
| `recur_year` (draft 6) | 25 | pass |
| `next_quarterly` (draft 6) | 60 | pass |
| `units` (draft 7) | 5 | pass: symbol, name and nanoseconds of each unit constant |
| `duration_units` (draft 7) | 52 | pass: `dd` at 0/3/13 digits and `cd` at 0/2/12, formatted and parsed back |
| `duration_words` (draft 7) | 50 | pass: 14 forms each (auto and five explicit units, short and formal), each read back |
| `duration_words_ok` (draft 7) | 19 | pass |
| `duration_words_bad` (draft 7) | 24 | all rejected |
| `moons` (draft 7) | 377 | pass: moon and day of moon (nil in the leap week) through `EMT`, `EMTInstant` and `EMTFields`; the moon form written and read back |
| `moons_bad` (draft 7) | 14 | all rejected |

The `spoken` vectors (optional for libraries) are checked by the apps' package,
`apps/apple/EMTKit` (1 000 pass; 39 tests, 0 failures on Linux, 2026-12-11).

### Beyond the vectors

- The earliest-instant parse rule on all 6 576 instants at every precision 1–18.
- The hand-written wide arithmetic against native `Int128` on every vector instant.
- `Date` → `EMTInstant` against 73 values computed with exact rational arithmetic.
- Week-year, week and weekday against Foundation's ISO 8601 calendar on 5 893 instants.
- `Codable` lossless on all instants and all `duration_roundtrip` rows.
- `FormatStyle`, `ParseStrategy`, `Duration`, `InstantProtocol`, `EMTClock` (a real 50 ms sleep).
- A source scan: no public declaration named plain `year`, none exposing a floating-point value.
- Regression tests for every bug in the review (`ReviewRegressionTests.swift`): `±4000000000000.5d`
  and its JSON form throw instead of crashing; the duration range is symmetric and negation never
  traps; `Date(s, strategy: .emt)` formats back to `s` for all 1 000 millidays of a day at 3 and
  5 digits (400 failed before); `adding(weekYears: Int.max)` throws; on Darwin, `NSDataDetector`
  finds no link in the three SPEC §4.1 stamps.

## Review items (research/reviews/swift.md)

| Item | State |
|---|---|
| B1 package not at a repository root | **Prepared; owner's step.** `tools/split-repository.sh <dir>` builds the stand-alone repository from this directory's history with the vectors at its root; verified: it builds and passes all 60 tests on Swift 6.0.3. It carries its own CI (`.github/workflows/ci.yml`: macOS tests, iOS/watchOS/tvOS/visionOS builds, Linux 6.0) and `.spi.yml`. TODO(owner): create the repository (README assumes `github.com/wrodenbusch/metric-time-swift`), push, tag `0.1.0`, submit to the Swift Package Index. |
| B2 crash on out-of-range duration input | Fixed, with tests. |
| B3 `Date` parse strategy off by one reading | Fixed (rounds up), with a 1 000-milliday test; `Date(instant)` stays *nearest* and is documented. |
| B4 README said no licence | Fixed: MIT OR Apache-2.0, both texts in the package, SPDX headers. |
| S1 year arithmetic trapped | Fixed, with tests. |
| S2 EMTKit published as a product | Fixed: moved to `apps/apple/EMTKit`, an unpublished local package. |
| S3 platform minimums too high | Lowered to iOS 16 / macOS 13 / watchOS 9 / tvOS 16 / visionOS 1. Compiled by Xcode 16.4 for macOS and the iOS and watchOS simulators; never deployed to an iOS 16 / watchOS 9 system. |
| S4 never built on Apple platforms or Swift 6.0 | Swift 6.0.3 on Linux: pass. macOS native tests: pass (54). Device builds (`generic/platform=iOS`, watchOS `arm64_32`) are in the stand-alone repository's CI, which has not run yet; Xcode 16.0 specifically has not been used. |
| S5 source scan covered one target | Fixed: EMTKit has its own scan with an explicit allow-list for its two drawing-only fractions. |
| S6 SPEC §4.1 test thin | `NSDataDetector` test added (runs on Darwin only). Passed on macOS: no link found in any of the three stamps. |
| Nits | `Duration(exactly:)` now uses the same boundary as parsing; the trap/throw split is in the README; the JSON-number caveat is documented; `.spi.yml` and `CHANGELOG.md` added. Left: localisation-proof clock-set outcome matching (in EMTKit, app-only); domain ownership of earthmetrictime.org (owner). |

## Never executed

- On a real device (iPhone, Apple Watch, Mac outside CI). watchOS's 32-bit `Int` (`arm64_32`)
  is only compiled for by the stand-alone repository's CI, which has not run yet: all arithmetic
  is `Int64` for that reason.
- `ClockSetRunner` (now in `apps/apple/EMTKit`) with administrator rights.

## Decisions worth knowing

- **Storage**: (Unix day, nanosecond of day) as two `Int64`s; supported range ±1 000 000 000
  week-years. Constructors and parsers throw outside it; `+` traps as integer overflow does.
- **Display labels vs. fields**: `week`, `weekday`, `quarter` count from 0 for arithmetic;
  `isoWeek`, `isoWeekday`, `quarterNumber`, `weekOfQuarter` count from 1 for display (SPEC §3a).
- **`WordsStyle.ofYear`**: the reference calls this style `"year"` (the raw value); the case is
  not called plain `year` because nothing in the package is.
- **Recurrence arguments out of range** throw `EMTError.outOfSupportedRange`, where the reference
  raises `ValueError`.
- **Out-of-range precision** in the direct formatters is a `precondition` failure; `EMTFormatStyle` clamps.
- **Licence**: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`). Not published to any registry.
