# Pre-release review: `libs/java` (Maven `com.earthmetrictime:emt*` 0.1)

**Verdict: READY AFTER FIXES.** The calendar and parser code is correct. Two things stop a 0.1 release today: Maven Central would reject the POMs as they stand, and the JSON deserializer can be tied up for minutes by a single crafted string.

Reviewed 2026-12-10 by an independent agent, read-only. What I ran:

- `mvn -o clean verify` in a temporary copy (`/tmp/rev-java`) on `maven:3.9-eclipse-temurin-17`: 35 tests (core 27, Jackson 2: 3, Jackson 3: 3, Joda 2). BUILD SUCCESS.
- The same on `maven:3.9-eclipse-temurin-8`: 32 tests (Jackson 3 is left out on JDK 8). BUILD SUCCESS.
- **A differential fuzz against `reference/emt_ref.py`: 368 720 cases, 0 real mismatches.** The cases covered:
  - every formatter at random precisions 0–18, plus all field accessors, over the whole `Instant` range including `Instant.MIN` and `Instant.MAX`;
  - `parse`, `parseUrl` and `EmtTime.parse` on valid strings and on mutated ones (non-ASCII digits, `MJD `, negative day counts);
  - formatting and parsing durations, including Greek `μd` and the micro sign `µd`;
  - `plusYears` in both clamp and error modes.

  The only differences were 556 stamps whose years lie beyond what `java.time.Instant` can hold. Java rejects those and the unbounded reference accepts them, which is the expected platform limit.

## Correctness against the spec: no defects found

- **Floor division.** Day and time-of-day splitting uses `Math.floorDiv`/`floorMod` (`EmtInstant.java:68-69`). Weekday uses `floorMod` (`EmtCalendar.java:57`). The BigInteger paths correct BigInteger's truncating division to a floor (`EmtFormat.java:166`, `EmtInstant.java:162`).
- **Truncation, never rounding.** `fracUnits` (`EmtFormat.java:55-63`) is exact integer arithmetic. Negative day counts are written correctly (`EmtFormat.java:131-139`, e.g. `mjd-0.750`).
- **Earliest-instant parse rule.** `EmtFormat.earliest` (`:159-170`) handles instants and `EmtDuration.parseNanos` (`:150-163`) handles durations. Both match the reference bit for bit in the fuzz.
- **Strict parsing.** The regexes are the reference's, and `matches()` anchors them. Java's `[0-9]` matches ASCII digits only. Strings that must be refused are refused: a non-canonical year, `-0000`, a day that does not exist in its year, `mjd-0`.
- **Range.** Years are limited to what `Instant` holds (about ±10⁹), and there is a regression test at the edges (`CalendarRangeTest`). Out-of-range input gives `DateTimeParseException` or `DateTimeException`, never wrong output.
- **No bare `year`.** There is no public `getYear()`/`year()`; the accessor is `getWeekYear()`. `ChronoField.YEAR` is deliberately unsupported (`EmtInstant.java:569-586`).
- **Vectors.** The tests read the shared `vectors/vectors.json` from the repository root. They assert every section's row count, and those counts match the file (instants 6576, roundtrip 407, spoken 1000, and so on). A missing file fails loudly: when `SPEC.md` was absent from my first temp copy, 17 tests errored rather than being skipped.
- **No floats anywhere.** Only `long` and `BigInteger` are used. Jackson refuses JSON numbers.

## Blockers

1. **Unbounded `BigInteger` parse in the Jackson deserializers lets one JSON string pin a CPU (denial of service).**
   - Where: `emt-jackson/.../EmtModule.java:77-86`, and the same code in `emt-jackson3/.../EmtModule.java`.
   - What happens: `read()` treats any string made only of digits as Unix nanoseconds and calls `new BigInteger(text)` on it, with no length check. Converting a long run of digits to a `BigInteger` takes time that grows with the square of its length.
   - Measured on the core parser, which has the same pattern: 200 000 digits take about 1 s. A request of 1 MB + 5 MB of digits had not finished after 5 minutes (I killed it).
   - Jackson 2.15+ allows strings of up to 20 million characters by default. So a single field such as `{"t":"111…"}` in an untrusted request body ties up a thread for minutes to hours.
   - Fix: return an error (`handleWeirdStringValue`) when a digit string is longer than 22 characters. 21 digits plus a sign covers ±3.2×10²⁸ ns, more than `Instant`'s range. Add a test for it.
2. **Maven Central would reject the POMs as they stand.**
   - Missing: an `<scm>` section (url, connection, developerConnection), required by Central. Sources and javadoc jars (`maven-source-plugin`, and `maven-javadoc-plugin` bound to the `jar` goal). GPG signing (`maven-gpg-plugin`). A publishing plugin (`org.sonatype.central:central-publishing-maven-plugin`) or an equivalent deploy setup. STATUS.md:110 already admits none of this exists.
   - Fix: add a `release` profile in `pom.xml` with these plugins and add `<scm>`.
   - Change the version from `0.1.0-SNAPSHOT` to `0.1.0` in all five POMs: `pom.xml:8`, then `emt/`, `emt-jackson/`, `emt-jackson3/` and `emt-joda/` (each at line 8). `mvn versions:set -DnewVersion=0.1.0` does it.
   - **Namespace.** The groupId `com.earthmetrictime` is free: Central search returns 0 hits, and `repo1.maven.org/maven2/com/earthmetrictime/` returns 404. But Central only grants a `com.<domain>` namespace after a DNS TXT record on `earthmetrictime.com` proves the publisher controls that domain. Confirm the owner controls the domain before release; otherwise switch to `io.github.<account>`.

## Should-fix

1. **STATUS.md:116-119 still says "The owner has not chosen a licence … The POMs have no `<licenses>` element … No LICENSE file was added."** All three statements are now false. Replace with: dual-licensed MIT OR Apache-2.0, with `LICENSE-MIT` and `LICENSE-APACHE`.
2. **The README has no licence section** (`README.md`). Add "Licensed under either of MIT or Apache-2.0 at your option."
3. **Maven reads two `<license>` entries as ambiguous** (`pom.xml:17-20`): it could mean "both apply" or "pick one". Add `<comments>Dual-licensed: use under either licence, at your option</comments>`, or use the SPDX-style name `MIT OR Apache-2.0`. Use the canonical URLs `https://opensource.org/licenses/MIT` and `https://www.apache.org/licenses/LICENSE-2.0.txt`.
4. **The LICENSE files are not packaged in the jars.** Add `LICENSE-*` to `META-INF` through a `<resources>` entry, or through `maven-jar-plugin`/`maven-remote-resources-plugin`. Apache-2.0 expects the licence text to travel with the binary.
5. **Releasing on a JDK older than 17 silently drops a module.** The `emt-jackson3` module joins the build only on JDK 17+ (`pom.xml:117-125`), so a release run on JDK 8–16 publishes everything except `emt-jackson3`, with no error. Either document "release with JDK 17+" and add a `maven-enforcer-plugin` `requireJavaVersion [17,)` rule inside the release profile, or make the release fail if the module is missing.
6. **`EmtDuration.parseNanos` / `parse` has the same quadratic parse on unbounded integer digits** (`EmtDuration.java:152`). It is lower exposure because no deserializer calls it, but it is public API that callers will feed untrusted text. Cap the integer part at about 30 digits, or reject before calling `new BigInteger`. `Duration` cannot hold anything longer anyway, and `parseNanos` gains nothing real from more.
7. **No `developers` email or `organization`, and an unverified project URL.** Central accepts a name alone, but `https://earthmetrictime.com` (`pom.xml:13`, `emt/pom.xml:14`) should resolve to something that describes the library before it is advertised as the project URL. Child POMs `emt-jackson`, `emt-jackson3` and `emt-joda` inherit it. Fine.
8. **Untested adapter path.** STATUS.md:96 says the `of(java.sql.Date)` / `java.sql.Time` path (`EmtInstant.java:127-135`, the `UnsupportedOperationException` catch) has no test. The code is correct, but a public adapter for 0.1 should have a test of a few lines.
9. **JDK 8 test count in STATUS.md:24 is stale.** It says JDK 8 ran 31 tests and was not re-run after `CalendarRangeTest` was added. I re-ran it: 32 tests pass on JDK 8. Update the line.

## Nits

1. **README duration example** (`README.md`, written-forms table): `62.5md` is listed as output of `EmtDuration.format(duration, unit, precision)`. At the default of 3 it writes `62.500md`; `62.5md` needs precision 1. Say so, or show `62.500md`.
2. **Default JSON output looks noisy.** The Jackson default writes 18-digit stamps (`"2026@346.534120000000000000"`). 14 digits are already lossless (SPEC §3), so `DEFAULT_PRECISION = 14` would read better with no loss. This is a design choice, but changing it after 0.1 changes wire output.
3. **Lenient Unix-nanosecond strings.** Jackson's Unix-nanosecond reader accepts leading zeros and `"-0"` (`EmtModule.java:79-85`). Harmless, but the rest of the library is strict. Reject `^-?0[0-9]` for symmetry.
4. **Unpinned build plugins.** `maven-resources`, `maven-install`, `maven-deploy`, `maven-clean` and `maven-site` are not pinned, and there is no `project.build.outputTimestamp`. Pin them and set the timestamp for reproducible jars.
5. **Public names containing "year".** `EmtCalendar.yearStart(long)`, `yearLength(long)` and `EmtInstant.getYearLength()` take or describe a week-year. They are not a bare `year` field, so they are compliant. `weekYearStart` / `weekYearLength` would make the rule self-evident. Rename now or never.
6. **Missing `Temporal` hooks.** `EmtInstant` has no `minusDays`, `truncatedTo` or `plus(long, TemporalUnit)`. That is acceptable for 0.1, and the omission of `Temporal` is documented.
7. **JSON logs and log scrubbers.** If the Jackson module is used for JSON structured logs, an e-mail-redacting log scrubber can delete the stamp (SPEC §4.3). One sentence in the module Javadoc pointing at `lossless()` or ISO fields for logs would help.

## SPEC §4 guards (stamps look like e-mail addresses)

All the required guards are present and honest:

- `InteropGuardTest` measures the real third-party validators. Commons Validator rejects all three stamps.
- Hibernate `@Email` **accepts** them, and the test asserts that, so the README warning cannot go stale.
- `http://2026@046.534/` is parsed by `java.net.URL` as user `2026` at host `046.534`, and the test asserts it.
- The README carries all six §4 instructions.
- The library has no e-mail, URL or mention validators of its own, so §4.1's "own validators" clause is satisfied vacuously.
- Not tested: the jakarta Hibernate Validator 8/9 line (STATUS says so).

## Security and supply chain

- The core jar has zero runtime dependencies.
- Runtime dependencies of the adapter modules: `jackson-databind` 2.17.2 or 3.2.4, and `joda-time` 2.12.7. I know of no open advisories for them. Consider declaring `jackson-databind` with a version range note, or document the floor.
- Test-scoped dependencies do not reach consumers.
- The serialized form is just the wrapped `java.time.Instant`. `readResolve` rebuilds the object through the validating constructor (`EmtInstant.java:651-653`, `EmtTime.java:338-340`), so a forged stream cannot create an inconsistent object.
- No reflection, no file or network I/O outside the tests, and no build-time code generation.
- The only real security finding is the input-length issue: blocker 1 and should-fix 6.
