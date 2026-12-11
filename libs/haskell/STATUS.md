# Status — Haskell package (`libs/haskell`)

Hackage package `earthmetrictime` 0.1.0.0, **not yet published**, implementing SPEC draft 7. On
2026-12-11 it compiled warning-free with GHC 9.14.1 and passed all 318,625 checks of its test suite,
0 failures: every section of `vectors.json` (`1.0-draft7`), including the draft-7 decidays and
centidays, unit constants, durations in words and moons, plus 50,000 property cases. The same suite
passes when built from the `cabal sdist` tarball and on GHC 8.10.7, and the `emt` tool agrees with the
reference on 581,401 of 581,401 cross-check answers.

All runs below used the official Docker images (`haskell:9-slim`: GHC 9.14.1, cabal-install 3.16.1;
`haskell:8.10`: GHC 8.10.7, cabal-install 3.8.1.0) on Linux x86-64, offline: the library, the tool
and the tests use only packages that ship with GHC (`base`, `time`; the tests also `containers`,
`bytestring`, `directory`).

## Verified

| What | How | Result |
|---|---|---|
| Warnings | `cabal build --offline all --enable-tests --ghc-options=-Werror` (with `-Wall -Wcompat`) | clean |
| Shared vectors, read at run time from `test/vectors.json`, a verbatim copy of `../../vectors/vectors.json` that ships in the package; in the repository the suite fails if the two files differ by a byte | `cabal test --offline` | **6576 of 6576 instants pass field-for-field, 0 skipped**, and every other section in full: 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok`, 26 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken`; the draft-6 sections 377 `words` (labels, six styles written, five read back), 17 `words_bad`, 60 `recur_quarter`, 25 `recur_year`, 60 `next_quarterly`; and the draft-7 sections 5 `units`, 52 `duration_units` (six `dd`/`cd` forms each, formatted and parsed), 50 `duration_words` (14 forms each, written and read back), 19 `duration_words_ok`, 24 `duration_words_bad`, 377 `moons` (labels, written, read back), 14 `moons_bad`. 318,625 checks, 0 failures. |
| From the published tarball | `cabal check`; `cabal sdist`; unpack; `cabal test --offline` | "No errors or warnings"; the tarball contains `LICENSE-MIT`, `LICENSE-APACHE` and `test/vectors.json`; 318,624 checks, 0 failures (the one check fewer is the copy-versus-repository comparison, which needs the repository). |
| Oldest supported compiler | the same suite with GHC 8.10.7 (base 4.14.3, time 1.9.3, containers 0.6.5.1, bytestring 0.10.12, directory 1.3.6), i.e. the lower bounds in the `.cabal` file | 318,624 checks, 0 failures |
| `time` package | same run | all 6576 instants round-trip exactly through `UTCTime` and `Day`; week-year, ISO week and weekday agree with `Data.Time.Calendar.WeekDate.toWeekDate` on every row; the 1-based labels agree with the 0-based fields. |
| Properties | same run | 50,000 random instants × random precision 0–18: parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s; `show` round-trips; duration parse(format) equals the reference formula. |
| Long untrusted input | same run | 10^6-digit durations, MJDs, stamps and years in words are rejected (`OutOfRange`) together in well under 2 s (before the fix one such duration took about 30 s). |
| Documentation | `doctest -isrc src/EarthMetricTime.hs` (doctest 0.25.0.2, installed from Hackage into the container); `runghc` on the README example; `cabal haddock` | 33 examples, 0 failures; the README example prints the expected lines; Haddock 100 % (87/87), no warnings. |
| Command-line tool | `emt words`, `emt words -style display`, `emt batch` (including `durationwords`, `parsedurationwords`, `duration cd`) run by hand | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py --n 150000 --seed 1` (and `--seed 2`) `haskell=libs/cpp/tests/drivers/haskell-batch.sh` | 290,337 + 291,064 answers identical to `reference/emt_ref.py`, every request kind. The protocol does not yet send `dd`/`cd` or durations in words; those are covered by the vectors. |

## Not verified

- GHC versions other than 8.10.7 and 9.14.1; operating systems other than Linux here (the repository's
  CI also runs the suite on macOS and Windows).
- No QuickCheck or other property library is used (to stay offline); properties use a fixed generator.
- Performance: `String`-based parsing and formatting, not tuned.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`Left OutOfRange`), also in `parseWords`.
- Formatting precision is limited to 0–18 fraction digits (`Left BadPrecision`).
- `parseDuration` accepts at most 40 integer digits (`Left OutOfRange`).
- `nthWeekdayOfQuarter` also checks that the week-year is in range (the reference ignores it).

## Packaging

- The `emt` executable is behind the manual flag `cli` (default off), so `cabal install
  earthmetrictime` does not put a generic `emt` on PATH. This directory's `cabal.project` turns it on
  for local builds, CI and the cross-language check; `cabal.project` is not in the tarball.
- `TODO(owner)`: the `maintainer:` field still reads "Earth Metric Time contributors"; Hackage
  expects a reachable address (`Name <e-mail>`). Uploading also needs a Hackage account and an
  upload token (`cabal upload --publish dist-newstyle/sdist/earthmetrictime-0.1.0.0.tar.gz`); the
  name `earthmetrictime` was free on 2026-12-10.

## Licence

Dual-licensed MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`), both shipped in the package.
