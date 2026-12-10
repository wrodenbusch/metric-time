# Status — libs/clojure (com.earthmetrictime/emt-clj 0.1.0-SNAPSHOT)

Tested against specification 1.0 draft 5; not published anywhere.

## What was run

`clojure.test` in the official `clojure:temurin-21-tools-deps` Docker image, with the Java library installed
from `libs/java` into a private local Maven repository (mounted at `/m2`):

    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp/home -v /tmp/emt-clj-home:/tmp/home -v /tmp/emt-m2/repository:/m2 \
      -v "$PWD":/w -w /w/libs/clojure clojure:temurin-21-tools-deps clojure -Sdeps '{:mvn/local-repo "/m2"}' -M:test

Result with Clojure **1.12.0** and again with **1.11.4** (overridden through `-Sdeps`), both on JDK 21:
**17 tests, 14 763 assertions, 0 failures, 0 errors**, and no reflection warnings. The suite reads the whole
of `vectors/vectors.json` (repository root, or `$EMT_VECTORS`) with section sizes pinned:

- `instants`: all **6576 rows, none skipped** — the nine fields (scalar functions and the `fields` map, which is
  asserted to have no `:year`), all fourteen written forms, `to-emt` on `Instant`, `OffsetDateTime` and
  `ZonedDateTime`, `emt` from fields, lossless `parse` of 14- and 18-digit forms, and printing with `pr-str` then
  reading back through the `#emt` reader. Per row these are folded into two assertions, which is why the assertion
  count is lower than in other libraries.
- `java.util.Date` on the rows that are whole milliseconds; `compare`, `sort` and `sorted-set` over all rows.
- `parse_ok` 29, `parse_bad` 41 (`try-parse` gives nil, `parse` throws), `parse_url_ok` 3, `time_ok` 9, `time_bad` 17,
  `years` 863, `plus_years` 9 (`:clamp` and `:error`), `durations` 9, `duration_ok` 17, `duration_bad` 20,
  `duration_roundtrip` 200 × 5 forms, `roundtrip` 407 at 12/14/18 digits, `spoken` 1000.
- The `#emt` and `#emt/instant` tags through `data_readers.clj`, including a literal in source code and `*print-dup*`.

`mvn clean package` with the `pom.xml` here was run once in `maven:3.9-eclipse-temurin-17`; the resulting jar
contains `earthmetrictime/core.clj` and `data_readers.clj`. Using that jar from another project was not tried.

## Not verified

- Clojure older than 1.11, ClojureScript and Babashka (the Java library is JVM-only), JDKs other than 21.
- AOT compilation, and Leiningen or Boot projects.
- Reading `#emt` before `earthmetrictime.core` has been loaded fails by design (the reader var is unbound); only
  the documented order was tested.

## Notes

- Depends on `com.earthmetrictime/emt`, itself unpublished: install it locally first.
- The unqualified `#emt` tag was asked for explicitly; `#emt/instant` is registered as well for code bases that
  reserve unqualified tags for Clojure.
- Licence: none chosen by the owner. The POM has no `<licenses>` element and there is no LICENSE file.
- Nothing here sets a clock; `now` only reads it.
