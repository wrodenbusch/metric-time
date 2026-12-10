# Status — Julia package (`libs/julia`)

Everything below was run on Linux x86-64 with Julia 1.13.4 (official `julia:1` image). Test-only
dependencies resolved by `Pkg.test()`: JSON and TimesDates (`Manifest.toml` is not committed).

## Verified

| What | How | Result |
|---|---|---|
| Shared vectors, read from `../../vectors/vectors.json` | `julia --project=. -e 'using Pkg; Pkg.test()'` | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip` (SPEC draft 5), 1000 `spoken` pass. 315 test assertions, all passing (the big sections are one assertion over all rows). |
| `Dates.DateTime`, `Dates.Date` | same run | all 6576 instants convert and come back within a millisecond; `Dates.dayofweek` and the Gregorian year of the week's Thursday agree with `weekday` and `week_year` on every row. |
| `Dates.week` | same run | agrees on the 6401 rows with week-year ≥ 1. **Not compared for the 175 rows in year 0 or earlier**: there `Dates.week` returns values that contradict the ISO rule (e.g. week 19 for an instant in week 34 of −4981) while this package matches the vectors and every other implementation. |
| `TimesDates.TimeDate` extension | same run | all 6576 instants round-trip exactly, to the nanosecond. |
| Properties | same run | 100,000 random instants × random precision 0–18: fraction digits, MJD and durations equal the reference formulas in `BigInt`; parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| Ranges, errors, guards | same run | overflow and range errors, `t.year` is an error, invalid UTF-8 is rejected, `isstamp` on the spec examples. |
| Command-line script | `julia --project=. bin/emt.jl …`, by hand and by the cross-check | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py julia=libs/cpp/tests/drivers/julia-batch.sh go=…` (seeds 1 and 2, 150,000 cases each) | 246,758 + 246,713 answers identical to `reference/emt_ref.py`; stamps formatted by Julia parse identically in Go and vice versa. |

## Not verified

- Julia versions other than 1.13.4. `[compat] julia = "1.9"` is the version that introduced package
  extensions; 1.9 itself was not tried.
- Windows and macOS. `emtnow()` uses `Libc.TimeVal` and was only checked to be a plausible time.
- The package UUID in `Project.toml` was made up for this repository; it is not registered anywhere.
- No performance measurements. Formatting allocates strings; duration formatting and MJD parsing use
  `BigInt`.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`EMTFormatError` with `outofrange = true`).
- Formatting precision is limited to 0–18 fraction digits.
- `parseduration` returns `Int128` and rejects anything larger.

## Licence

The owner has not chosen a licence; there is no LICENSE file (Julia's `Project.toml` has no licence
field). The package must not be registered until there is one.
