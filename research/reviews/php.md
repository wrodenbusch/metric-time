# Pre-release review: `libs/php` (`earthmetrictime/emt`) for 0.1

Reviewer: independent agent, 2026-12-10. Read-only; all builds in temp copies under `/tmp`.

**Verdict: READY AFTER FIXES.** The code is correct as far as I could test it. One packaging blocker remains: Packagist cannot publish this package from where it sits now. The rest is documentation drift and small hardening.

## What I ran

- `composer validate --strict`: valid. `composer install && vendor/bin/phpunit` (composer:2 image, PHP 8.5.13, PHPUnit 11.5.58): **47 tests, 855 858 assertions, OK**. `composer audit`: no advisories.
- PHP 8.1.34 (`php:8.1-cli`, dependencies resolved with `platform.php=8.1.0`, PHPUnit 10.5): **47 tests, 855 858 assertions, OK**. bcmath and gmp were not loaded, which confirms the "no extensions" claim on the current code. That closes the "8.1 not re-run since the fixes" gap noted in STATUS.md.
- The tests load the **whole** `vectors/vectors.json` from the repo root (`tests/VectorsTest.php:24`). They assert `spec_version` `1.0-draft5` and pin the row counts. I found no skip paths.
- **Differential fuzz against `reference/emt_ref.py`: 10 000 cases, 0 mismatches.** The cases were:
  - 4 000 random instants across ±1e9 years at random precision 0–18. Each checked stamp and MJD formatting plus a `format(parse(s)) == s` round trip.
  - 6 000 random stamp, MJD (including negative), duration (all four units, 0–18 fraction digits) and time-alone strings. Each checked parse accept/reject and the exact nanoseconds.
- All README examples, run verbatim, produce the outputs the README states.
- Edge probes:
  - Strict parsing rejects a trailing `\n`, full-width digits, `+2026@…`, `@346.534`, `mjd-0` and `mjd-0.000`.
  - `mjd-0.750` parses to 1858-11-16T06:00Z.
  - Both extreme years (±999 999 999) work, and year 1 000 000 000 raises `ParseException`.
  - No floats are used, and there is no public bare `year`. Every division in the calendar code goes through `floorDiv`/`floorMod`.

## Correctness vs SPEC/reference

Floor division, truncation, the earliest-instant parse rule (including the negative-MJD side in `Ns::negFracToNs`), range limits, `weekYear()` naming, durations and spoken forms all agree with the reference. I found no correctness defect.

## Blocker

1. **Packagist cannot ingest a package from a monorepo subdirectory.** `composer.json` is at `libs/php/composer.json`, inside `github.com/wrodenbusch/metric-time`. Packagist reads `composer.json` from the repository root and takes versions from root-level tags (`v0.1.0`). Submitting the monorepo URL will fail ("No composer.json found"), or would publish the wrong thing.
   **Fix:** publish from a read-only split repository, e.g. `wrodenbusch/emt-php`. Build it with `git subtree split --prefix=libs/php` or splitsh-lite, preferably from CI on each tag. Tag `v0.1.0` there and submit that URL. Update README "Install" (`README.md:13-15`) once it is live.
   - The split repo will not contain `vectors/`, so `tests/VectorsTest.php:24` will fail there. Either ship a copy of `vectors.json` in the split (generated, with its hash checked in CI) or document that tests run only in the monorepo.

## Should-fix

2. **`libs/php/STATUS.md:112-115` is wrong now.** It says the licence is `"proprietary"` with no LICENSE file. `composer.json` says `["MIT", "Apache-2.0"]`, and `LICENSE-MIT`/`LICENSE-APACHE` exist. Replace the section with "Dual-licensed MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`)".
   - README has **no licence section at all**. Add one line.
   - `composer.json` `"license": ["MIT","Apache-2.0"]` means disjunctive (OR) to Composer, which is correct.
3. **`json_encode($emt)` silently yields `{}`** (verified), and so does `json_encode($duration)`. The private readonly properties are invisible to JSON. A framework serialising a model with an `Emt` field loses the value with no error. This also runs against SPEC §3, "serialisers that must not lose precision…".
   **Fix:** implement `\JsonSerializable` on `Emt`, returning `format(18)` (lossless). Do the same on `Duration`, returning `format('d', 14)`. Or at minimum throw from `jsonSerialize()` so the loss is loud. Add a test either way.
4. **Overflow raises `TypeError`, not `EmtException`.** I confirmed this for `plusDays(PHP_INT_MAX)`, `plusWeeks(PHP_INT_MAX)`, `plusYears(PHP_INT_MAX)` and `Duration::ofDaysAndNanos(PHP_INT_MAX, PHP_INT_MAX)`. Int overflow promotes to float, and the strict-typed constructor then rejects it (`Emt.php:471,476`, `Calendar.php:120,124`, `Duration.php:63`). Callers catching `EmtException` (documented as "any invalid argument") miss it.
   **Fix:** bound-check the operand against `MAX_ABS_UNIX_DAY` (or `MAX_ABS_WEEK_YEAR`) before adding, and throw `EmtException`. Add tests.
5. **No 64-bit guard.** The README says "PHP 8.1+, 64-bit", but the code silently computes garbage on 32-bit PHP (`NS_PER_DAY` alone is above 2^31).
   **Fix:** `"require": { "php-64bit": ">=8.1" }` in `composer.json` (Composer's platform package for this), replacing `"php"`.
6. **`Calendar` is a public, documented class** (`src/Calendar.php`). `daysFromCivil`, `civilYear`, `yearStart`, `plusYears` and `floorDiv` will all become semver-frozen API at 0.1. `civilYear()` returns a Gregorian year from an EMT library, which is exactly the confusion SPEC §2 warns about.
   **Fix:** mark the class `@internal` (or move it to `EarthMetricTime\Internal`). If week-year lengths should be public, expose only `Emt::isLongYear()` and/or a small `WeekYear::length()`.
7. **There is no `.gitattributes` with `export-ignore`.** Dist zips, which come from `git archive`, will ship `tests/`, `phpunit.xml.dist`, `STATUS.md` and `.gitignore`. The tests cannot run outside the monorepo anyway.
   **Fix:** in the package root, `/tests export-ignore`, `/phpunit.xml.dist export-ignore`, `/STATUS.md export-ignore`, `/.gitignore export-ignore`, `/.gitattributes export-ignore`.

## Nits

8. `composer.json` has no `support` block (`issues`, `source`). Packagist shows these. Add them pointing at the split repo.
9. `unserialize()` of a crafted payload bypasses the constructor checks, because `Emt`/`Duration` have no `__unserialize`/`__wakeup` validation. Low risk, since PHP object injection is the caller's problem. Optionally add `__unserialize` that re-validates, or `__serialize` to the 18-digit stamp.
10. `Duration::parse` throws plain `EmtException`, not `ParseException`, for well-formed but out-of-range input (`Duration.php:103`). This is documented. `Emt::parse` converts the same situation into `ParseException`, so the two parsers are inconsistent. Consider `ParseException` in both.
11. `Duration::parse` builds its error message with `json_encode`, while `Emt::parse` uses `quote()`. The error-message style is inconsistent. This is cosmetic.
12. `Emt::parse` accepts `MJD61384.5` (no space) as well as `MJD 61384.5`. That matches the reference regex, so it conforms, but the spec prose only shows `mjd…` and `MJD …`. Flag it upstream if it is unintended.
13. STATUS.md says PHP 8.2–8.4 ran with the dependency set resolved under 8.5. This is fine, but say "CI runs 8.1 and 8.4 on Linux, 8.4 on macOS/Windows" (`.github/workflows/conformance.yml:449-452`), since that is the stronger claim.
14. Supply chain:
    - Zero runtime dependencies. Carbon is only `suggest`ed and dev-required at `^3.0`, which avoids the Carbon 2.72–2.73 advisories.
    - CI uses `shivammathur/setup-php@v2` by tag, not by commit SHA. Pin it to a SHA in the workflow.
    - `composer.lock` is correctly git-ignored for a library.

## Registry name

`earthmetrictime/emt` returns 404 on Packagist (`packages/earthmetrictime/emt.json`), and vendor `earthmetrictime` has no packages, so the name looks free. The first package submitted claims the vendor prefix.

## SPEC §4 guards

- `tests/GuardTest.php` asserts that PHP's `filter_var` EMAIL (with and without the unicode flag), URL, DOMAIN|HOSTNAME and IP filters all reject the three required stamps and more.
- It pins the `http://2026@046.534/` hazard (I reproduced it: user `2026`, host `046.534`).
- It checks that `formatUrl()` equals `rawurlencode()` and survives `parse_url`/`parse_str`, and that the restricted form is a valid DNS label and container tag.
- `Emt::isStamp()` is provided, and the README carries all four §4 rules.

Adequate. The third-party validators (Symfony, Laravel, egulias) are honestly listed as untested.
