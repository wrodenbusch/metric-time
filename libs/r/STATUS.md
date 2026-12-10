# Status — R package (`libs/r`)

Everything below was run on Linux x86-64 with R 4.6.2 (official `r-base` image, plus Debian's
`r-cran-jsonlite`, `r-cran-bit64` and `r-cran-roxygen2`). No other R version or platform was tried.

## Verified

| What | How | Result |
|---|---|---|
| Package build and check | `R CMD build`, `R CMD check --no-manual` with `EMT_VECTORS` pointing at the vectors | all checks OK (code, documentation, examples, both test files) with **1 WARNING: the non-standard licence field** (see below). |
| Shared vectors, read from `vectors/vectors.json` | `tests/vectors.R` | **6576 of 6576 instants pass field-for-field, 0 skipped**, checked a whole column at a time through the vectorised functions; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip` (SPEC draft 5), 1000 `spoken` pass. 371,943 individual checks. |
| Independent calendar check | same run | ISO week-year, week and weekday agree with R's own `format(Date, "%G %V %u")` for 6214 rows; the other 362 have years outside 0001–9999, where the comparison is not attempted. |
| `POSIXct` | same run | all 6576 rows convert and come back within a millisecond; the 4602 rows within about a century of 1970 come back to the microsecond (that is the precision of the double). |
| `Date` | same run | all rows, exact |
| `bit64::integer64` | same run | 5297 instants (all that fit int64) and 16 of 17 durations (the 17th exceeds int64) |
| Vector semantics, arithmetic, ranges, SPEC §4 guards | `tests/behaviour.R` | `NA`, subsetting, `c`, `rep`, `sort`, `order`, `unique`, data frames, comparison, add/diff, range errors, `emt_is_stamp`, URL form against `utils::URLencode`. |
| Properties | `tests/behaviour.R` | 20,000 random instants × every precision 0–18 × stamp, restricted and MJD: parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py r=libs/cpp/tests/drivers/r-batch.sh` (seeds 1 and 2; 30,000 and 100,000 cases) | 49,299 + 164,255 answers identical to `reference/emt_ref.py`. |

## Not verified

- R versions other than 4.6.2 (`Depends: R (>= 3.5.0)` is an estimate, not a test), Windows, macOS.
- `R CMD check --as-cran` and the PDF manual (no LaTeX in the image; `--no-manual` was used).
- Speed on very large vectors was not measured. Formatting and parsing are vectorised; duration
  parsing and the big-number helpers loop over elements.
- `emt_now()` was only checked to be a plausible current time.

## Things to fix before any release

- **Maintainer address is a placeholder.** `DESCRIPTION` needs a `Maintainer` with an e-mail;
  `noreply@earthmetrictime.com` was written so the package builds and has not been confirmed to exist.
- **Licence.** The owner has not chosen one. `DESCRIPTION` says
  `License: Proprietary (no licence chosen yet; all rights reserved)`, which `R CMD check` flags as
  non-standard (the one WARNING above). There is no LICENSE file.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; precision to 0–18 fraction digits.
- `precision` is a single number per call, not a vector.
