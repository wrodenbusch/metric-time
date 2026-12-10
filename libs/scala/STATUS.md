# Status — libs/scala (emt-scala_3 0.1.0-SNAPSHOT)

Tested against specification 1.0 draft 5; not published anywhere.

## What was run

Built and tested with Maven (`scala-maven-plugin` 4.9.2, Scala **3.3.6**, munit 1.0.4) in the official
`maven:3.9-eclipse-temurin-17` and `-21` Docker images, against the Java library installed from `libs/java`
into a private local repository:

    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e MAVEN_CONFIG=/tmp/.m2 -v /tmp/emt-m2:/tmp/.m2 \
      -v "$PWD":/w -w /w/libs/java  maven:3.9-eclipse-temurin-17 mvn -B -q -DskipTests -Dmaven.repo.local=/tmp/.m2/repository -pl emt -am install
    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e MAVEN_CONFIG=/tmp/.m2 -v /tmp/emt-m2:/tmp/.m2 \
      -v "$PWD":/w -w /w/libs/scala maven:3.9-eclipse-temurin-17 mvn -B -Dmaven.repo.local=/tmp/.m2/repository clean verify

Result on JDK 17 and on JDK 21: **15 tests, 0 failures, 0 skipped**; the code compiles with `-Werror`.
The suite reads the whole of `vectors/vectors.json` (repository root, or `$EMT_VECTORS`) with section sizes pinned:

- `instants`: all **6576 rows, none skipped** — every field accessor, all fourteen written forms, `toEmt` /
  `emtStamp` / `emtDate` / `emtTime` on `Instant`, `OffsetDateTime` and `ZonedDateTime`, the `Emt(…)` extractor
  and constructor, the `emt"…"` interpolator, `parseEmt` / `parseEmtOption` / `parseEmtUrl`, the `EmtStamp`
  extractor, and `Ordering[EmtInstant]`.
- `parse_ok` 29, `parse_bad` 41 (a `Left`/`None`, and the throwing variants throw), `parse_url_ok` 3, `time_ok` 9,
  `time_bad` 17, `years` 863, `plus_years` 9 (clamp and `plusYearsStrict`), `durations` 9 (formatted from
  `FiniteDuration`), `duration_ok` 17, `duration_bad` 20, `duration_roundtrip` 200 × 5 forms, `roundtrip` 407 at
  12/14/18 digits, `spoken` 1000.
- One `duration_ok` row (`123456789.123456789d`) is beyond `FiniteDuration`: `parseEmtDuration` returns it as a
  `BigInt`, and the test asserts that `parseFinite` is a `Left` and `toFinite` is `None` for exactly that row.

## Not verified

- Scala 2.13: not supported (the sources use Scala 3 `extension` and `given` syntax). No cross-build exists.
- Scala versions other than 3.3.6 (3.4+, 3.5+ …), Scala.js and Scala Native (the Java library is JVM-only).
- An sbt build: there is none; the Maven coordinates work from sbt but that was not exercised.
- `java.util.Date` is covered by a spot check only, not by every row.
- Compile-time validation of `emt"…"`: not implemented; the interpolator validates when evaluated.

## Notes

- The artifact depends on `com.earthmetrictime:emt`, which is itself unpublished: install it locally first.
- Licence: none chosen by the owner. The POM has no `<licenses>` element and there is no LICENSE file.
- Nothing here sets a clock; `Emt.now()` only reads it.
