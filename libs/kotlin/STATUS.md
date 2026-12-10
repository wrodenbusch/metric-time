# Status — libs/kotlin

Built and tested on Linux in Docker (`gradle:9.9.3-jdk21`, Kotlin 2.5.0, JVM target 17 and Kotlin/JS on
the Node.js that Gradle downloads), 2026-12-10, and on every push by `.github/workflows/android.yml`.

## Compiled and run

Command (from `apps/android`): `tools/dgradle -p ../../libs/kotlin build`
— or, with a JDK 17+ installed, `./gradlew build` in this directory.

| What | Result |
|---|---|
| `emt` JVM target compiles with `explicitApi()` | yes |
| `VectorsTest` — reads the real `vectors/vectors.json` (spec draft 5), all 14 sections | 14 tests, all pass |
| · `instants` | 6 576 of 6 576 rows, every field and every format column; none skipped. 5 297 rows are additionally checked through 64-bit `unixNanos`; the other 1 279 lie outside the 64-bit range and are checked through the day+nanosecond representation and the decimal string |
| · `parse_ok` 29, `parse_url_ok` 3, `time_ok` 9 | all pass |
| · `parse_bad` 41, `time_bad` 17 | all rejected |
| · `years` 863, `plus_years` 9 (clamp and throw modes), `durations` 9 | all pass |
| · `roundtrip` 407 (stamp, MJD and time at 12, 14 and 18 digits) | all pass |
| · `duration_ok` 17, `duration_roundtrip` 200 (five written forms each) | all pass |
| · `duration_bad` 20 | all rejected |
| · `spoken` 1 000 | all pass |
| · on every instant row, for p = 0, 1, 3, 5, 9, 11, 12, 13, 14, 18: `parse(format(t,p)) ≤ t`, `format(parse(s),p) = s`, exact for p ≥ 14, and `nextReadingChange` | pass |
| `LibraryTest` — java.time and kotlin.time adapters, arithmetic, limits (including 18-digit duration formatting in every unit and spans reaching Long.MIN_VALUE, toEpochMillis throwing beyond 64 bits), SPEC §4 guard | 12 tests, all pass |
| `emt-kotlinx-datetime` `KotlinxDatetimeTest` (kotlinx-datetime 0.8.0) | 2 tests, all pass |

| `CommonVectorsTest` (in `commonTest`: every section of the vectors through the common API only) on the **JVM** | 7 tests, all pass |
| `CommonVectorsTest` on **JavaScript** (Kotlin/JS IR, run on Node.js) | 7 tests, all pass |

Total: 32 tests on the JVM and 7 on JavaScript, 0 failures. The JavaScript run covers all 6 576
instants, both bad-input lists, `roundtrip`, the duration sections and `spoken`. Adding the target
found one call in `commonMain` that only compiled on the JVM (`String(CharArray)`), now fixed.

## Never executed

- Kotlin/Native and Wasm targets: not declared, never compiled. (JavaScript is declared and tested.)
- The JavaScript build in a browser or bundler; it was run only by Gradle's Node.js test task. No npm
  package is produced or published.
- The `emt-kotlinx-datetime` module on JavaScript: it is JVM-only.
- Publishing. Nothing is published; there is no publishing configuration.

## Deviations and notes

- The assignment asked for a value class over epoch nanoseconds. A 64-bit nanosecond count covers only
  1677–2262, and 1 279 of the vector rows fall outside it, so `EmtInstant` is an ordinary immutable class
  holding (unix day, nanoseconds of day). `ofUnixNanos` / `toUnixNanos` give the 64-bit view.
- Limits narrower than the reference (which uses unbounded integers): week-years beyond ±999 999 999
  and day counts of more than 12 digits are rejected with `EmtRangeException`.
- A parsed duration can exceed 64-bit nanoseconds (`123456789.123456789d` is in the vectors), so
  `EmtDuration.parse` returns an exact `EmtSpan` (sign, days, nanoseconds); `toNanos()` throws beyond
  64 bits. Durations of more than 15 whole-day digits are rejected with `EmtRangeException`.
- Licence: none chosen by the owner; no licence file or licence metadata is included.
