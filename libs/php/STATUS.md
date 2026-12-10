# Status — libs/php (`earthmetrictime/emt`)

Tested on Linux x86-64 in Docker, 2026-12-10, against spec 1.0 draft 5 (`spec_version` `1.0-draft5` is asserted). Nothing here has been published to Packagist.

## What was run, and what passed

| Run | PHP | PHPUnit | Carbon | Result |
|---|---|---|---|---|
| `composer install && vendor/bin/phpunit` in the `composer:2` image | 8.5.13 | 11.5.58 | 3.15.2 | 47 tests, 855 858 assertions, 0 failures, 0 warnings/deprecations/notices (re-run 2026-12-10 after the unixMillis/unixMicros and last-week-year fixes) |
| the same test files in the `php:8.1-cli` image (dependencies resolved for PHP 8.1.0 in a vendor directory outside the repository) | 8.1.34 | 10.5.67 | 3.15.2 | 46 tests, 855 831 assertions, 0 failures (before the 2026-12-10 fixes; not re-run on 8.1 since) |
| `php vendor/bin/phpunit` in the `php:8.2-cli`, `php:8.3-cli` and `php:8.4-cli` images, using the `vendor/` directory installed by the `composer:2` run above | 8.2.36, 8.3.37, 8.4.28 | 11.5.58 | 3.15.2 | each: 46 tests, 855 839 assertions, 0 failures (re-run 2026-12-10); after the last-week-year fix 8.2 and 8.4 re-run: 47 tests, 855 858 assertions, 0 failures |

`composer validate --strict`: valid. Neither image has `bcmath` or `gmp` loaded on the 8.1 run, so
the claim "no extensions required" was exercised, not assumed.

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
- **Duration parsing (drafts 3 and 5):** duration_ok 17/17 and duration_bad 20/20 rejected, counts pinned.
  `Duration::parse()` returns a `Duration`; `Duration::parseNanos()` gives the signed nanoseconds as a
  decimal string and is checked on all 17 rows; `Duration::parseNanosInt()` is checked on the 16 rows
  that fit a 64-bit int and asserted to throw on the one that does not
  (`123456789.123456789d` = 10666666580266666569600 ns). Parsing follows the draft-5 rule — the
  smallest whole-nanosecond magnitude inside the written interval, else its start truncated toward
  zero, then the sign — in integer and digit-string arithmetic only (fractions reach 24 digits in
  microdays).
- **duration_roundtrip (draft 5): 200 of 200 rows.** Each of d18, d14, md15, ud12 and d6 formats from
  `ns` to the given string, parses to the given `parsed_*`, and formats back to the same string; the
  first four parse back to `ns` exactly. In addition `format(parse(s)) === s` is checked at nine
  unit/precision combinations on all 209 `durations` + `duration_roundtrip` values.
- **spoken (draft 4): 1000 of 1000 rows** through `Emt::spokenMillidays()` and through `$t->spoken()`
  on an instant in each milliday; values outside 0–999 throw.
- **DateInterval adapter:** `toDateInterval(truncate: true)` then `fromDateInterval()` returns the
  duration truncated toward zero to the microsecond on all 226 values of `durations`, `duration_ok` and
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
- **SPEC §4 guards (asserted, both PHP versions):** `filter_var()` with `FILTER_VALIDATE_EMAIL`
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
- The package has no JSON serialisation (`JsonSerializable` is not implemented), so there is no
  serialiser default to set; a caller who needs a lossless text form should write `format(18)`.
- Durations are limited to about ±7.3 × 10^11 days; a well-formed duration beyond that throws
  `EmtException` (not `ParseException`).
- PHP 8.2, 8.3 and 8.4 were run with the dependency set Composer resolved under 8.5 (see the table), not with a
  separate `composer install` on each version. 32-bit PHP is unsupported and untested.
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

The owner has not chosen a licence. `composer.json` says `"license": "proprietary"` (Composer's
value for "no licence granted") and there is no LICENSE file.

## Reproduce

From the repository root (the vectors file must be visible, so mount the root):

    mkdir -p /tmp/emt-php-home
    docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp/home -e COMPOSER_HOME=/tmp/home/composer \
      -v /tmp/emt-php-home:/tmp/home -v "$PWD":/w -w /w/libs/php composer:2 \
      sh -c "composer install && vendor/bin/phpunit"
