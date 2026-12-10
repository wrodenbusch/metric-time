# Pre-release review: `libs/kotlin` (Earth Metric Time for Kotlin), target 0.1 on Maven Central

Reviewed 2026-12-10 by an independent agent with no prior involvement. Read-only; built and tested in a
temporary copy (`gradle:9.9.3-jdk21`, `gradle build`), plus a scratch probe test that is not in the repository.

**Verdict: NOT READY.** The conversion logic is correct and passes the whole shared suite, but there is
no publishing configuration at all, so it cannot be released to Maven Central as it stands. There are
also several confirmed edge-case bugs, the worst being a duration method documented as "exact" that
returns garbage with the wrong sign. Everything listed is a mechanical fix. Once the blockers and the
first four should-fix items are done, this would be READY.

## What was verified

- `gradle build` passes: JVM `VectorsTest` (14 tests), `LibraryTest`, `CommonVectorsTest` on the JVM and on
  Node.js, and `KotlinxDatetimeTest`. The tests read the real `vectors/vectors.json` through a system property or
  environment variable, fail if it is missing (`error("emt.vectors not set")`), and assert the row counts
  (6 576 instants, 407 roundtrip, 200 duration_roundtrip, 1 000 spoken). No rows are skipped; the 1 279 instants
  outside 64-bit nanoseconds are checked through the day+ns representation.
- Floor division: `floorDiv`/`mod` everywhere it matters (`EmtCalendar.kt:27,37,47`, `EmtInstant.kt:154-155,285,289-296`).
  The `/` in `daysFromCivil`/`civilYearOfUnixDay` only touches values that are already non-negative (`yoe`, `doe`), which is correct.
- Truncation: `Decimal.digitsOfDay` uses exact long division. The negative MJD formatting uses a complement, which is correct for `mjd-0.750`.
- Earliest-instant parse rule: `Decimal.fracToNs` (`Decimal.kt:55-78`) matches the reference `_earliest`
  exactly, including the strict `<` and the ≤13-digit shortcut. `NEGATED` mode for negative MJD agrees with the
  reference on all vectors. Duration parsing applies the rule to the magnitude, as the spec requires.
- Parse grammar matches the reference regexes one for one, including `MJD ?`, `µd` as U+00B5, canonical year
  and day-count checks, rejection of `-0000` and `mjd-0`, and acceptance of `-0d` (the reference accepts it too).
- Naming: no `year` property anywhere in the public API. `weekYear`, `isLeapWeek`, `isLongYear`, `mjdDay` are all
  present. No floating point is used anywhere, and no `Double` appears in the public API (§4.5).
- The wrapper `gradle-wrapper.jar` is byte-identical to the one Gradle 9.9.3 generates
  (sha256 `621008af…cdaf8`).
- `com.earthmetrictime` is free on Maven Central: `repo1.maven.org/maven2/com/earthmetrictime/` returns 404.
- README example: `parse("2026@346.534").plusDays(7).plusMillidays(250).formatStamp(3)` is `2026@353.784`. Correct.

## Blockers

1. **There is no publishing configuration.** `build.gradle.kts`, `emt/build.gradle.kts` and
   `emt-kotlinx-datetime/build.gradle.kts` apply only `kotlin("multiplatform")`. There is no `maven-publish`, no
   signing, no POM, and no sources or javadoc jars. Central rejects uploads that lack a signed POM with name,
   description, url, licenses, developers and scm, and that lack `-sources.jar`/`-javadoc.jar`.
   *Fix:* apply `com.vanniktech.maven.publish` (it handles KMP, the Central Portal, signing and an empty or Dokka
   javadoc jar) or `maven-publish` + `signing` together, and set the POM:
   `name`, `description`, `url = https://earthmetrictime.com`, licences
   `MIT` (`https://opensource.org/licenses/MIT`) **and** `Apache-2.0` (`https://www.apache.org/licenses/LICENSE-2.0`),
   `developers`, and `scm` (connection plus url of the public repository). Then run `publishToMavenLocal` and
   inspect the generated `.pom` and `.module` files for `emt`, `emt-jvm`, `emt-js` and `emt-kotlinx-datetime[-jvm]`.
2. **The `com.earthmetrictime` namespace is not verified on Central.** The Central Portal requires a DNS TXT record on
   `earthmetrictime.com` before any upload under that group is accepted. *Fix:* register the namespace in the
   Central Portal and add the TXT record. This is an owner action that cannot be done from code.
3. **The docs say there is no licence and nothing is published.** `STATUS.md:52` says "Licence: none chosen by the
   owner; no licence file or licence metadata is included", but `LICENSE-MIT` and `LICENSE-APACHE` are both present.
   `STATUS.md:39` says "Publishing. Nothing is published; there is no publishing configuration." `README.md:12`
   says "Not published to any repository yet. Use it from source as a Gradle included build". *Fix:* update all
   three when blocker 1 lands. Add a "License: MIT OR Apache-2.0, at your option" section to the README. Give the
   plain Maven coordinates, and tell Maven (non-Gradle) users to depend on `emt-jvm`, because the root `emt`
   artifact only resolves through Gradle module metadata.

## Should-fix

1. **`EmtSpan.toNanosString()` overflows silently and returns the wrong sign** (`EmtDuration.kt:102`).
   The method computes `days * 86_400L` in a `Long`, but parsing accepts up to 15 whole-day digits
   (`Parser.kt:129`), and anything above about 1.07 × 10^14 days wraps. Probe results:
   `EmtDuration.parse("999999999999999d").toNanosString()` returns `-5833720368547844480000000000`, and
   `"200000000000000d"` returns `-1166744073709551616000000000`. The KDoc says "exact for every span".
   *Fix:* build the string from `days` and `nanosOfDay` without the multiplication. Write `days` × 86 400 as a
   decimal string by splitting `days` into two limbs (`days / 10^9`, `days % 10^9`), or cap whole-day digits at
   14 when parsing. Add `"999999999999999d"` to `LibraryTest`.
2. **`EmtSpan.toDuration()` returns `Duration.INFINITE` for large spans** (`EmtDuration.kt:107-110`). For
   `999999999999999d` it returns `Infinity`, but the KDoc promises "milliseconds beyond".
   *Fix:* throw `EmtRangeException` when the result `isInfinite()`, and say so in the KDoc.
3. **`formatStamp` can produce stamps that `parse` rejects** (`EmtCalendar.kt:22` against `:20`).
   `MAX_UNIX_DAY = 365_250_000_000` reaches week-year 1 000 022 504, but `MAX_WEEK_YEAR` is 999 999 999 and
   `Parser.kt:46` rejects 10-digit years. Probes:
   `java.time.Instant.MAX.toEmtInstant().formatStamp()` gives `1000000000@363.99999` and `parseOrNull` returns
   null; `ofUnixDay(365_250_000_000).formatStamp(0)` gives `1000022504@112` and also does not parse. This breaks
   the round-trip expectation for every instant the type accepts.
   *Fix:* derive the day limits from the year limits: `MAX_UNIX_DAY = yearStart(MAX_WEEK_YEAR + 1) - 1` and
   `MIN = yearStart(-MAX_WEEK_YEAR)`, checked separately for each sign. Then either reject `java.time.Instant.MAX`
   (week-year 10^9) or raise `MAX_WEEK_YEAR` to 1 000 000 000 and allow 10-digit years in the parser.
4. **`toKotlinInstant()` silently clamps** (`KotlinTime.kt:11`). `Instant.fromEpochSeconds` clamps to
   `Instant.MAX`/`MIN`, so `ofUnixDay(365_250_000_000).toKotlinInstant()` returns `+1000000000-12-31T23:59:59.999999999Z`,
   a different instant, with no error. The kotlinx-datetime adapters inherit this
   (`KotlinxDatetime.kt:18,29`). The java.time adapter throws in the same situation. *Fix:* check range before
   converting and throw `EmtRangeException`. Fixing item 3 so that EMT's range sits inside `Instant`'s makes this
   moot.
5. **The `toString()` KDoc is wrong** (`EmtInstant.kt:141-142`). It says "nanosecond-resolving precision
   (9 digits)", but 9 fraction digits of a day resolve 86.4 µs. The spec says 14 digits are needed. Probe:
   `ofUnixNanos(1_765_000_000_123_456_789).toString()` gives `2025@341.240742169`, and parsing it back does not
   return the same instant. *Fix:* use `formatStamp(14)` so that `toString` is lossless (which is what people
   expect from a value type's `toString`), or keep 9 and correct the comment. Lossless is recommended.
6. **Consumer Kotlin version and binary compatibility are not pinned.** The library is compiled with Kotlin 2.5.0
   and no `apiVersion`/`languageVersion`, so its metadata will require consumers on a recent compiler, and the
   public API exposes `kotlin.time.Instant`/`Clock` (stdlib 2.1.20+). *Fix:* set `compilerOptions { apiVersion
   = KOTLIN_2_x; languageVersion = KOTLIN_2_x }` to the oldest Kotlin you intend to support, and state it in the
   README. Before 0.1 freezes the API, add the Kotlin binary-compatibility validator (or `abiValidation {}` in the
   KGP) so that later releases cannot break it without anyone noticing.
7. **`java.time.Duration.toEmtString()` throws `ArithmeticException`** (`JavaTime.kt:46-47`) for durations beyond
   292 years (`Duration.ofDays(200000)`), through `toNanos()`. Every other API throws `EmtRangeException`, and the
   Kotlin `Duration` variant formats correctly. *Fix:* format through `EmtSpan` built from `seconds`/`nano`
   (no 64-bit limit), or catch the exception and rethrow it as `EmtRangeException`.

## Nits

1. The internal `object Math` (`EmtInstant.kt:436`) shadows `java.lang.Math` in JVM sources of the same package
   (`JavaTime.kt:34` silently uses it). It works, but it is confusing. Rename it to `Exact`.
2. Java interop: companion factories (`EmtInstant.parse`, `of`, `now`…) lack `@JvmStatic`, so Java callers write
   `EmtInstant.Companion.parse(...)`. Top-level adapters land in the classes `KotlinTimeKt`/`EmtDurationKt`. Add
   `@JvmStatic` and `@file:JvmName` if Java use matters, or say in the README that the Java library is the
   supported route.
3. There is no `operator fun minus(other: EmtInstant): Duration`. `nanosUntil` covers it, but `b - a` is the Kotlin
   idiom (as on `kotlin.time.Instant`).
4. `parseUrl` (`EmtInstant.kt:368`) also accepts a raw `@`, which matches the reference. Worth a sentence in the KDoc.
5. `gradle-wrapper.properties` has no `distributionSha256Sum`. Add one, so the wrapper verifies the downloaded
   distribution. CI also does not run `gradle/actions/wrapper-validation`.
6. There is no Gradle dependency verification (`gradle/verification-metadata.xml`). The only non-JetBrains
   dependency is `kotlinx-serialization-json`, and only in tests. Optional for 0.1.
7. `README.md` examples omit the `import com.earthmetrictime.*` they need. A copy-paste user gets unresolved references.

## SPEC §4 guards

§4.1: `LibraryTest.stampsAreNotEmailAddresses` checks the three required strings against the library's only
classifier (the strict parser) and asserts that the URL and restricted forms contain no `@`. This is adequate for a
library with no validators of its own. §4.2: `formatUrl` uses `%40`. §4.4: the restricted form is implemented.
§4.5: integers only. README stamps are in code formatting. No issues.

## Security and supply chain

There is no network, reflection, deserialisation or native code in the library. The JS test code uses
`js("require('fs')")` in test sources only. Runtime dependencies: none for `emt` beyond the Kotlin stdlib;
`kotlinx-datetime:0.8.0` (`api`) for the adapter module. The wrapper jar is genuine. `kotlin-js-store/yarn.lock`
pins the Node test tooling. The remaining points are nits 5 and 6.
