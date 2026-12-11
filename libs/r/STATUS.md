# Status — R package (`libs/r`)

The R package `earthmetrictime` implements SPEC draft 7 and passes all 387,071 checks from the shared test vectors (spec 1.0-draft7, including decidays and centidays, durations in words, moons, dates in words and recurrences). `R CMD check --as-cran` on R 4.6.2 for Linux reports 0 errors, 0 warnings and 0 notes, both in a CRAN-like run that uses the copy of the vectors shipped in the package and in the full run. It is not yet on CRAN: the maintainer named in `DESCRIPTION` is a placeholder until the owner supplies a real one.

Everything below was run on 2026-12-11 (UTC) on Linux x86-64 with R 4.6.2: the official `r-base` image plus Debian's
`r-cran-jsonlite`, `r-cran-bit64`, `r-cran-roxygen2` and `pandoc`. No other R version or platform was tried.

## Verified

| What | How | Result |
|---|---|---|
| CRAN check, as CRAN runs it | `R CMD build`, then `R CMD check --as-cran --no-manual` on the tarball, no environment variables (`_R_CHECK_CRAN_INCOMING_REMOTE_=FALSE`, as there is no network check here) | **Status: OK** (0 ERROR, 0 WARNING, 0 NOTE). Tests use the shipped `tests/vectors.json`. They take 33 s CPU (18 s elapsed), with the property test reduced to 1,000 instants. |
| CRAN check, full | the same with `NOT_CRAN=true` and `EMT_VECTORS` pointing at the repository's file | **Status: OK**. The shipped copy is byte-identical to the repository's file. The full property test covers 20,000 instants. |
| Shared vectors | `tests/vectors.R` | **387,071 checks, 0 failures, 0 skipped.** All 6,576 instants pass field for field. Every section is loaded in full with row counts checked: 29/41 parse ok/bad, 3 url, 9/17 time ok/bad, 863 years, 9 plus_years, 9 durations, 407 roundtrip, 27/26 duration ok/bad, 200 duration_roundtrip and 1,000 spoken. The draft-6 sections are 377 `words` rows × 6 styles plus every label and `parse_words` of each form (and "Autumn"), 17 `words_bad`, 60 `recur_quarter`, 25 `recur_year` and 60 `next_quarterly`. The draft-7 sections are 5 `units` (names, symbols, constants), 52 `duration_units` × 6 forms (format and parse in `dd` and `cd`), 50 `duration_words` × 14 forms (each also read back), 19/24 `duration_words` ok/bad, 377 `moons` (labels, words and reading back) and 14 `moons_bad`. |
| Independent calendar check | same run | ISO week-year, week and weekday agree with R's own `format(Date, "%G %V %u")` for 6,214 rows. The other 362 have years outside 0001–9999, where that comparison is not attempted. |
| `POSIXct`, `Date`, `bit64::integer64` | same run | All rows convert. The 4,602 rows within about a century of 1970 come back to the microsecond. `Date` is exact. 5,297 instants and 26 durations pass through integer64. |
| Vector semantics, arithmetic, ranges, SPEC §4 guards | `tests/behaviour.R` | These cover `NA`, subsetting, `c`, `rep`, `sort`, `order`, `unique`, `duplicated`, `match`/`%in%`, `min`/`max`/`range`/`summary`, data frames, comparison, add/diff, range errors, `emt_is_stamp` and the URL form against `utils::URLencode`. They also include a regression test for every bug in the 2026-12-10 review. |
| Properties | `tests/behaviour.R` | Random instants (20,000 with `NOT_CRAN`, otherwise 1,000) × every precision 0–18 × stamp, restricted and MJD. parse(format) lands in the interval, and is exact from 14 digits. format(parse(s)) == s. |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py --seed 1 r=libs/cpp/tests/drivers/r-batch.sh` | **382,936 of 382,936** answers identical to `reference/emt_ref.py`, plus 20,000 of 20,000 format→parse chains. |
| Dates in words, random | a one-off script: 20,000 random (week-year, day) across ±999,999,999 × 6 styles, and 20,000 mutated strings through `parse_words` (2026-12-10) | 120,000 of 120,000 written forms and 20,000 of 20,000 parses (5,100 of them expected rejections) identical to the reference. |
| Draft 7, random | a one-off script: 20,000 random durations × random unit, style and precision through `duration_words`; 20,000 mutated strings through `parse_duration_words`; 20,000 random moon dates written and read back | 20,000 of 20,000 written forms, 20,000 of 20,000 parses (8,180 of them expected rejections) and 20,000 of 20,000 moon dates identical to the reference. |
| Missing `jsonlite` | `tests/vectors.R` in plain `r-base` | Prints "the shared vectors were NOT tested" and passes, as CRAN policy requires for a Suggested package. With `NOT_CRAN` set it fails instead. |
| Drift guard | `EMT_VECTORS` pointing at a different file | The test fails: "tests/vectors.json differs from …". |

## Not verified

- R versions other than 4.6.2. `Depends: R (>= 4.1.0)` comes from what the code uses (`mtfrm`, `deparse1`), not from a test on 4.1. Windows and macOS were not tried.
- The PDF manual (no LaTeX in the image; `--no-manual` was used).
- CRAN's remote incoming checks (name and URL lookups, maintainer address), which need network access. Expect the usual "New submission" NOTE, and a rejection while the placeholder maintainer is in place.
- `emt_now()` was only checked to be a plausible current time.

## Before a CRAN release (owner only)

- **TODO(owner): maintainer.** `DESCRIPTION` has `Authors@R` with a clearly marked placeholder person, `person("TODO-owner", "Maintainer name", email = "todo-owner@earthmetrictime.invalid", role = c("aut", "cre"))`. CRAN requires one named human maintainer with a working e-mail address, and it e-mails that address to confirm the submission. Replace the placeholder and delete its `comment`.
- Submitting (`devtools::submit_cran()` or the web form) and answering CRAN's confirmation e-mail.

## Licence

MIT OR Apache-2.0. `DESCRIPTION` says `License: MIT + file LICENSE | Apache License 2.0`, and the package ships the CRAN-format MIT `LICENSE` stub. CRAN does not accept the full text of standard licences inside a package: R itself carries the Apache-2.0 and MIT texts. So `LICENSE-MIT` and `LICENSE-APACHE` stay in the repository and are left out of the tarball by `.Rbuildignore`.

## Deliberate limits (differences from the unbounded reference)

- The unit constants are whole numbers of nanoseconds held as doubles (R has no 64-bit integer); all five are exact. `emt_units()` also gives them as exact strings.
- Week-years run from −999,999,999 to 999,999,999. Precision is 0–18 fraction digits, one value per call.
- `emt_parse_duration` accepts at most 30 digits before the point. Without this limit, parse time grows quadratically on hostile input.
- `emt_format_duration` refuses whole parts at or above 2^53 output units.
- `emt_parse_words` accepts years with at most nine digits, which is the range above.
