# Pre-release review: libs/clojure (`com.earthmetrictime/emt-clj`)

**Verdict: READY AFTER FIXES.** The wrapper is correct against the full vector suite. Four things must change before a 0.1 goes to Clojars: the reserved `#emt` tag, the silent float truncation that contradicts the README, the unpublished SNAPSHOT dependency, and the stale licence text in STATUS.md.

Reviewed 2026-12-10 at commit 22954d9, read-only. Reproduced in a temporary copy: built `libs/java/emt` with `maven:3.9-eclipse-temurin-17` into a private local repository, then ran `clojure -M:test` in `clojure:temurin-21-tools-deps`. Result: **17 tests, 14 763 assertions, 0 failures, 0 errors**, which matches STATUS.md. No reflection warnings. I also ran an edge-case probe script; the results are quoted below.

## What is solid

- Every function passes straight through to `EmtInstant`/`EmtTime`/`EmtDuration`, so no calendar logic is re-implemented. The protocol covers `EmtInstant`, `Instant`, `OffsetDateTime`, `ZonedDateTime` and `Date`, and every one of them goes through the instant.
- The tests cover every section of `vectors.json` with section sizes pinned: all 6576 instants with none skipped, plus parse_ok/bad, parse_url_ok, time_ok/bad, years, plus_years (both modes), durations, duration_ok/bad/roundtrip, roundtrip and spoken. The `fields` map is asserted field-for-field and asserted to have no `:year`.
- Naming follows the spec: `:week-year` / `week-year`, no `year` anywhere, and `?`-suffixed booleans.
- Large values come back as BigInt (`unix-nanos`, `nanos-between`, `parse-duration`), so nothing overflows across −5000..20000.
- Supply chain is clean. The runtime dependencies are only Clojure and the Java `emt` artifact. The Java artifact's jackson, commons-validator and hibernate-validator dependencies are all `test` scope (`libs/java/emt/pom.xml:17-38`). There is no AOT, no code that runs at load time beyond `defmethod`/`extend-protocol`, no network access, and no clock writes. `data_readers.clj` maps only to this library's own var.
- The coordinates are free. As of 2026-12-10, `clojars.org/api/artifacts/com.earthmetrictime/emt-clj`, `/api/groups/com.earthmetrictime` and `repo1.maven.org/maven2/com/earthmetrictime/` all return 404.

## Blockers

### B1. The unqualified `#emt` tag is published in a library jar and written into every printed value
`src/data_readers.clj:4`, `src/earthmetrictime/core.clj:253-256`, README "An `EmtInstant` prints as".

Clojure documents reader tags without a namespace as reserved for Clojure, and the edn spec reserves unprefixed tags for edn built-ins. Registering `emt` in a published `data_readers.clj` has two consequences:
- If any other jar on the classpath also maps `emt`, Clojure throws `Conflicting data-reader mapping` when it starts, and the user's application won't start.
- Worse, `print-method` writes `#emt "..."`. Every EDN file, log or database column produced with `pr-str` therefore hard-wires the reserved tag into persisted data. Changing that after release breaks every reader of that data, which is why this has to be settled before 0.1.

The README admits the convention and then ships the violation anyway.

**Fix:** print as `#emt/instant "..."` and register only `emt/instant` in `data_readers.clj`. If the owner still wants `#emt` at the REPL, document `(set! *data-readers* (assoc *data-readers* 'emt #'emt/read-emt))` as an opt-in instead of shipping it. Update `core_test.clj:196-201` and the README. A more collision-proof alternative is `#earthmetrictime/instant`.

### B2. Floating-point arguments are silently truncated, contradicting the README's "no floating point is accepted anywhere"
`core.clj:54, 59, 115-150, 196-198, 205, 241`; README "No floating point is accepted or produced anywhere".

`(int x)` and `(long x)` truncate doubles. Probe results:
```
(emt/emt 2026 1.9)                  => #emt "2026@001.000000000000000000"
(emt/emt 2026.7 1)                  => #emt "2026@001..."
(emt/emt 2026 346 4.6e13)           => #emt "2026@346.532407407407407407"
(emt/of-epoch-millis 1.5)           => 1 ms
(emt/plus-days t 1.9)               => +1 day
(emt/plus-years t 1.5)              => +1 year
(emt/stamp t 5.5), (format-duration n :d 3.9)   accepted
```
Only `of-unix-nanos` and `format-duration`'s nanos argument reject doubles. This breaks a documented guarantee and the spirit of SPEC §4.5/§5.4. Making it strict later is a breaking change.

**Fix:** a private `(defn- ->long [x] (if (int? x) (long x) (throw (IllegalArgumentException. ...))))`, with a matching `->int`, used at every argument that is coerced. BigInt within range could also be accepted. Add tests for `1.5` at each entry point.

### B3. The release depends on an unpublished SNAPSHOT
`pom.xml:7, 36-37`, `deps.edn:6`.

`emt-clj` 0.1.0-SNAPSHOT depends on `com.earthmetrictime/emt 0.1.0-SNAPSHOT`, which is not on Maven Central or Clojars (404 above). A Clojars release with that dependency can't be resolved by anyone.

**Fix:** publish `com.earthmetrictime/emt` 0.1.0 to Maven Central first, then set both version strings to `0.1.0` in `pom.xml` and `deps.edn` together. Remove the "install it into your local Maven repository first" comment (`deps.edn:2-3`) and update the README's Install section to show `{com.earthmetrictime/emt-clj {:mvn/version "0.1.0"}}`.

Procedural point: Clojars only allows reverse-domain groups after the group is verified with a DNS TXT record on `earthmetrictime.com`. No TXT record exists today (`dig TXT earthmetrictime.com` is empty). Set it up before the deploy, or the upload is refused.

### B4. STATUS.md says there is no licence
`STATUS.md:43`: "Licence: none chosen by the owner. The POM has no `<licenses>` element and there is no LICENSE file."

All three statements are false since commit da6d34c (the POM lists MIT and Apache-2.0, and both LICENSE files exist). A shipped doc that says "no licence" can make users and scanners treat the jar as all-rights-reserved.

**Fix:** replace it with "Licensed under MIT OR Apache-2.0, at your option; see LICENSE-MIT and LICENSE-APACHE."

## Should-fix

1. **`pom.xml` has no `<scm>`** (insert after line 11). Clojars shows the source link from it and cljdoc needs it to find sources and docs. Add `<scm><url>https://github.com/wrodenbusch/metric-time</url><connection>scm:git:https://github.com/wrodenbusch/metric-time.git</connection><tag>v0.1.0</tag></scm>`. Point it at whichever public repo will actually host the source; the Java POM has the same gap.
2. **Dual licence semantics** (`pom.xml:12-15`). Two `<license>` entries are read by some tools as MIT AND Apache. Add `<comments>MIT OR Apache-2.0, at your option</comments>` to each entry, add a "Licence" section to the README, and copy both LICENSE files into the jar (a `<resource>` with `targetPath META-INF`). Today the jar contains only `core.clj` and `data_readers.clj`.
3. **The README makes Java and Clojure version claims that weren't tested** (README "Clojure 1.11 or later, Java 11 or later"). Only JDK 21 was run. The Java library targets 1.8 and Clojure 1.12 runs on 8, so "Java 11" is neither the real minimum nor tested. Run the suite once on `clojure:temurin-11` (and on 8 if 8 is claimed), or state "tested on JDK 21". The POM also pins `org.clojure/clojure 1.12.0` while claiming 1.11 support. Declare `1.11.4` (or `provided` scope) so the library doesn't drag consumers' Clojure version up under Maven/Leiningen nearest-wins resolution.
4. **Clojars hasn't been exercised end to end** (STATUS.md: "Using that jar from another project was not tried"). Before deploying, consume the built jar from a scratch `deps.edn` project via `:local/root` on the jar, and check `(require 'earthmetrictime.core)`, `#emt/instant` in source, and `pr-str` → `read-string`.
5. **`try-parse` disagrees with `parse` on input type** (`core.clj:173`). `parse` takes any `CharSequence`, but `try-parse` returns nil for a `StringBuilder` holding a valid stamp. Use `(instance? CharSequence s)`. Also catch `IllegalArgumentException` defensively, or document that only `DateTimeException` is swallowed.
6. **The reader function gives unhelpful errors** (`core.clj:187-190`). `#emt 2026` throws a raw `ClassCastException`. Check `(string? s)` and throw `ex-info` naming the tag. Consider also exposing `emt/data-readers` (`{'emt/instant read-emt}`) for `clojure.edn/read` users, so they don't have to retype the symbol.
7. **`plus-years` with a bad mode** (`core.clj:206`). `:raise` gives `No matching clause: :raise`. Add a default clause that throws `IllegalArgumentException "overflow must be :clamp or :error"`.

## Nits

- `spoken` (`core.clj:155`) rejects a BigInt or double milliday count with the confusing message "No implementation of method :to-emt". Give it a clear error.
- `emt/emt` reads awkwardly under the documented alias. Consider `of` / `of-week-year-day` with `emt` kept as an alias.
- The Java constructors `ofUtcDay`, `ofMjdDay` and `ofEpochSecond` aren't wrapped. They're optional, but `of-mjd-day` is a natural fit.
- The protocol isn't extended to `LocalDate`, and SPEC §5.5 asks for adapters to major libraries. Leaving it out is defensible (a LocalDate isn't an instant), but say so in the README.
- `pom.xml` and `deps.edn` duplicate the dependency list. Either generate the POM with `clojure -X:deps mvn-pom`, or add a test that checks they agree.
- STATUS.md's "Not verified" section is honest. Add the Clojars group-verification and Java-artifact-publication steps to it as release prerequisites.
- No CHANGELOG. A one-line "0.1.0 — initial release" helps cljdoc and Clojars readers.
