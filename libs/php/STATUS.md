# Status — libs/php (`earthmetrictime/emt`)

Tested on Linux x86-64 in Docker on 2026-12-11 against spec 1.0 draft 7 (the suite asserts `spec_version` `1.0-draft7`): 72 tests and 886 367 assertions pass on PHP 8.1, 8.2, 8.3, 8.4 and 8.5, with every row of every section of `vectors/vectors.json` checked, including draft 7's deciday and centiday units, durations in words and moons. Not yet published to Packagist.

## What was run, and what passed

| Run | PHP | PHPUnit | Carbon | Result |
|---|---|---|---|---|
| `composer update && vendor/bin/phpunit` in the `composer:2` image | 8.5.13 | 11.5.58 | 3.15.2 | 72 tests, 886 367 assertions, 0 failures, 0 warnings (2026-12-11) |
| dependencies resolved for PHP 8.1.0 (`composer config platform.php 8.1.0`) in a copy under `/tmp`, then `php vendor/bin/phpunit` in each of the `php:8.1-cli`, `php:8.2-cli`, `php:8.3-cli` and `php:8.4-cli` images | 8.1.34, 8.2.36, 8.3.37, 8.4.28 | 10.5.67 | 3.15.2 | each: 72 tests, 886 367 assertions, 0 failures (2026-12-11) |
| differential fuzz against `reference/emt_ref.py` (PHP 8.4): 3 000 random days × random style through `toWords()`; 6 000 strings (the reference's output and a one-character mutation of it) through `parseWords()`; 2 000 each of `nthWeekdayOfQuarter`, `nthWeekdayOfYear` and `nextQuarterly` (instants up to ±10^20 ns) | 8.4.28 | – | – | 15 000 cases, 0 mismatches; 67 mutated strings name a year beyond ±999 999 999, which the reference accepts and this package rejects by design (see limits) |
| draft-7 differential fuzz against the reference (PHP 8.4, 2026-12-11): 4 000 random durations (±10^6, ±10^15 and ±10^22 ns, and whole multiples of each unit) through `toWords()` with a random unit (`auto`, every symbol, `µd`), style and precision 0–18; 8 000 strings (the reference's output and a one-character mutation) through `Duration::parseWords()`; 8 000 `format()` calls in `dd` and `cd`; 2 000 random days through the `Moon` words style | 8.4.28 | – | – | 22 000 cases, 0 mismatches; 30 mutated strings name a duration beyond the supported ±7.3 × 10^11 days, which the reference accepts and this package rejects by design |

`composer validate --strict`: valid. The 8.1 image has neither `bcmath` nor `gmp` loaded, so "no
extensions required" was exercised, not assumed. The CI workflow (`.github/workflows/conformance.yml`)
is configured to run the suite on PHP 8.1 and 8.4 on Linux and 8.4 on macOS and Windows; this file
records only the runs above, made on this machine.

### Against `vectors/vectors.json` (read whole from the repository root; nothing copied)

- **instants: 6 576 of 6 576 rows, none skipped.** Every field (`week_year`, `day`, `ns_of_day`,
  `weekday`, `week`, `quarter`, `leap_week`, `long_year`, `mjd_day`) and every formatted column
  (`date`, `stamp3/5/9`, `restricted3`, `url3`, `short3`, `time3/5`, `clock3/5`, `mjd0/3/5`) is
  compared, plus `unix_ns` string → instant → string, fields → instant, and the parse bound
  `parse(format(t,p)) ≤ t < parse(format(t,p)) + 10^-p day` for all parsed forms at
  p = 0, 3, 5, 9 and 18. Also on every row: `parse(format(t, 14)) = t` exactly for the stamp,
  restricted, URL and MJD forms, `parseTime(formatTime(t, 18))` = `ns_of_day`, and
  `format(parse(s), p) = s` at p = 10, 12, 13 and 16 for stamps and day counts.
- **roundtrip (draft 2): 407 of 407 rows, none skipped.** At 12, 14 and 18 digits: `format` and
  `formatMjd` equal `stampN`/`mjdN`; `parse` of the stamp, the day count, the restricted form and the
  URL form all equal `parsedN` (compared as decimal strings); `format(parse(s), N) = s`;
  `truncatedTo(N)` equals `parsedN`; `time18` formats and parses back to the row's nanosecond of day.
- **How 64-bit integers were handled:** 1 279 rows have a `unix_ns` that overflows a PHP int. The
  core never holds a nanosecond count in one int: an instant is (Unix day, nanosecond of day) and
  `unix_ns` is exchanged as a decimal string using hand-written exact long division/multiplication.
  So those 1 279 rows are tested like the rest. The int convenience path (`fromUnixNs(int)`,
  `unixNsInt()`) is tested on the 5 297 rows that fit, and asserted to throw on the 1 279 that do not.
- parse_ok 29/29, parse_bad 41/41 rejected, parse_url_ok 3/3, time_ok 9/9, time_bad 17/17 rejected,
  years 863/863, plus_years 9/9 (clamp mode, and the reject mode throws exactly on the 3 clamped
  rows), durations 9/9 (each from both string and int input).
- **Duration parsing (drafts 3, 5 and 7):** duration_ok 27/27 and duration_bad 26/26 rejected, counts pinned.
  `Duration::parse()` returns a `Duration`; `Duration::parseNanos()` gives the signed nanoseconds as a
  decimal string and is checked on all 27 rows; `Duration::parseNanosInt()` is checked on the 26 rows
  that fit a 64-bit int and asserted to throw on the one that does not
  (`123456789.123456789d` = 10666666580266666569600 ns). Parsing follows the draft-5 rule — the
  smallest whole-nanosecond magnitude inside the written interval, else its start truncated toward
  zero, then the sign — in integer and digit-string arithmetic only (fractions reach 24 digits in
  microdays).
- **duration_roundtrip (draft 5): 200 of 200 rows.** Each of d18, d14, md15, ud12 and d6 formats from
  `ns` to the given string, parses to the given `parsed_*`, and formats back to the same string; the
  first four parse back to `ns` exactly. In addition `format(parse(s)) === s` is checked at nine
  unit/precision combinations on all 209 `durations` + `duration_roundtrip` values.
- **Draft 6, dates in words and recurrences: every row, counts pinned.** words 377/377: for each
  row `isoWeek()`, `isoWeekday()`, `quarterNumber()` (null in the leap week), `weekOfQuarter()`,
  `weekdayName()`, `isLeapWeek()` and all six `toWords()` styles equal the row; `parseWords()` of the
  `day`, `quarter`, `season`, `year` and `week` strings (and of the season string with "Autumn" for
  "Fall") returns that week-year and day at 00:00; the `display` string is refused. words_bad 17/17
  rejected with `ParseException`. recur_quarter 60/60, recur_year 25/25, next_quarterly 60/60
  (instants compared as decimal strings). On all 6 576 `instants` rows `quarterNumber()` and
  `weekOfQuarter()` are also checked against the row's 0-based fields. `tests/WordsTest.php` adds the
  spec's own examples, ordinal suffixes 1st–53rd and their wrong forms, negative and 9-digit years,
  the leap week, argument range checks, and that `nextQuarterly()` is strictly after its instant.
- **Draft 7, units, durations in words and moons: every row, counts pinned.** units 5/5 (each
  constant `Duration::DAY` … `MICRODAY` by name, `Duration::UNITS` by symbol, and `parse('1' . symbol)`);
  duration_units 52/52 (all six `dd`/`cd` columns: format, parse to `parsed_*`, format back);
  duration_words 50/50 (all 14 columns, `auto` and fixed units, both styles, each read back by
  `Duration::parseWords()` and written again unchanged); duration_words_ok 19/19; duration_words_bad
  24/24 rejected with `ParseException`; moons 377/377 (`moon()`, `dayOfMoon()`, null in the leap week,
  the `Moon` words style, read back by `Emt::parseWords()`); moons_bad 14/14 rejected; the changed
  duration_ok 27/27 (including `1dd`, `2cd`) and duration_bad 26/26 rejected. `tests/WordsTest.php`
  adds the spec's moon examples (2026@094 is moon 4, day 11; every moon starts on a Monday).
- **spoken (draft 4): 1000 of 1000 rows** through `Emt::spokenMillidays()` and through `$t->spoken()`
  on an instant in each milliday; values outside 0–999 throw.
- **DateInterval adapter:** `toDateInterval(truncate: true)` then `fromDateInterval()` returns the
  duration truncated toward zero to the microsecond on all 236 values of `durations`, `duration_ok` and
  `duration_roundtrip`; without `truncate` the sub-microsecond ones throw; PHP's own
  `DateTimeImmutable::add()` moves a UTC value by exactly that much (durations under 3 000 000 days).
  Every seventh microsecond value 0–999 999 round-trips through the float property `f`. Intervals with
  months are refused; `diff()` results are read through their total day count.

### Adapters

- **DateTimeImmutable / DateTime:** all 6 576 rows converted out and back. `DateTime` holds
  microseconds, so the comparison is against the instant floored to the microsecond; the 2 769 rows
  that are whole microseconds round-trip to the identical `unix_ns`. For the 6 214 rows with
  week-year 1–9999, PHP's own ISO week fields (`o`, `W`, `N`) agree with `weekYear()`, `week()+1`,
  `weekday()+1` — an independent implementation of the calendar. Every 50th row is also checked
  through `Asia/Tokyo` and `America/New_York` objects.
- **Carbon 3.15.2:** all 6 576 rows through `Carbon` and `CarbonImmutable`; `setTestNow()`; the
  opt-in macros, and that they are absent until `registerMacros()` is called.
- **SPEC §4 guards (asserted on every PHP version above):** `filter_var()` with `FILTER_VALIDATE_EMAIL`
  (with and without `FILTER_FLAG_EMAIL_UNICODE`), `FILTER_VALIDATE_URL`,
  `FILTER_VALIDATE_DOMAIN|FILTER_FLAG_HOSTNAME` and `FILTER_VALIDATE_IP` all reject `2026@346.534`,
  `2026@046.534`, `2026@100.5` and three more stamps. The hazard in §4.2 is confirmed and pinned by
  a test: `http://2026@046.534/` passes `FILTER_VALIDATE_URL` and `parse_url()` reads user `2026`,
  host `046.534`.

## Not tested / known limits

- **Carbon 2 is not supported and not tested.** Composer refuses to install any 2.72–2.73 release
  because of open security advisories, so the constraint is `^3.0`.
- `DateInterval` stores microseconds, reachable only through the float property `f`. The adapter writes
  the middle of the target microsecond and checks what PHP stored, and throws if that ever differs; this
  was exercised on PHP 8.1.34 and 8.5.13 only. A `DateInterval` day is a calendar day: the conversion
  is exact for UTC values, not for a zone with daylight saving.
- `json_encode()` writes an `Emt` as its 18-digit stamp and a `Duration` as days to 14 digits; both
  parse back exactly (tested). There is no JSON *decoding* hook; call `Emt::parse()`/`Duration::parse()`.
- Durations are limited to about ±7.3 × 10^11 days; a well-formed duration beyond that throws
  `ParseException`. Arithmetic beyond the range (`plusDays(PHP_INT_MAX)` and the like) throws
  `EmtException`, never `TypeError` (tested).
- PHP 8.2, 8.3 and 8.4 were run with the dependency set resolved for 8.1, not with a separate
  `composer install` on each version. 32-bit PHP is unsupported and untested; `composer.json`
  requires `php-64bit`, so Composer refuses to install on it.
- `parseWords()` reads only the English forms of SPEC §3a, exactly as written by `toWords()`; it is
  not a natural-language date parser.
- Symfony Validator, Laravel's `email` rule and `egulias/email-validator` were **not** installed or
  tested; only PHP's built-in filters were. Treat those validators as unknown.
- `Emt::now()` is tested only for "within the current second and microsecond-resolution".
- No static analysis (PHPStan/Psalm) or coding-standard tool was run.
- Range is limited to week-years ±999 999 999 inclusive (both end years work in full; tested) (guards throw `EmtException` beyond); the reference
  implementation is unbounded. Fraction digits are limited to 18, as in the reference.
- A PHP 8.1 bug was worked around: `new DateTimeImmutable('@<seconds>')` is one day off for dates in
  February of year 0 on 8.1.34; `toDateTimeImmutable()` uses `createFromFormat('U u')`, which is
  correct on both versions for every vector row.

## The draft-2 parse rule, and microseconds

- `Emt::parse`, `parseUrl`, `tryParse` and `parseTime` return the **earliest whole nanosecond inside
  the written interval**, or the floor of its start when the interval holds none (the reference's
  `_earliest`), on both the positive and the negative (MJD) side, in exact 64-bit integer
  arithmetic. So 14 or more digits carry a nanosecond exactly; use `format(14)` or more (18 at most)
  for lossless text. `truncatedTo($p)` follows the same rule.
- **No parse path returns a microsecond type.** Every parser returns an `Emt` (nanoseconds) or an
  int nanosecond of day, so the rule is never applied at microsecond resolution in this package.
  `toDateTimeImmutable()`, `toDateTime()` and the Carbon adapter convert an already-parsed instant
  and floor it to the microsecond; that is an adapter conversion, not parsing, and is unchanged.

## Licence

Dual-licensed MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`); `composer.json` says
`["MIT", "Apache-2.0"]`, which Composer reads as a choice. Both files are in the package and are not
export-ignored, so they ship in the dist archive. Checked with `git archive` of the split commit
(what GitHub serves Packagist as the dist zip): it holds `composer.json`, `README.md`, `CHANGELOG.md`,
both licence files and `src/` only.

## Publishing (not done; owner steps)

Packagist reads `composer.json` and version tags from the root of a repository, so this package is
published from a read-only split repository, not from the monorepo.

- `tools/split-release.sh v0.1.0` builds the split commit: the history of `libs/php` plus
  `tests/vectors.json` (a copy of the conformance vectors, so the suite also runs there; the suite
  prefers the monorepo's `vectors/vectors.json` when present). Later releases pass the split
  repository's previous `main` so each release is a fast-forward. It pushes nothing. Tested in a
  throwaway clone under `/tmp`: the split commit pushed to a local bare repository, cloned, and
  `composer validate --strict` (valid) and `composer install && vendor/bin/phpunit` there (PHP 8.5.13,
  re-run 2026-12-11: 72 tests, 886 367 assertions, OK, reading `tests/vectors.json`); a second release built with the
  first as its parent is a fast-forward of it.
- **TODO(owner):** create the split repository (proposed name `wrodenbusch/emt-php`), push the commit
  the script prints with tag `v0.1.0`, submit the repository on packagist.org (this claims the
  `earthmetrictime` vendor name, which was free on 2026-12-10), and enable the Packagist GitHub hook.
  Optionally run the script from CI on each release tag. Then change the README's install section from
  "not yet published" to the plain `composer require` line.
- `.gitattributes` keeps `tests/`, `tools/`, `phpunit.xml.dist`, `STATUS.md` and the dotfiles out of
  the dist archive.

## Reproduce

From the repository root (the vectors file must be visible, so mount the root):

    mkdir -p /tmp/emt-php-home
    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp/home -e COMPOSER_HOME=/tmp/home/composer \
      -v /tmp/emt-php-home:/tmp/home -v "$PWD":/w -w /w/libs/php composer:2 \
      sh -c "composer install && vendor/bin/phpunit"
