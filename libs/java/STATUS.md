# Status: libs/java

Everything in this directory was compiled and its tests run on this machine (Linux x86-64) in the
official Maven Docker images. Nothing has been published.

## What was run

Command, from the repository root (the root is mounted so the tests can read `vectors/vectors.json`):

    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e MAVEN_CONFIG=/tmp/.m2 \
      -v /tmp/emt-java-m2:/tmp/.m2 -v "$PWD":/w -w /w/libs/java \
      maven:3.9-eclipse-temurin-17 mvn -B -Dmaven.repo.local=/tmp/.m2/repository clean verify

Last run on 2026-12-10 against spec **1.0-draft5** (the "earliest instant in the interval" parse rule for instants
and, since draft 5, for durations; the `roundtrip`, `duration_ok` / `duration_bad`, `duration_roundtrip` and
`spoken` vectors), BUILD SUCCESS,
0 failures, 0 errors, 0 skipped on each JDK:

- **JDK 17 and JDK 21: 34 tests** (core 26, Jackson 2: 3, Jackson 3: 3, Joda 2). JDK 21 was re-run for this draft.
- After the 2026-12-10 `yearLength` range fix (new `CalendarRangeTest`), **JDK 17 was re-run: 35 tests** (core 27),
  BUILD SUCCESS; JDK 8 and 21 were not re-run for that change.
- **JDK 8: 31 tests** (core 26, Jackson 2: 3, Joda 2). The Jackson 3 module needs Java 17 and is left out of
  the build on older JDKs by a Maven profile; it was therefore not built or run on JDK 8.

| Image | JVM |
|---|---|
| `maven:3.9-eclipse-temurin-8` | 1.8.0_504 (compiled with `-source 1.8 -target 1.8`) |
| `maven:3.9-eclipse-temurin-17` | 17.0.20 (compiled with `--release 8`; `emt-jackson3` with `--release 17`) |
| `maven:3.9-eclipse-temurin-21` | 21.0.12 (compiled with `--release 8`; `emt-jackson3` with `--release 17`) |

**Java 8 compatibility is kept and verified**: the sources compile against the Java 8 API and the whole
suite passes on a Java 8 JVM.

## Vector coverage (`vectors/vectors.json`, read from the repository, not copied)

The tests assert the row counts, so a short or missing file fails rather than passing vacuously.

| Section | Rows | Result |
|---|---|---|
| `instants` | 6576 of 6576, none skipped | every field and all 14 written forms, field for field |
| `parse_ok` | 29 | pass |
| `parse_bad` | 41 | all rejected |
| `parse_url_ok` | 3 | pass |
| `time_ok` | 9 | pass |
| `time_bad` | 17 | all rejected |
| `years` | 863 | start day and length, plus first/last-day checks |
| `plus_years` | 9 | clamp mode; error mode throws exactly on the clamped rows |
| `durations` | 9 | pass; every written form parses back to a value no larger in magnitude, `format(parse(s))` reproduces it (apart from the sign of a negative zero), and 14 or 18 decimals of a day parse back to the exact nanoseconds |
| `duration_ok` | 17 | `EmtDuration.parseNanos` (BigInteger) and `EmtDuration.parse` (`java.time.Duration`) both give the row's nanoseconds exactly |
| `duration_bad` | 20 | all rejected by both |
| `duration_roundtrip` | 200 | for d18, d14, md15, ud12 and d6: `formatNanos(ns)` gives the string, `parseNanos`/`parse` give `parsed_*`, `format(parse(s))` gives `s`; the first four carry `ns` exactly |
| `spoken` | 1000 | `EmtTime.spoken(millidays)`, `EmtTime#toSpoken()` and `EmtInstant#toSpoken()` all match |
| `roundtrip` | 407 | at 12, 14 and 18 digits: `formatStamp`/`formatMjd` equal `stampN`/`mjdN`; parsing the stamp, restricted, URL and day-count forms gives `parsedN`; `format(parse(s), p) == s`; `time18` formats and parses to the row's nanoseconds of day |

All 6576 instants (years -5000 to 20000) fit in `java.time.Instant`, so nothing is skipped for range.

Beyond the vectors, over all 6576 instants:

- `parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day` for stamp, restricted, URL and day-count
  forms at precisions 0, 1, 3, 5, 9, 14 and 18; the fraction arithmetic and the earliest-instant rule are
  checked against an independent `BigInteger` computation at all precisions 1-18.
- `parse(format(t, p)) == t` exactly for every p from 14 to 18, in the stamp, restricted, URL, day-count
  and time-alone forms; `format(parse(s), p) == s` for every string the formatters produce.
- Adapters: `Instant`, `OffsetDateTime`, `ZonedDateTime` (including non-UTC zones), `LocalDate` as a UTC
  day, `java.sql.Timestamp` (exact), `java.util.Date` and epoch milliseconds (floor), `TemporalAccessor`
  (`Instant.from`, `OffsetDateTime.from`, `ZonedDateTime.from`, `LocalDate.from`) and
  `TemporalQuery` (`query(EmtInstant::from)`).
- Independent oracles: `java.time`'s `IsoFields.WEEK_BASED_YEAR` / `WEEK_OF_WEEK_BASED_YEAR` /
  `DayOfWeek` / `JulianFields.MODIFIED_JULIAN_DAY`, and Joda-Time's `weekyear` / `weekOfWeekyear` /
  `dayOfWeek`, agree with `getWeekYear()`, `getWeek()+1`, `getWeekday()+1`, `getMjdDay()` on every row.
- Jackson 2 (`emt-jackson`, tested with 2.17.2) and Jackson 3 (`emt-jackson3`, tested with 3.2.4; same tests):
  the default module writes **18-digit** stamps and times (values and map keys) and round-trips
  every row exactly; all 407 `roundtrip` rows are written as `stamp18`/`time18` and their 12-, 14- and 18-digit
  stamps and day counts read back as `parsedN`; 14-digit output is read back exactly; `new EmtModule(5)`/`(9)` output equals `stamp5`/`stamp9`; the Unix-nanosecond mode
  (`EmtModule.lossless()`) round-trips every row; all forms are read whichever mode wrote them;
  every `parse_bad` and `time_bad` string is rejected through JSON; JSON numbers are rejected.
- Joda-Time: millisecond floor on every row, zone independence.
- Also: range limits (`Instant.MIN`/`MAX`), precision argument checks, Java serialization, `now(Clock)`.

## SPEC section 4 guards (measured, in `InteropGuardTest`)

- Apache Commons Validator 1.9.0 `EmailValidator` (with and without local addresses) and `UrlValidator`
  **reject** `2026@346.534`, `2026@046.534`, `2026@100.5`. Asserted.
- **Hibernate Validator 6.2.5.Final `@Email` ACCEPTS all three stamps as e-mail addresses.** This is a
  real hazard, not a pass. The test asserts the acceptance so that the README warning stays accurate and
  a future change is noticed. Only 6.2.5 (the `javax.validation` line, the last that runs on Java 8) was
  run; the 8.x/9.x `jakarta.validation` line was **not tested**, though its e-mail check is believed
  unchanged.
- `http://2026@046.534/` parses with user-info `2026` and host `046.534` (`java.net.URL`); the
  `formatUrl` form in a path does not. Asserted.

## Design notes and limits

- `EmtInstant` implements `TemporalAccessor` (read-only fields) but **not `Temporal`**, and there is no
  custom `Chronology` or `TemporalField` for week-year/day. It deliberately does not support
  `ChronoField.YEAR` or any month field.
- `java.sql.Date` / `java.sql.Time` passed to `EmtInstant.of(Date)` are read by their millisecond value;
  this path is implemented but **not covered by a test**.
- Duration parsing returns `BigInteger` nanoseconds (`parseNanos`, any size) or a `java.time.Duration` (`parse`,
  which throws `DateTimeParseException` beyond `Duration`'s range of about ±292 billion years).
- Precision arguments above 18 throw `IllegalArgumentException` (the reference does not bound them when
  formatting; the spec says 1-18).
- Years are limited to what `Instant` holds (about ±1 000 000 000); day counts to 12 digits.
- No JPMS `module-info.java`; the jars carry `Automatic-Module-Name` (`com.earthmetrictime`,
  `.jackson`, `.jackson3`, `.joda`). Not tested on the module path.
- Not tested: Android, GraalVM native image, Jackson 2 versions other than 2.17.2, Jackson 3 versions other than
  3.2.4, Kotlin interop, Gradle consumption.
- Javadoc builds: `mvn clean verify javadoc:javadoc` succeeds on JDK 17 (all four modules) and
  `mvn -DskipTests package javadoc:javadoc` on JDK 8 (three modules), with `maven-javadoc-plugin` 3.12.0 configured
  in the parent POM as `doclint=all,-missing` and `failOnWarnings=true`: **0 errors, 0 warnings**. The `missing`
  group is switched off on purpose — with it on, javadoc reports more than 114 absent `@param`/`@return` tags
  (its output stops at 100 per module) on methods that have a summary sentence but no tag blocks; those tags have not been
  written. No other class of doc defect was reported. No sources/javadoc jars, signing or Central publishing
  configuration yet.

## Licence

The owner has not chosen a licence. The POMs have no `<licenses>` element (Maven does not require one;
Maven Central will). No LICENSE file was added.
