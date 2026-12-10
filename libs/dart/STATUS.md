# Status — Dart package (`libs/dart`)

Everything below was run on Linux x86-64 with Dart SDK 3.14.3 (official `dart:stable` image, plus
Node 20.19 from Debian for the JavaScript run). **Flutter itself was not installed or run**: the
package is pure Dart with no dependencies and no `dart:io`/`dart:html` imports in `lib/`, which is
what makes it usable from Flutter, but no Flutter build has been attempted.

## Verified

| What | How | Result |
|---|---|---|
| Formatting, analysis | `dart format .`, `dart analyze` (lints/recommended, strict casts and raw types) | clean, no issues |
| Shared vectors on the VM, read from `../../vectors/vectors.json` | `dart test -p vm` | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip` (SPEC draft 5), 1000 `spoken` pass. 11 tests, all passing. |
| The same suite compiled to JavaScript (web integer semantics) | `dart run tool/gen_vectors.dart && dart test -p node` | identical result: all 11 tests pass, same row counts. The vectors are embedded at test time into an untracked file because JavaScript has no file system; no copy is committed. |
| `DateTime` adapter | same runs | all 6576 instants convert and come back within DateTime's resolution (exactly, to the microsecond on the VM / millisecond in JS); DateTime's own weekday and the Gregorian year of the week's Thursday agree with `weekday` and `weekYear` for every row. |
| Properties | same runs | 40,000 random instants on the VM (10,000 in JS) × random precision 0–18: fraction digits and MJD equal the reference formulas in `BigInt`; parse(format) lands in the right interval, exactly from 14 digits; format(parse(s)) == s. |
| SPEC §4 guards | same runs | `isStamp` on the three spec examples; `Uri.parse` shows a stamp after `//` is userinfo + host; the URL form equals `Uri.encodeQueryComponent` and survives `Uri`. |
| Example | `dart run example/example.dart`; also `dart compile js` + `node` | prints the expected lines on both |
| Command-line tool | `dart compile exe bin/emt.dart`, run by hand | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py dart=… go=…` (seeds 1 and 2, 150,000 cases each) | 246,758 + 246,713 answers identical to `reference/emt_ref.py`; stamps formatted by Dart parse identically in Go and vice versa. |

## Not verified

- Flutter (any platform), browsers, and `dart2wasm`. The JavaScript run used Node, not a browser.
- No Dart SDK other than 3.14.3. `pubspec.yaml` says `sdk: ^3.0.0` because the code uses records and
  switch patterns; 3.0 itself was not tried.
- `EmtInstant.now()` was only checked to be a plausible current time.
- `pubspec.lock` is not committed (library convention), so dev-dependency versions are whatever
  resolves: package:test 1.25+ and lints 5.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`EmtFormatException.outOfRange` when parsing).
- Formatting precision is limited to 0–18 fraction digits.

## Licence

The owner has not chosen a licence: there is no LICENSE file and `publish_to: none` is set. `dart pub
publish` would require a licence.
