# Status — Dart package (`libs/dart`)

The Dart package implements SPEC 1.0 draft 7 in full, including the 1-based week and quarter labels,
dates in words, quarterly recurrences, moons, decidays and centidays, and durations in words, and passes every row of every section of the shared test
vectors on the Dart VM (SDK 3.14.3 and 3.5.4) and compiled to JavaScript under Node 22; `dart pub
publish --dry-run` reports 0 warnings, and it is not yet published on pub.dev.

Runs were on Linux x86-64 in the official `dart:stable` (3.14.3) and `dart:3.5` (3.5.4) images; the
JavaScript run used Node 22.21. **Flutter itself was not run for this package**: it is pure Dart with
no imports at all in `lib/`, which is what makes it usable from Flutter; `libs/flutter` builds on it
and is tested separately (see its STATUS.md).

## Verified

| What | How | Result |
|---|---|---|
| Formatting, analysis | `dart format --set-exit-if-changed .`, `dart analyze` (lints/recommended, strict casts and raw types) | clean, no issues, on a clean checkout (the loader that imports the generated vectors file is excluded from analysis) |
| Shared vectors on the VM, read from `../../vectors/vectors.json` (`spec_version` `1.0-draft7`, asserted) | `dart test -p vm` | **16 tests, all passing.** Every row of every section, with the row count of each asserted: 6576 `instants` field for field (including the 1-based labels), 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok` (including `1dd`, `2cd`), 26 `duration_bad`, 200 `duration_roundtrip`, 377 `words` (labels, all six styles written, five read back, plus "Autumn" for every Q4 row), 17 `words_bad`, 60 `recur_quarter`, 25 `recur_year`, 60 `next_quarterly`, 5 `units` (each constant and `EmtDurationUnit`), 52 `duration_units` (formatted and parsed in `dd` and `cd` at three precisions each), 50 `duration_words` (auto and six explicit units, both styles, each read back), 19 `duration_words_ok`, 24 `duration_words_bad`, 377 `moons` (labels, moon style written and read back), 14 `moons_bad`, 1000 `spoken`. |
| The same suite compiled to JavaScript (web integer semantics) | `dart run tool/gen_vectors.dart && dart test -p node` | identical: 16 of 16 pass. The vectors are embedded at test time into an untracked file because JavaScript has no file system; no copy is committed. |
| Oldest supported SDK | `dart:3.5` image: `dart pub get && dart analyze && dart test -p vm`; also `dart pub downgrade && dart analyze` | 16 of 16 pass; analysis clean with the lowest dependency versions too. (`pub downgrade` cannot run the tests on 3.5: the oldest allowed versions of `test`'s own dependencies do not compile there — a dev-dependency matter, not this package.) |
| `DateTime` adapter | same runs | all 6576 instants convert and come back within DateTime's resolution (exactly, to the microsecond on the VM / millisecond in JS); DateTime's own weekday and the Gregorian year of the week's Thursday agree with `weekday` and `weekYear` for every row. |
| Properties | same runs | 40,000 random instants on the VM (10,000 in JS) × random precision 0–18: fraction digits and MJD equal the reference formulas in `BigInt`; parse(format) lands in the right interval, exactly from 14 digits; format(parse(s)) == s. |
| SPEC §4 guards | same runs | `emtIsStamp` on the three spec examples; `Uri.parse` shows a stamp after `//` is userinfo + host; the URL form equals `Uri.encodeQueryComponent` and survives `Uri`. |
| Example | `dart run example/example.dart` | prints `Thursday · week 50 · Q4`, `the 11th Thursday of Q4 2026`, `moon 13, day 11, 2026`, `2cd`, `2 centi`, and the other expected lines |
| Command-line tool | `dart run bin/emt.dart words …`, `unwords …`, `batch` by hand | works; an unknown style exits 1 with a message |
| Packaging | `dart pub publish --dry-run` | **0 warnings.** The archive (25 KB) holds `lib/`, `bin/`, `example/`, README, CHANGELOG, STATUS and `LICENSE` (both texts) plus `LICENSE-MIT` and `LICENSE-APACHE`. `test/` and `tool/` are left out by `.pubignore` because the tests read the vectors from outside the package. |

The cross-language check (`libs/cpp/tests/crosscheck.py`, 150,000 cases per seed against the
reference) was last run before draft 6 and before the top-level names were prefixed; the batch
protocol the CLI speaks did not change.

## Not verified

- Flutter builds of this package on its own, browsers, and `dart2wasm`. The JavaScript run used
  Node, not a browser.
- SDKs other than 3.5.4 and 3.14.3.
- `EmtInstant.now()` was only checked to be a plausible current time.
- `pubspec.lock` is not committed (library convention), so dev-dependency versions are whatever
  resolves: package:test 1.25+ and lints 5.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`EmtFormatException.outOfRange` when parsing,
  in words too).
- Formatting precision is limited to 0–18 fraction digits.

## Licence

MIT OR Apache-2.0, at the user's option. `LICENSE` carries the dual-licence statement and both full
texts (pub requires a file of that exact name); `LICENSE-MIT` and `LICENSE-APACHE` are the same texts
on their own.

## Before publishing (owner)

- Publish from a pub.dev account (`dart pub publish`); optionally set up a verified publisher for
  `earthmetrictime.org`, which needs DNS verification. Neither can be done from here.
