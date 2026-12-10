# Pre-release review: R package `earthmetrictime` (`libs/r`)

Reviewed 2026-12-10 (UTC) against SPEC.md draft 5, `reference/emt_ref.py` and `vectors/vectors.json` (spec_version 1.0-draft5), at commit 22954d9. One independent reviewer, read-only.

**Verdict: READY AFTER FIXES.** The arithmetic is correct. The package as it stands cannot pass CRAN: its tests fail with an ERROR whenever `vectors.json` is not supplied from outside the package, and the Maintainer field is a placeholder.

## What I ran

- `R CMD build`, then `R CMD check --as-cran --no-manual` on the tarball (R 4.6.2, `r-base` docker image, `_R_CHECK_CRAN_INCOMING_REMOTE_=FALSE`), run twice:
  - **Without `EMT_VECTORS`**, which is what CRAN will see: **1 ERROR, 2 NOTEs.**
  - **With `EMT_VECTORS`**: **0 ERROR, 0 WARNING, 2 NOTEs.** Both test files pass, and `vectors.R` reports `371943 vector checks passed`.
- Did the tests load the full vectors? Yes. `tests/vectors.R` checks the row count of every section against the file (`count()`), and covers all 14 sections in `vectors.json`: 6576 instants, 29/41 parse ok/bad, 3 url, 9/17 time ok/bad, 863 years, 9 plus_years, 9 durations, 407 roundtrip, 17/20 duration ok/bad, 200 duration_roundtrip, 1000 spoken. Each instant is checked field by field.
- My own random cross-check against `emt_ref.py` (a script I wrote, separate from the project's crosscheck). It covered 20,000 random instants across the full supported range and the int64 range near the MJD epoch, at random precisions 0–18, in stamp, MJD and time forms. It also covered 20,000 random stamp strings and 20,000 random MJD strings with 1–18 fraction digits (including negative MJD and short-year day 364+), plus 40,000 random duration parse and format cases. **140,000 comparisons, 0 mismatches.**
- CRAN name check (read-only): `earthmetrictime` is **free**. It is not on `cran.r-project.org/package=`, not in the CRAN archive and not in crandb. The only similar name is the unrelated `EMT` package (Exact Multinomial Test). There is no clash, but searches for "EMT" will find it.

## Correctness against SPEC and the reference: no defects found

- **Floor division.** Every division uses R's `%/%` and `%%`, which floor in R. `.civil_year` (`R/emt.R:34`) adds `(mp >= 10)`, which matches the reference's `m <= 2`. Negative instants are split by floor in `.ns_to_pair` (`R/emt.R:158-159`).
- **Truncation.** Fraction digits come from digit-by-digit long division (`.frac_digits`, `R/emt.R:414`), so there is no rounding and no value above 2^53. Negative MJD uses a complement-and-borrow step (`R/emt.R:517-527`) and matches `format_mjd` on all vectors and on my random cases.
- **Earliest-instant parse rule.** `.frac_to_ns` (`R/emt.R:768-771`) uses `p - rem < 864`, the strict-inequality form of the reference's `c*scale < (units+1)*NS`. The negative-MJD variant `.frac_to_ns_negative` (`R/emt.R:774-777`) checks out algebraically as `ceil(-x) = -floor(x)` plus the `rem >= 864` fallback. Durations use the same rule (`R/emt.R:998`).
- **Double-precision exactness.** Storing the pair (unix_day, ns_of_day) keeps both parts below 2^53. Numeric nanosecond inputs above 2^53 are refused, not rounded.
- **Range.** Week-years are limited to ±999,999,999 and the limit is enforced on construction, parse and arithmetic. This is a documented deviation from the unbounded reference and is allowed by SPEC §5.
- **Naming.** There is nothing called plain `year`. `emt_week_year()` is used throughout, and the README and `?emt_week_year` explain why.
- **No-float rule.** No function returns a floating-point day count. `emt_diff_days` is a whole-day difference.

## Blockers

1. **Tests ERROR on CRAN because `vectors.json` is not in the package.** See `tests/vectors.R:9-21`. The test file finds the vectors only through `EMT_VECTORS` or by walking up from the working directory, and neither works in CRAN's check farm. Confirmed: `R CMD check --as-cran` without the variable gives `ERROR ... vectors/vectors.json not found`. The file is 3.85 MB raw and 415 KB gzipped, well under CRAN's 5 MB tarball limit.
   - **Fix:** ship a copy as `inst/extdata/vectors.json` (or `tests/vectors.json`).
   - Look it up with `system.file("extdata", "vectors.json", package = "earthmetrictime")`, and keep `EMT_VECTORS` as an override.
   - Add a CI step (or a test run from the repo checkout) that fails if the shipped copy's SHA differs from `/vectors/vectors.json`, so the copy cannot drift.
   - Keep the "never skip silently" principle by failing loudly in the repo. On CRAN the file is shipped, so the test can never be missing it.

2. **The Maintainer is a placeholder and not a person.** `DESCRIPTION:4-5` reads `Author: Earth Metric Time contributors` / `Maintainer: Earth Metric Time contributors <noreply@earthmetrictime.com>`. CRAN policy requires a single named human maintainer with a working e-mail address, and a `noreply@` address will be rejected outright (CRAN e-mails the maintainer to confirm the submission). `--as-cran` also NOTEs the missing `Authors@R`.
   - **Fix:** replace both fields with `Authors@R: c(person("First", "Last", email = "real@address", role = c("aut", "cre")), person("Earth Metric Time contributors", role = "cph"))`, and delete `Author:` and `Maintainer:`.

## Should-fix

3. **`duplicated()` silently gives wrong answers, and `match()` / `%in%` / `table()` compare at 5 digits only.**
   - `duplicated.default` looks only at the underlying double, which is the day number. Probed: `duplicated(emt_parse(c("2026@346.100", "2026@346.900")))` returns `FALSE TRUE`.
   - In R ≥ 4.1, `match`, `%in%` and `table` go through `mtfrm()`, which falls back to `as.character.emt`. That is a 5-digit stamp (0.864 s resolution), so two instants within the same 1e-5 day compare as equal.
   - `unique.emt` exists and is correct (`R/emt.R:619`), so this is an oversight.
   - **Fix:** add `duplicated.emt` and `anyDuplicated.emt` built on `emt_unix_ns(x)`, plus `mtfrm.emt <- function(x) emt_unix_ns(x)` registered with `S3method(mtfrm, emt)`. Test each with two instants on the same day.

4. **`min()` and `max()` silently return a bare Unix day number.** Probed: `min(x)` returns `20797` (class `numeric`) and loses the time of day. `range(x)` errors with "no applicable method for 'as_emt' applied to logical". `summary(x)` errors with "'*' is not defined".
   - **Fix:** add a `Summary.emt` that supports `min`, `max` and `range` through `order()` / `xtfrm`, and errors for `sum`, `prod` and the rest. Optionally add a `summary.emt` that formats the min and max.

5. **`Depends: R (>= 3.5.0)` is wrong.** `as.data.frame.emt` (`R/emt.R:622`) uses `deparse1()`, which was added in R 4.0.0, so loading a data frame column fails on R 3.x. STATUS.md:22 itself says the 3.5.0 figure is a guess.
   - **Fix:** set `Depends: R (>= 4.0.0)` (or `4.1.0` if you use `mtfrm` from item 3), or replace `deparse1` with `paste(deparse(substitute(x), 500L), collapse = " ")`.

6. **The top-level `LICENSE-MIT` and `LICENSE-APACHE` files cause a NOTE.** `--as-cran` reports "Non-standard files/directories found at top level". CRAN also does not want the full text of standard licences shipped: Apache-2.0 is in R's licence database, and for MIT only the two-line `LICENSE` stub is allowed.
   - **Fix:** add `^LICENSE-MIT$` and `^LICENSE-APACHE$` to `.Rbuildignore` and keep them in git.
   - The license syntax `MIT + file LICENSE | Apache License 2.0` itself is valid. `R CMD check` accepted it without comment, and `LICENSE` (`YEAR: 2026` / `COPYRIGHT HOLDER: Earth Metric Time contributors`) matches CRAN's MIT template exactly.

7. **The tests need `jsonlite` and `stop()` without it.** `tests/vectors.R:20` does this. CRAN runs checks without Suggested packages (`_R_CHECK_FORCE_SUGGESTS_=false`), and a test that stops there is a policy violation that gives an ERROR.
   - **Fix:** wrap the file in `if (requireNamespace("jsonlite", quietly = TRUE)) { ... } else cat("jsonlite not installed: vectors NOT tested\n")`. That keeps the skip visible in the log. Alternatively, move `jsonlite` to `Imports` (it is tiny, but a runtime dependency for tests only is unidiomatic).

8. **The test suite is slow for CRAN.** Under `R CMD check`, `behaviour.R` took 98 s CPU / 85 s elapsed and `vectors.R` took 125 s / 86 s. The property loop at `tests/behaviour.R:74-96` runs 20,000 instants × 19 precisions × 3 forms. CRAN asks for check times of "a few minutes" in total, and the full suite runs on every CRAN platform, including slow ones.
   - **Fix:** use `n <- if (nzchar(Sys.getenv("NOT_CRAN"))) 20000 else 1000`, or an `EMT_FULL_TESTS` switch, and set it in your own CI.

9. **Parsing a duration is quadratic in the number of digits (denial of service on untrusted input).**
   - `.DURATION_RE` (`R/emt.R:730`) allows unbounded `[0-9]+`.
   - `.big_mul_small` (`R/emt.R:891-905`) grows a vector with `c()` one digit at a time.
   - Measured: a 5,000-digit duration takes 0.08 s and a 20,000-digit one 0.64 s, so 1 MB of digits would take on the order of half an hour of CPU.
   - Stamps and MJD are already capped (9-digit year, 15-digit day count) and reject quickly.
   - **Fix:** reject an integer part longer than about 30 digits before doing the arithmetic. Durations beyond that are far outside any int64 or time range anyway.
   - Also truncate the input echoed in error messages (`.strict`, `R/emt.R:817`) to about 60 characters. A 1 MB bad string currently produces a 1 MB error message.

10. **`as.character()` is lossy, and it feeds `write.csv`, `factor`, `table` and `match`.** `as.character.emt` (`R/emt.R:578`) writes 5 digits, so `write.csv(data.frame(at = x))` silently writes a 0.864 s reading. SPEC §3 says "serialisers that must not lose precision either write 14+ digits ... or store the native instant". The 5-digit display default is per spec, but users will assume `write.csv` round-trips.
    - **Fix:** either document this prominently in `?emt_stamp` and the README ("to save, use `emt_stamp(x, 18)` or `emt_unix_ns(x)`"), or make `as.character` emit 18 digits while `format` and `print` keep 5. Note that the second option changes the `as.character` assertion in `tests/vectors.R` and `tests/behaviour.R`. Item 3's `mtfrm.emt` removes the `match` part of the problem either way.

11. **STATUS.md is stale about the licence and the check result.**
    - STATUS.md:10 says the check has "1 WARNING: the non-standard licence field".
    - STATUS.md:32-34 say `License: Proprietary ...` and "There is no LICENSE file".
    - Both have been false since commit da6d34c. The real `--as-cran` result is 2 NOTEs (Authors@R and the top-level licence files), plus the ERROR when the vectors are absent.
    - STATUS.md:23 says `--as-cran` was never run; it has now been run, and the results are above.
    - **Fix:** rewrite the "Verified" check row and the "Things to fix" list.

## Nits

12. **README.md will be stale once published.** README.md:11-12 say "not on CRAN; from a checkout"; after release this becomes `install.packages("earthmetrictime")`. README.md:6 links `../../SPEC.md`, which breaks anywhere outside the monorepo. Use an absolute URL to the spec on the site or the Forgejo repo. README.md is excluded from the tarball by `.Rbuildignore`, which is fine, but the CRAN page will then show no README. Consider shipping it, and the spec link then needs to be absolute.
13. **Add `BugReports:`** (the Forgejo issues URL) to DESCRIPTION. CRAN reviewers like it, and the `URL` field points only at the marketing site.
14. **Bad input gives NA with a warning, not an error.** `.whole()` (`R/emt.R:49-53`) coerces with `as.numeric`, so `emt_from_fields("2026", "x")` returns `NA` plus a coercion warning. Raise an error for non-numeric input. Separately, `emt_stamp(x, "3")` fails with an unhelpful "non-numeric argument to mathematical function" from `.precision`; check `is.numeric(precision)` first.
15. **Zero-length inputs recycle to NA.** `emt_from_fields(numeric(0), 1:3)` returns three `NA`s, because `rep_len` of a zero-length vector gives NA. If any argument has length 0, return a length-0 result.
16. **Some common operations error or drop the class.** `c(x, NA)` errors ("no applicable method for 'as_emt' applied to logical"); add `as_emt.logical` that accepts all-NA input. `length(x) <- n`, `as.list(x)`, `lapply(x, ...)` and `unlist(list(x, y))` drop the class and return day numbers. This is the same as with `Date` for some of these, but an `as.list.emt` is cheap.
17. **`names(x) <- ...` names the day vector but not the `ns` attribute.** `str(x)` shows "Named num" with raw day numbers. Harmless, but `[.emt` subsetting by name works only by accident.
18. **`emt_format_duration` has an undocumented upper bound.** It errors with "duration too long to format" above 2^53 output units (`R/emt.R:964`); the reference has no bound. Document it in `?emt_format_duration`, as was done for the week-year range.
19. **The DESCRIPTION Description quotes `'POSIXct'` and `'Date'`.** CRAN reserves single quotes for software and package names, and some reviewers ask for class names to be unquoted. This is minor.
20. **`inst/bin/emt-batch.R` is internal cross-check tooling.** It gets installed for every user. Consider `.Rbuildignore`-ing it and keeping it under `tests/` or the repo's tools. As it stands it is harmless: it reads stdin only and never calls `eval` on input.

## Security

There is no `eval`, no `parse(text=)`, no file or network I/O in the package code, and no compiled code. Parsers are anchored PCRE (`\A...\z`), accept ASCII digits only (full-width digits are rejected; probed) and reject invalid UTF-8, with a warning. The one real issue is item 9: quadratic-time duration parsing and unbounded error-message echo on hostile input.
