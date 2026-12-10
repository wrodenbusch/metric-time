# Status — libs/swift

**Built and tested on Linux only.** Never built with Xcode or run on any Apple platform.

## What was run

Toolchain: the official `swift:6.1` Docker image (Swift 6.1.3, x86_64 Linux), as an
unprivileged user:

```sh
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/w -w /w/libs/swift swift:6.1 swift test
```

Result on the last run before this file was written (2026-12-10): `swift build` completed
with no warnings; **77 tests, 0 failures**, against specification draft 5 (re-run 2026-12-10 after the duration fixes: 77 tests, 0 failures). The package is in Swift 6 language mode, so
complete strict-concurrency checking is on and its violations are errors.

### The shared vectors (`vectors/vectors.json`, read from the repository root, in full)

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
| `roundtrip` | 407 | pass: stamps and day counts at 12, 14 and 18 digits parse to the stated instant and format back identically; `time18` parses to the exact nanosecond of the day |
| `duration_ok` | 17 | pass |
| `duration_bad` | 20 | all rejected |
| `duration_roundtrip` | 200 | pass: d18, d14, md15 and ud12 return the nanoseconds exactly; d6 returns `parsed_d6`; every string formats back identically |
| `spoken` (optional for libraries) | 1 000 | pass, in `EMTKit` |

### Beyond the vectors

- The draft-2 parse rule (earliest instant in the named interval) is additionally checked on all 6 576 instants at every precision from 1 to 18: `format(parse(s), p) == s`, `parse(format(t, p)) ≤ t`, equality from 14 digits, and stamp and day-count forms agreeing.

- The hand-written wide arithmetic is cross-checked against native `Int128` on every vector instant.
- `Date` → `EMTInstant` is checked against 73 values computed with exact rational arithmetic in Python (including subnormals, negative zero-crossings and dates 30 million years out).
- Week-year, week and weekday agree with Foundation's ISO 8601 calendar on the 5 893 vector instants in years 1600–2500.
- `Codable` writes a 14-digit stamp (and, for durations, 14-digit decimal days) and is checked to be lossless on all 6 576 vector instants and all 200 `duration_roundtrip` rows.
- `FormatStyle`, `ParseStrategy`, `Duration`, `InstantProtocol` and `EMTClock` (a real 50 ms sleep) are exercised.
- A source scan asserts that no public declaration is named plain `year` and none exposes a floating-point value.
- EMTKit: the widget timeline planner is checked for its central property — every entry is true for the whole time it would be on screen — from 8 awkward starting points and a 140-step sweep of one day; plus spoken forms for all 1 000 readings, the converter (which stays strict: 36 of the 41 `parse_bad` strings, the rest being the white-space and URL/time forms the converter deliberately accepts), "my day" mapping in three time zones across a daylight-saving change, and civil-date conversion on all 6 576 instants.

### Clock setting

`ClockSetCommand` only builds a string and is tested as a string. `ClockSetRunner` was
executed exactly one way: as an unprivileged user with no elevation, inside the container,
where the test asserts that the operating system **refuses** ("Operation not permitted") and
that the clock did not move. The test skips itself if it finds it is root. The elevated path
(`osascript … with administrator privileges`) has **never been executed**. No clock was
changed at any point, and nothing was run with `--privileged` or `CAP_SYS_TIME`.

## Never executed

- Anything on macOS, iOS, watchOS, tvOS or visionOS. The code has no Apple-only imports, and
  `#if canImport` guards the Foundation and concurrency adapters, but the `@available`
  annotation on the `Int128` accessors and the declared platform minimums have not met an
  Apple compiler.
- 32-bit `Int` (Apple Watch Series 4–8, `arm64_32`). All arithmetic is written in `Int64`
  for that reason, and week-years are limited so they fit in 32 bits, but it has only run
  where `Int` is 64 bits.
- Swift 6.0 (the manifest's minimum). Only 6.1.3 was used.
- `ClockSetRunner` with `.administratorPrompt`.

## Decisions worth knowing

- **Storage**: (Unix day, nanosecond of day) as two `Int64`s rather than one 128-bit
  integer; see the README. Supported range ±1 000 000 000 week-years; outside it,
  constructors throw `EMTError.outOfSupportedRange` and the `+` operator traps as integer
  overflow does (`adding(_:)` throws instead).
- **Out-of-range precision** in the direct formatters is a `precondition` failure, where the
  reference raises `ValueError`. `EMTFormatStyle` clamps instead.
- **Duration precision**: up to 18 fraction digits in every unit (`d`, `md`, `ud`), like the
  reference; `Unit.maxPrecision` is 18 for all three (it was 18, 15 and 12 before 2026-12-10).
- **Spoken forms**: the three-digit time is the specification's (draft 4) and passes its
  vectors. Readings with more or fewer than three digits ("… point one two E M T", "point
  five three E M T") are this package's own extension: see `EMTSpoken`.
- **Licence**: none chosen by the owner. No `LICENSE` file; SwiftPM manifests have no
  licence field.
- Not published to any registry.
