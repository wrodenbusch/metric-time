# Status — libs/clojure (org.earthmetrictime/emt-clj 0.1.0)

Version 0.1.0, spec 1.0-draft7. 29 tests (18 578 assertions) pass on JDK 8, 11 and 21 with Clojure 1.11.4.
They also pass with Clojure 1.12.0 on JDK 21. The tests read every section of the shared `vectors/vectors.json`.
The built jar was used from a separate project. Not published anywhere.

## What was run

`clojure.test` in the official `clojure:temurin-{8,11,21}-tools-deps` Docker images. The Java library was
first installed from `libs/java` (version 0.1.0) into a private local Maven repository, mounted at `/m2`:

    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp/home -v /tmp/d6-clj-home:/tmp/home -v /tmp/d6-java-m2/repository:/m2 \
      -v "$PWD":/w -w /w/libs/clojure clojure:temurin-21-tools-deps clojure -Sdeps '{:mvn/local-repo "/m2"}' -M:test

Results on 2026-12-11: **29 tests, 18 578 assertions, 0 failures, 0 errors**, with no reflection warnings, in four runs:
- Clojure 1.11.4 (the version `deps.edn` declares) on JDK 8;
- Clojure 1.11.4 on JDK 11;
- Clojure 1.11.4 on JDK 21;
- Clojure 1.12.0 on JDK 21 (set through `-Sdeps`).

The suite reads the whole of `vectors/vectors.json` (from the repository root, or `$EMT_VECTORS`) and checks each section's row count:

- `instants`: all **6576 rows, none skipped**. Covered: the nine fields (scalar functions and the `fields` map, which is
  asserted to have no `:year`), all fourteen written forms, `to-emt` on `Instant`, `OffsetDateTime` and
  `ZonedDateTime`, `emt` from fields, lossless `parse` of 14- and 18-digit forms, and printing with `pr-str` then
  reading back through `#emt/instant` and through `clojure.edn` with `emt/data-readers`. Each row's checks are folded into two
  assertions, so the assertion count is lower than in other libraries.
- `java.util.Date` on the rows that are whole milliseconds. `compare`, `sort` and `sorted-set` over all rows.
- `parse_ok` 29; `parse_bad` 41 (`try-parse` gives nil, `parse` throws); `parse_url_ok` 3; `time_ok` 9; `time_bad` 17;
  `years` 863; `plus_years` 9 (`:clamp` and `:error`); `durations` 9; `duration_ok` 27; `duration_bad` 26;
  `duration_roundtrip` 200 × 5 forms; `roundtrip` 407 at 12/14/18 digits; `spoken` 1000.
- Draft 6, all of each section:
  - `words` 377: `labels` and the five label functions, all six `words` styles, `parse-words` and `try-parse-words` on every style except `:display`, and "Autumn" read as "Fall".
  - `words_bad` 17: `try-parse-words` gives nil and `parse-words` throws.
  - `recur_quarter` 60, with the weekday as an integer and as a `DayOfWeek`.
  - `recur_year` 25.
  - `next_quarterly` 60.
- Draft 7, all of each section: `units` 5 (the constants `DAY` … `MICRODAY` and `parse-duration` of each symbol);
  `duration_units` 52 (`format-duration` in `:dd` and `:cd`, parsed back); `duration_words` 50 (`duration-words`, auto
  and fixed units, both styles, each read back by `parse-duration-words`); `duration_words_ok` 19; `duration_words_bad` 24
  (all throw); `moons` 377 (`moon`, `day-of-moon`, `labels`, `words :moon`, read back by `parse-words`); `moons_bad` 14.
- Fixes from the 2026-12-10 review, each with a test:
  - Only `#emt/instant` is printed and registered; reading an unqualified `#emt` fails.
  - A non-string literal gives an `ex-info` that names the tag.
  - A double, ratio or decimal is refused at all 19 integer entry points.
  - `try-parse` accepts a `StringBuilder`.
  - `plus-years` with an unknown mode names the valid choices.
  - `spoken` gives a clear error for a value it cannot use.
  - `of-mjd-day` was added.
  - `pom.xml` and `deps.edn` declare the same versions.

**Jar used from another project:** `mvn clean package` with this `pom.xml` (in `maven:3.9-eclipse-temurin-17`). The jar holds
`earthmetrictime/core.clj`, `data_readers.clj`, `META-INF/LICENSE-MIT` and `META-INF/LICENSE-APACHE`. A scratch
`deps.edn` project used that jar through `:local/root` together with `emt` 0.1.0, under Clojure 1.11.4 on JDK 21. In it:
- `(require 'earthmetrictime.core)` worked;
- `#emt/instant` read through the jar's `data_readers.clj`;
- `pr-str` followed by `read-string` gave the same instant back;
- `words` worked;
- the licence was found as a resource.

## Not verified

- ClojureScript and Babashka (the Java library runs only on the JVM), AOT compilation, Leiningen and Boot projects.
- Reading `#emt/instant` before `earthmetrictime.core` has been loaded fails by design (the reader var is unbound).
  Only the documented order was tested.
- A Clojars deploy: not run.

## Release prerequisites (owner)

1. Publish `org.earthmetrictime/emt` 0.1.0 to Maven Central first (`libs/java`, see its STATUS.md). Until then
   this library cannot be resolved by anyone.
2. Clojars accepts the reverse-domain group `org.earthmetrictime` only after a DNS TXT record on earthmetrictime.org
   verifies it. None exists today.
3. A Clojars deploy token. Then `mvn deploy` with a Clojars `<distributionManagement>`, or `deps-deploy`.

## Notes

- The unqualified `#emt` tag was originally asked for. The release review found it breaks the Clojure and edn rule
  that unqualified tags are reserved, and it would have been written into every persisted value. It is now
  `#emt/instant` only, and the README shows how to opt in to `#emt` at a REPL.
- Licence: MIT OR Apache-2.0, at your option. See `LICENSE-MIT` and `LICENSE-APACHE`. Both texts are packaged in the jar.
- Nothing here sets a clock. `now` only reads it.
