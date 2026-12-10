# Pre-release review: `libs/dart` (package `earthmetrictime`, intended 0.1.0 on pub.dev)

**Verdict: READY AFTER FIXES.** The code is correct and web-safe. Every blocker is packaging
metadata: as it stands, `dart pub publish` refuses the package.

Reviewer: independent agent with no earlier involvement, 2026-12-10. Read-only on the repository.
Everything was built and run in a temporary copy (`/tmp/rv-dart`) using the official `dart:stable`
image (Dart 3.14.3).

## What I ran

| Check | Result |
|---|---|
| `dart test -p vm` | 11/11 pass. The suite reads `../../vectors/vectors.json` and **asserts the exact row count of every section** (`rows(v, key, expected)`, test/emt_test.dart:10-21). The counts match the file: 6576 instants, 29/41/3 parse, 9/17 time, 863 years, 9 plus_years, 9 durations, 407 roundtrip, 17/20 duration ok/bad, 200 duration_roundtrip, 1000 spoken. No rows are skipped. |
| `dart run tool/gen_vectors.dart && dart test -p node` (Node 22) | 11/11 pass, so the full vectors also pass under dart2js integer semantics. |
| `dart analyze` | **2 errors on a clean checkout** (test/vectors_loader_js.dart:4 and :7, because the generated file is missing). Clean only after running `gen_vectors`. |
| `dart format --set-exit-if-changed` | clean |
| `dart pub publish --dry-run` (once as-is, once with `publish_to: none` removed) | **Error: "You must have a LICENSE file in the root directory."** Warning: no `CHANGELOG.md`. |
| Ad hoc probes | `fromDateTime` with negative sub-millisecond microseconds (-1, -999, -1001 µs, and one day minus 1 µs) is exact. `toDateTime` at ±99,999,999 days works. `999999999@370` and `1000000000@000` are rejected. A trailing `\n` and Arabic-Indic digits are rejected. `formatDuration(-1 ns)` gives `0.000d` with no stray minus sign. `EmtInstant.max/min` format and MJD-format correctly. |
| pub.dev name lookup (`/api/packages/earthmetrictime`, `/api/packages/emt`) | both 404, so the names look free |

## Correctness against SPEC.md and the reference

I found no correctness defects.
- **Floor division:** `_floorDiv` (lib/earthmetrictime.dart:59) relies on Dart's `%`, which is Euclidean on both the VM and JS, so it is correct. `~/` is used only where the operands are non-negative (`yoe`, `doe`, `doy`, `mp`). The `_civilYear` leap adjustment `mp >= 10` is equivalent to the reference's `m <= 2`.
- **Truncation:** `_fracDigits` (:144) uses digit-by-digit long division with every intermediate at or below 8.64e14, under 2^53. Durations use BigInt.
- **Earliest-instant rule:** `_earliest` (:165) matches the reference. Instants, MJD, time-alone and durations all go through it, and durations apply it to the magnitude.
- **Range and web:** the instant is stored as (unixDay, nsOfDay), and both stay far below 2^53 across ±999,999,999 week-years. Inputs of 10 or more year digits and 16 or more MJD-day digits are rejected before `int.parse`. The node run confirms all of this.
- **Naming and fields:** nothing is called plain `year`. The spec's `week_year`, `day`, `ns_of_day`, `weekday`, `week`, `quarter`, `leap_week`, `long_year` and `mjd_day` are all present as `weekYear`, `day`, `nsOfDay`, `weekday`, `week`, `quarter`, `leapWeek`, `longYear` and `mjdDay`. There are no `double`s anywhere in `lib/`.
- **SPEC §4:** `isStamp` exists and is tested on the three spec examples. There are tests that `Uri.parse` treats a stamp after `//` as userinfo plus host, and that `url()` equals `Uri.encodeQueryComponent`. `toJson` writes an 18-digit stamp, which satisfies the no-float rule. Logs: the library has no logging, so §4.3 does not apply.

## Findings

### Blockers

1. **pubspec.yaml:7-8: `publish_to: none` is still set, and the comment says no licence has been chosen.** Publishing fails, and the comment is now false: the licences were added in commit da6d34c. *Fix:* delete both lines.
2. **No `LICENSE` file.** The package has `LICENSE-MIT` and `LICENSE-APACHE`, but pub's validator requires a file named exactly `LICENSE` and the dry run fails on this. pana's licence detection also keys on `LICENSE`. *Fix:* add `LICENSE` containing a line such as "Licensed under either of MIT or Apache-2.0 at your option", followed by both full texts. Keeping the two separate files beside it is fine. Re-run `dart pub publish --dry-run` to confirm.
3. **STATUS.md:36-39: the "Licence" section still says there is no licence and `publish_to: none` is set.** This is a false statement in a file that ships in the package. *Fix:* replace it with "MIT OR Apache-2.0; see LICENSE".

### Should-fix

4. **No `CHANGELOG.md`.** The dry run warns about it and pana deducts points. *Fix:* add a `## 0.1.0` entry, "Initial release, SPEC 1.0 draft 5".
5. **README.md:7: the link `../../SPEC.md` is relative to the monorepo.** It will be a dead link on pub.dev. *Fix:* use an absolute URL, either the Forgejo/GitHub blob URL or https://earthmetrictime.com.
6. **README.md:13: the install snippet says "not yet published; until then use path: …".** *Fix:* change it to `earthmetrictime: ^0.1.0` with no comment.
7. **pubspec.yaml: there is no `repository:` or `issue_tracker:` field.** pana gives fewer points without them, and users have nowhere to report bugs. `topics:` (for example `time`, `calendar`, `date`) would help discovery. *Fix:* add them.
8. **The published package fails static analysis.** test/vectors_loader_js.dart imports `vectors_data.g.dart`, which is `.gitignore`d and absent from the archive. `dart analyze` therefore reports 2 errors on a clean checkout and on the published tarball, which costs pana's analysis points. STATUS.md:12 says "clean, no issues", which is true only after running the generator. *Fix:* any one of these: (a) add `analyzer: exclude: [test/vectors_loader_js.dart]` to analysis_options.yaml; (b) commit a stub `vectors_data.g.dart` and generate over it; (c) add a `.pubignore` that drops `test/` and `tool/`. The published tests cannot run anyway, because they read `../../vectors/vectors.json` from outside the package. Option (c) is the simplest and also keeps STATUS.md from making claims about a test tree users do not get.
9. **lib/earthmetrictime.dart: generic top-level names in the importer's namespace.** `parseTime`, `DurationUnit`, `maxPrecision`, `nanosPerDay`, `yearStart`, `yearLength`, `plusYears`, `formatDuration`, `parseDuration` and `durationToNanoseconds` are all top-level. `parseTime` and `DurationUnit` in particular are likely to clash in Flutter apps. Renaming after 0.1 is a breaking change. *Fix (pick before publishing):* either prefix them (`emtParseTime`, `EmtDurationUnit`, …, as `emtSpoken` already is), or move them onto a namespace (`EmtTime.parse`, `EmtDuration.format/parse`, `EmtCalendar.yearStart`). The second is more idiomatic.
10. **plusYears(clamp: false) (:133) and addNanoseconds/fromUnixNanoseconds (:229) throw `RangeError`.** In Dart, an `Error` signals a programming bug and is not meant to be caught. The spec's "raise an error" mode for year arithmetic is a recoverable condition that callers are expected to handle. *Fix:* throw a dedicated `Exception` (for example `EmtRangeException`) for the clamp=false case, or at least document the `RangeError` explicitly on the public `plusYears` function. Keep `RangeError` for genuine argument misuse (bad precision, day out of range).

### Nits

11. **`class EmtInstant` can be implemented by anyone.** Adding a member later would then be a breaking change. Declare it `final class EmtInstant` (Dart 3, already the SDK floor).
12. **No `fromJson` to pair with `toJson`.** Add `factory EmtInstant.fromJson(String s) => parse(s);` for `json_serializable` users.
13. **test/emt_test.dart:39: the test is named "vectors are draft 4 or later" but never reads `spec_version`.** Assert `v['spec_version'] == '1.0-draft5'` so that a vectors bump fails loudly instead of being checked by row count alone.
14. **pubspec.yaml: `sdk: ^3.0.0` has never been exercised.** STATUS says so. `lints: ^5.0.0` itself needs a newer SDK, so a 3.0 run was not even possible. Either raise the floor to the oldest SDK actually tested (e.g. `^3.5.0`), or run `dart pub downgrade && dart test` on a 3.0 image. `lints` 6.x is also available.
15. **`isStamp` returns false for stamp-shaped but invalid text** such as `2025@364` or `2026@999`, so a validator that relies on it would still treat these as e-mail addresses. That satisfies SPEC §4.1, which only requires the three example stamps to pass. Consider documenting it, or adding a looser `looksLikeStamp` that uses the regex alone.
16. **README "Adapters" table: the `Duration` row says "Exact (microseconds)".** That holds for Duration to nanoseconds, but there is no nanoseconds-to-`Duration` adapter. Either add `nanosecondsToDuration` (truncating, documented) or say "one way only".
17. **bin/emt.dart: an unknown `-form` value or an unknown duration unit in batch mode is reported as a generic `ERR` or a FormatException.** That is acceptable for a test harness. The CLI ships as an `executables:` entry, though, so `dart pub global activate earthmetrictime` installs a global `emt` command. Make sure that is intended, and that `emt` with no arguments prints usage, which it does today.

## Security and supply chain

- There are no runtime dependencies. The only dev dependencies are `test` and `lints`, both from dart.dev, and `pubspec.lock` is correctly not committed for a library.
- All regexes are anchored with bounded quantifiers on the fraction (at most 18 digits). `[0-9]{4,}` and `[0-9]+` are linear-time patterns, and every BigInt operation is bounded by those lengths. I saw no input that would cause a ReDoS or blow up memory. `_fullMatch` guards against `$` matching before a trailing newline (verified).
- `lib/` imports nothing, not even `dart:io`. `bin/` and `tool/` use `dart:io` only for stdin and stdout and for one fixed relative file path.
- Nothing in the package runs code at install time, and there are no build hooks.
