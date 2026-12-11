# Status — libs/scala (emt-scala_3 0.1.0)

Version 0.1.0, spec 1.0-draft7. Built and tested with Scala 3.3.6 on JDK 17 and JDK 21: 24 tests pass,
reading every section of the shared `vectors/vectors.json`. Release packaging was dry-run with GPG
signing skipped. Not published anywhere.

## What was run

Built and tested with Maven (`scala-maven-plugin` 4.9.2, Scala **3.3.6**, munit 1.0.4) in the official
`maven:3.9-eclipse-temurin-17` and `-21` Docker images. The Java library (`libs/java`, version 0.1.0) was
first installed into a private local repository:

    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e MAVEN_CONFIG=/tmp/.m2 -v /tmp/d6-java-m2:/tmp/.m2 \
      -v "$PWD":/w -w /w/libs/java  maven:3.9-eclipse-temurin-17 mvn -B -Dmaven.repo.local=/tmp/.m2/repository install
    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e MAVEN_CONFIG=/tmp/.m2 -v /tmp/d6-java-m2:/tmp/.m2 \
      -v "$PWD":/w -w /w/libs/scala maven:3.9-eclipse-temurin-17 mvn -B -Dmaven.repo.local=/tmp/.m2/repository clean verify

Result on 2026-12-11, on JDK 17 and on JDK 21: **24 tests, 0 failures, 0 skipped**. The code compiles with `-Werror`.
The suite reads the whole of `vectors/vectors.json` (from the repository root, or `$EMT_VECTORS`) and checks each section's row count:

- `instants`: all **6576 rows, none skipped**. Covered: every field accessor, all fourteen written forms, `toEmt` /
  `emtStamp` / `emtDate` / `emtTime` on `Instant`, `OffsetDateTime` and `ZonedDateTime`, the `Emt(…)` extractor
  and constructor, the `emt"…"` interpolator, `parseEmt` / `parseEmtOption` / `parseEmtUrl`, the `EmtStamp`
  extractor, and `Ordering[EmtInstant]`.
- `parse_ok` 29; `parse_bad` 41 (each gives a `Left`/`None`, and the throwing variants throw); `parse_url_ok` 3;
  `time_ok` 9; `time_bad` 17; `years` 863; `plus_years` 9 (clamp and `plusYearsStrict`); `durations` 9 (formatted from
  `FiniteDuration`); `duration_ok` 27; `duration_bad` 26; `duration_roundtrip` 200 × 5 forms; `roundtrip` 407 at
  12/14/18 digits; `spoken` 1000.
- Draft 6, all of each section:
  - `words` 377: `isoWeek`, `isoWeekday`, `dayOfWeek`, `quarterNumber` / `weekOfQuarter` (`None` in the leap week), `weekdayName`.
    All six styles through `words(style)`. Every style except `DISPLAY` is read back with `parseEmtWords` and with the `EmtWordsDate` extractor, and "Autumn" is read as "Fall".
  - `words_bad` 17: each gives a `Left`, and the extractor does not match.
  - `recur_quarter` 60 and `recur_year` 25 through `Emt.nthWeekdayOfQuarter` / `nthWeekdayOfYear`.
  - `next_quarterly` 60.
- Draft 7, all of each section: `units` 5 (`EmtDurations.Day` … `Microday`); `duration_units` 52 (`emtFormat` in `dd`
  and `cd`, parsed back); `duration_words` 50 (`EmtDurations.words` and `emtWords`, auto and fixed units, both styles);
  `duration_words_ok` 19 (`parseEmtDurationWords`, `parseWordsFinite`); `duration_words_bad` 24 (each a `Left`);
  `moons` 377 (`moon`, `dayOfMoon`, `words(MOON)`, read back by `parseEmtWords`); `moons_bad` 14 (each a `Left`).
- One `duration_ok` row (`123456789.123456789d`) is beyond `FiniteDuration`. `parseEmtDuration` returns it as a
  `BigInt`. The test asserts that `parseFinite` is a `Left` and `toFinite` is `None` for exactly that row.

**Release dry run** (JDK 17): `mvn -Prelease -Dgpg.skip clean verify` gave BUILD SUCCESS. It produces the jar, `-sources.jar` and
`-javadoc.jar`, and both licence texts are in `META-INF/` of the jar. The `-javadoc.jar` holds the README and the licences, not
generated Scaladoc. Scaladoc 3 does not run under `scala-maven-plugin` 4.9.2: the plugin passes Scala 2 options, and
`scaladoc_3` then fails to load its own resources. Two configurations were tried. The Scaladoc comments ship in the
sources jar. Signing and uploading were not run.

## Not verified

- Scala 2.13: not supported (the sources use Scala 3 `extension` and `given` syntax). No cross-build exists.
- Scala versions other than 3.3.6 (3.4+, 3.5+ …), Scala.js and Scala Native (the Java library runs only on the JVM).
- JDK 11, although the bytecode targets it (`maven.compiler.release` 11).
- An sbt build: there is none. The Maven coordinates should work from sbt, but that was not tried.
- `java.util.Date` is covered by a spot check only, not by every row.
- Compile-time validation of `emt"…"`: not implemented. The interpolator validates when it is evaluated.

## Release (prepared up to the owner's steps)

`mvn -Prelease deploy` signs and uploads through the Central Portal. `autoPublish` is off. The enforcer refuses SNAPSHOT
dependencies. Publish `org.earthmetrictime:emt` 0.1.0 (`libs/java`) first: this artifact depends on it. The remaining steps are the owner's (marked
`TODO(owner)` in `pom.xml`): namespace verification for `org.earthmetrictime` (a DNS TXT record on
earthmetrictime.org), a GPG key, and a Central Portal token under server id `central`.

## Notes

- Licence: MIT OR Apache-2.0, at your option. See `LICENSE-MIT` and `LICENSE-APACHE`. Both texts are packaged in the jar.
- Nothing here sets a clock. `Emt.now()` only reads it.
