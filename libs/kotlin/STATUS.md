# Status — libs/kotlin

Built and tested on Linux in Docker (`gradle:9.9.3-jdk21`, Kotlin 2.5.0, JVM target 17), 2026-12-10.

## Compiled and run

Command (from `apps/android`): `tools/dgradle -p ../../libs/kotlin build`
— or, with a JDK 17+ installed, `./gradlew build` in this directory.

| What | Result |
|---|---|
| `emt` JVM target compiles with `explicitApi()` | yes |
| `VectorsTest` — reads the real `vectors/vectors.json` | 9 tests, all pass |
| · `instants` | 6 576 of 6 576 rows, every field and every format column; none skipped. 5 297 rows are additionally checked through 64-bit `unixNanos`; the other 1 279 lie outside the 64-bit range and are checked through the day+nanosecond representation and the decimal string |
| · `parse_ok` 29, `parse_url_ok` 3, `time_ok` 9 | all pass |
| · `parse_bad` 41, `time_bad` 17 | all rejected |
| · `years` 863, `plus_years` 9 (clamp and throw modes), `durations` 9 | all pass |
| · round trip `parse(format(t, p))` and `nextReadingChange` for p = 0, 1, 3, 5, 9, 11, 12, 18 on every instant row | pass |
| `LibraryTest` — java.time and kotlin.time adapters, arithmetic, limits, SPEC §4 guard | 9 tests, all pass |
| `emt-kotlinx-datetime` `KotlinxDatetimeTest` (kotlinx-datetime 0.8.0) | 2 tests, all pass |

Total: 20 tests, 0 failures.

## Never executed

- Any non-JVM Kotlin target. The code under `commonMain` uses only the common standard library and the
  build is Kotlin Multiplatform, but no native/JS/Wasm target is declared, so none has been compiled or
  run. The vector tests live in `jvmTest` because they read a file.
- Publishing. Nothing is published; there is no publishing configuration.

## Deviations and notes

- The assignment asked for a value class over epoch nanoseconds. A 64-bit nanosecond count covers only
  1677–2262, and 1 279 of the vector rows fall outside it, so `EmtInstant` is an ordinary immutable class
  holding (unix day, nanoseconds of day). `ofUnixNanos` / `toUnixNanos` give the 64-bit view.
- Limits narrower than the reference (which uses unbounded integers): week-years beyond ±999 999 999
  and day counts of more than 12 digits are rejected with `EmtRangeException`.
- Spec observation: SPEC §3 states `parse(format(t, p)) ≤ t < parse(format(t, p)) + 10^-p day`. With
  parsing floored to the nanosecond this holds exactly only for p ≤ 11; for p ≥ 12 the interval is
  narrower than a nanosecond's worth of flooring and the upper bound can be exceeded by under 1 ns.
  The library follows the reference; the test allows 1 ns for p > 11.
- Licence: none chosen by the owner; no licence file or licence metadata is included.
