# Status — Julia package (`libs/julia`)

The Julia package passes every section of the shared test vectors (SPEC draft 7, including decidays
and centidays, durations in words, moons, dates in words and recurrences) on Julia 1.9, 1.10 and 1.13
on Linux x86-64: 695 test assertions, all passing. It is not yet registered in Julia's General registry;
it has never been run on Windows or macOS.

Runs used the official `julia:1.9`, `julia:1.10` and `julia:1` (1.13.4) Docker images. Test-only
dependencies resolved by `Pkg.test()`: JSON 1.7–1.13 and TimesDates 0.3.3 (`Manifest.toml` is not
committed).

## Verified

| What | How | Result |
|---|---|---|
| Shared vectors (`spec_version` 1.0-draft7), read from `../../vectors/vectors.json` | `julia --project=. -e 'using Pkg; Pkg.test()'` on 1.9, 1.10 and 1.13.4 | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok`, 26 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken`, 377 `words`, 17 `words_bad`, 60 `recur_quarter`, 25 `recur_year`, 60 `next_quarterly`, and the draft 7 sections 5 `units`, 52 `duration_units`, 50 `duration_words`, 19 `duration_words_ok`, 24 `duration_words_bad`, 377 `moons`, 14 `moons_bad` pass. 695 test assertions, all passing on each version (the big sections are one assertion over all rows). |
| Units and durations in words (SPEC §3b) | same run | the five constants equal the `units` rows; every `duration_units` row formats and parses in `dd` and `cd` at each precision; every `duration_words` row in both styles and all seven unit choices, and each reads back to `parseduration` of the same digits; every `duration_words_ok` value and every `duration_words_bad` rejection; the SPEC examples ("2 centi", "1 deci", "1 day", "1.0 days"). |
| Moons (SPEC §3a) | same run | every `moons` row: `moon` and `day_of_moon` from `labels` and from the instant's properties, the `:moon` words style, read back by `parsewords`; all 14 `moons_bad` rejected. |
| Dates in words (SPEC §3a) | same run | every `words` row: the six labels from `labels(week_year, day)` and from the instant's properties, all six styles written exactly, and every style but `display` read back by `parsewords` to the same day; "Autumn" read as Q4; all 17 `words_bad` rejected, plus non-canonical and out-of-range years and invalid UTF-8. |
| Recurrences | same run | `nthweekdayofquarter`, `nthweekdayofyear` and `nextquarterly` match every vector row; argument range errors checked. |
| `Dates.DateTime`, `Dates.Date` | same run | all 6576 instants convert and come back within a millisecond; `Dates.dayofweek` and the Gregorian year of the week's Thursday agree with `weekday` and `week_year` on every row. |
| `Dates.week` | same run | agrees on the 6401 rows with week-year ≥ 1. **Not compared for the 175 rows in year 0 or earlier**: there `Dates.week` returns values that contradict the ISO rule (e.g. week 19 for an instant in week 34 of −4981) while this package matches the vectors and every other implementation. |
| `TimesDates.TimeDate` extension | same run | all 6576 instants round-trip exactly, to the nanosecond. |
| Properties | same run | 100,000 random instants × random precision 0–18: fraction digits, MJD and durations equal the reference formulas in `BigInt`; parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| Ranges, errors, guards | same run | overflow and range errors, `t.year` is an error, invalid UTF-8 is rejected, `isstamp` on the spec examples. |
| Command-line script | `julia --project=. bin/emt.jl …`, by hand and by the cross-check | works, including the new `words` command (all six styles, by hand) |
| Registry readiness (General) | `LicenseCheck.find_licenses` on the package directory; UUID and name looked up in a fresh copy of General | both licence files detected (Apache-2.0, MIT); the UUID is a valid version-4 UUID and neither it nor the name is taken; every dependency, weak dependency and test dependency has a `[compat]` bound. |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py julia=libs/cpp/tests/drivers/julia-batch.sh go=…` (seeds 1 and 2, 150,000 cases each) | 246,758 + 246,713 answers identical to `reference/emt_ref.py`; stamps formatted by Julia parse identically in Go and vice versa. |

## Not verified

- Julia versions other than 1.9, 1.10 and 1.13.4 (1.11 and 1.12 were not run).
- The cross-language check above predates drafts 6 and 7; dates in words, recurrences, moons and
  durations in words are not in the shared command-line protocol and were checked against the
  vectors only.
- Windows and macOS. `emtnow()` uses `Libc.TimeVal` and was only checked to be a plausible time.
- Registration itself. The package is not in the General registry; nothing has been published.
- No performance measurements. Formatting allocates strings; duration formatting and MJD parsing use
  `BigInt`.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`EMTFormatError` with `outofrange = true`).
- Formatting precision is limited to 0–18 fraction digits.
- `parseduration` returns `Int128` and rejects anything larger.

## Licence

MIT OR Apache-2.0. Both texts (`LICENSE-MIT`, `LICENSE-APACHE`) are in the package directory, so they
ship with it. Julia's `Project.toml` has no licence field; the registry detects the files.

## Registering (owner steps, not done)

The package lives in a subdirectory of https://github.com/wrodenbusch/metric-time, which General
supports. TODO(owner):

1. Install the JuliaRegistrator GitHub app on the repository (needs the repository owner's account).
2. On the commit to release, comment `@JuliaRegistrator register subdir=libs/julia`. AutoMerge then
   waits three days for a new package.
3. Optionally add TagBot with `subdir: libs/julia` so that release tags (`EarthMetricTime-v0.1.0`)
   are created automatically.
