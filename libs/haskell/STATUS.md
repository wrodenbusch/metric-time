# Status — Haskell package (`libs/haskell`)

Everything below was run on Linux x86-64 with GHC 9.14.1 and cabal-install 3.16.1 (official
`haskell:9-slim` image), offline: the library, the executable and the tests use only packages that
ship with GHC (`base`, `time`, `containers`).

## Verified

| What | How | Result |
|---|---|---|
| Warnings | `cabal build --offline all --ghc-options=-Werror` (with `-Wall -Wcompat`) | clean |
| Shared vectors, read at run time from `../../vectors/vectors.json` by a small JSON reader in `test/JsonMin.hs` (no converted copy is committed) | `cabal test --offline` | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip` (SPEC draft 5), 1000 `spoken` pass. 297,268 checks, 0 failures. |
| `time` package | same run | all 6576 instants round-trip exactly through `UTCTime` and `Day`, and week-year, ISO week and weekday agree with `Data.Time.Calendar.WeekDate.toWeekDate` on every row (it handles the whole range). |
| Properties | same run | 50,000 random instants × random precision 0–18: parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s; `show` round-trips; duration parse(format) equals the reference formula. |
| Behaviour and SPEC §4 guards | same run | range and precision errors, `plusYears`, flooring of picoseconds before 1970, `isStamp` on the spec examples. |
| Documentation examples | `doctest -isrc src/EarthMetricTime.hs` (doctest 0.25.0.2, installed from Hackage into the container) and `runghc` on the README example | 14 examples tried, 0 failures; the README example runs and prints the expected lines. |
| Command-line tool | `cabal build --offline exe:emt`, run by hand and by the cross-check | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py haskell=libs/cpp/tests/drivers/haskell-batch.sh go=…` (seeds 1 and 2, 150,000 cases each) | 246,758 + 246,713 answers identical to `reference/emt_ref.py`; stamps formatted by Haskell parse identically in Go and vice versa. |

## Not verified

- GHC versions other than 9.14.1. The `base >=4.14` and `time >=1.9` bounds are estimates.
- The Haddock documentation was not built (the examples in it are run, see above).
- No QuickCheck or other property library was used (to stay offline); properties use a fixed
  generator.
- Performance: `String`-based parsing and formatting, not tuned.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`Left OutOfRange`).
- Formatting precision is limited to 0–18 fraction digits (`Left BadPrecision`).

## Licence

The owner has not chosen a licence: the `.cabal` file says `license: NONE` and there is no LICENSE
file, so the package must not be uploaded to Hackage.
