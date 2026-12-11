# Status — libs/kotlin

Implements spec draft 7 and passes all of `vectors/vectors.json` (`1.0-draft7`, every section including
dates in words, recurrences, the deciday and centiday units, durations in words and moons) on the JVM
and on JavaScript: 52 tests on the JVM and 13 on Node.js, 0 failures, built in Docker
(`gradle:9.9.3-jdk21`, Kotlin 2.5.0) on 2026-12-11. Version 0.1.0 is prepared
for Maven Central (POM, sources and javadoc jars, signing from environment variables) and has been
published only to a local test repository; nothing is on Maven Central yet.

## Compiled and run

Command (from `apps/android`): `tools/dgradle -p ../../libs/kotlin build`
— or, with a JDK 17+ installed, `./gradlew build` in this directory.

| What | Result |
|---|---|
| `emt` JVM and JS targets compile with `explicitApi()`, language and API level 2.4 | yes |
| `VectorsTest` (JVM) — reads the real `vectors/vectors.json`, the 14 original sections | 14 tests, all pass |
| · `instants` | 6 576 of 6 576 rows, every field and every format column; none skipped. 5 297 rows are additionally checked through 64-bit `unixNanos`; the other 1 279 lie outside the 64-bit range and are checked through the day+nanosecond representation and the decimal string |
| · `parse_ok` 29, `parse_url_ok` 3, `time_ok` 9 | all pass |
| · `parse_bad` 41, `time_bad` 17 | all rejected |
| · `years` 863, `plus_years` 9 (clamp and throw modes), `durations` 9 | all pass |
| · `roundtrip` 407 (stamp, MJD and time at 12, 14 and 18 digits) | all pass |
| · `duration_ok` 27 (including `1dd`, `2cd`), `duration_roundtrip` 200 (five written forms each) | all pass |
| · `duration_bad` 26 | all rejected |
| · `spoken` 1 000 | all pass |
| · on every instant row, for p = 0, 1, 3, 5, 9, 11, 12, 13, 14, 18: `parse(format(t,p)) ≤ t`, `format(parse(s),p) = s`, exact for p ≥ 14, and `nextReadingChange` | pass |
| `CommonVectorsTest` (common API only) — every section, including the draft-6 and draft-7 ones, on the **JVM** | 13 tests, all pass |
| `CommonVectorsTest` on **JavaScript** (Kotlin/JS IR, Node.js) | 13 tests, all pass |
| · `words` 377 rows: all six labels, all six styles written, the five readable styles parsed back to the same day (and "Autumn" for "Fall") | all pass |
| · `words_bad` 17 | all rejected |
| · `recur_quarter` 60, `recur_year` 25, `next_quarterly` 60 | all pass |
| · `units` 5 (names, symbols, constants), `duration_units` 52 (`dd` and `cd` at 0/3/13 and 0/2/12 digits, formatted and parsed back) | all pass |
| · `duration_words` 50 rows × 14 forms (auto and explicit units, both styles, each also read back), `duration_words_ok` 19 | all pass |
| · `duration_words_bad` 24 | all rejected |
| · `moons` 377 (labels, `MOON` words written and read back), `moons_bad` 14 | all pass / all rejected |
| · `spec_version` equals the library's `SPEC_VERSION` | pass |
| `LibraryTest` (JVM) — adapters, arithmetic, limits, SPEC §4 guard, 1-based labels and recurrence argument checks, and one regression test per bug from the 2026-12-10 review, durations in words and moon examples | 23 tests, all pass |
| `emt-kotlinx-datetime` `KotlinxDatetimeTest` (kotlinx-datetime 0.8.0) | 2 tests, all pass |
| Public API recorded in `emt/api/` and `emt-kotlinx-datetime/api/`; `checkKotlinAbi` runs in `check` | passes |

Total: 52 tests on the JVM and 13 on JavaScript, 0 failures.

## Publishing (prepared, not done)

| What | Result |
|---|---|
| `publishToMavenLocal` (into a scratch repository) | produces `emt`, `emt-jvm`, `emt-js`, `emt-kotlinx-datetime`, `emt-kotlinx-datetime-jvm`, each with `.pom`, `.module`, `-sources.jar`, `-javadoc.jar` (empty, as Central allows) |
| POM | name, description, url `https://earthmetrictime.org`, licences MIT and Apache-2.0, developer, scm and issue tracker on `github.com/wrodenbusch/metric-time` — inspected |
| Signing | with a throwaway PGP key passed through `ORG_GRADLE_PROJECT_signingInMemoryKey`/`…KeyPassword`, every artifact got an `.asc`; `gpg --verify` reports a good signature. Without a key, local publishing works unsigned |
| Licence texts | `META-INF/LICENSE-MIT` and `META-INF/LICENSE-APACHE` inside every main jar and the JS klib (not inside the sources and javadoc jars) |
| Consumer check | a separate project compiled against the published `emt` with Kotlin 2.4.0: builds. With Kotlin 2.3.21: refused (kotlin-stdlib 2.5.0 metadata), hence "Kotlin 2.4 or later" in the README |

Tooling: `com.vanniktech.maven.publish` 0.37.0 (Central Portal). Release command, once the owner has
supplied the secrets: `./gradlew publishToMavenCentral`, then release the deployment in the Portal.

**Owner actions still needed** (marked `TODO(owner)` in `build.gradle.kts`):

1. Verify the `org.earthmetrictime` namespace in the Central Portal (DNS TXT record on `earthmetrictime.org`).
2. A Central Portal user token: `ORG_GRADLE_PROJECT_mavenCentralUsername` / `…Password`.
3. A PGP signing key, published to a keyserver: `ORG_GRADLE_PROJECT_signingInMemoryKey`, `…KeyId` (optional), `…KeyPassword`.
4. A real maintainer name and e-mail in the POM's `developers` block (now "Earth Metric Time contributors").

## Never executed

- `publishToMavenCentral` and any upload. The Portal's own validation has not seen these files.
- Kotlin/Native and Wasm targets: not declared, never compiled. (JavaScript is declared and tested.)
- The JavaScript build in a browser or bundler; it was run only by Gradle's Node.js test task. No npm
  package is produced or published.
- The `emt-kotlinx-datetime` module on JavaScript: it is JVM-only.
- A plain Maven (non-Gradle) consumer of `emt-jvm`.

## Deviations and notes

- `EmtInstant` is an ordinary immutable class holding (unix day, nanoseconds of day), not a value class
  over epoch nanoseconds: a 64-bit nanosecond count covers only 1677–2262, and 1 279 of the vector rows
  fall outside it. `ofUnixNanos` / `toUnixNanos` give the 64-bit view.
- Limits narrower than the reference (which uses unbounded integers): week-years beyond ±999 999 999
  are rejected with `EmtRangeException`, in stamps, in words and as fields; the instant range is exactly
  those week-years, so every instant formats as a parseable stamp. Durations of more than 15 whole-day
  digits are rejected.
- A parsed duration can exceed 64-bit nanoseconds (`123456789.123456789d` is in the vectors), so
  `EmtDuration.parse` returns an exact `EmtSpan` (sign, days, nanoseconds); `toNanos()` throws beyond
  64 bits, `toNanosString()` is exact for every span, `toDuration()` throws beyond `Duration`'s range.
- `EmtWords.parse` returns the start of the named day as an `EmtInstant` (the reference returns the pair
  week-year, day — available as `weekYear` and `day`).
- Licence: MIT OR Apache-2.0, at the user's option.
