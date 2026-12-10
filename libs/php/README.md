# earthmetrictime/emt — Earth Metric Time for PHP

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere on
Earth: a year, a day number, and the fraction of the UTC day elapsed — `2026@346.534`. This package
converts exactly between EMT and Unix time, `DateTimeImmutable`/`DateTime` and Carbon, and formats
and strictly parses every written form in the [specification](https://earthmetrictime.com).

PHP 8.1+, 64-bit. No extensions required (no bcmath, no gmp), no runtime dependencies, no floats.

## Install

    composer require earthmetrictime/emt

(Not yet published to Packagist; until it is, add this directory as a
[`path` repository](https://getcomposer.org/doc/05-repositories.md#path).)

## Example

```php
use EarthMetricTime\Emt;

$t = Emt::fromDateTime(new DateTimeImmutable('2026-12-10T12:48:57.6Z'));
echo $t->format(3);            // 2026@346.534
echo $t->formatTime();         // 534emt
echo Emt::parse('2026@346.534')->toDateTimeImmutable()->format(DATE_ATOM);   // 2026-12-10T12:48:57+00:00
echo Emt::now();               // e.g. 2026@346.53412
```

## `weekYear()`, not `year()`

The year in a stamp is the **ISO 8601 week-numbering year**, which differs from the Gregorian year
on a few days around most New Years: 1 January 2027 is `2026@368`. There is deliberately no `year()`
accessor. Never copy `weekYear()` into a Gregorian date or the other way round — convert through
the instant (`toDateTimeImmutable()`, `fromDateTime()`). Days, weeks, weekdays (0 = Monday) and
quarters all count from 0; there are no months.

## Fields

`weekYear()`, `day()`, `nsOfDay()`, `weekday()`, `week()`, `quarter()` (4 = the leap week),
`isLeapWeek()`, `isLongYear()`, `mjdDay()`, plus `isoWeek()`, `isoWeekday()`, `milliday()`,
`unixDay()`.

## Written forms

| Form | Format | Parse | Example |
|---|---|---|---|
| Stamp | `format($precision = 5)` | `Emt::parse()` | `2026@346.53412` |
| Date | `formatDate()` / `format(0)` | `Emt::parse()` | `2026@346` |
| Time alone | `formatTime($precision = 3)` | `Emt::parseTime()` → ns of day | `534emt`, `534.12emt` |
| Clock face | `formatClock(3)` | never parsed | `.534` |
| Short stamp | `formatShort(3)` | never parsed | `@346.534` |
| Day count | `formatMjd(5)` | `Emt::parse()` | `mjd61384.53412` |
| Restricted | `formatRestricted(5)` | `Emt::parse()` | `2026emt346.53412` |
| URL | `formatUrl(5)` | `Emt::parseUrl()` | `2026%40346.53412` |
| Duration | `Duration::format('d'\|'md'\|'ud', 3)` | `Duration::parse()` | `0.062d`, `62.5md`, `62500ud` |

Fractions are **truncated, never rounded**; precision is 0–18 digits. Parsing is strict (whole
string, ASCII digits, the day must exist in that year) and throws `ParseException`;
`Emt::tryParse()` returns `null` instead. A written value names an interval; parsing returns the earliest nanosecond inside it, so `format(parse($s), $p) === $s` and 14 or more digits carry a nanosecond exactly (write `format(14)`–`format(18)` when text must be lossless).

## Adapters

Every conversion goes through the instant; the time zone of an input object never matters.

| From / to | In | Out | Notes |
|---|---|---|---|
| Unix nanoseconds | `Emt::fromUnixNs(int\|string)` | `unixNs(): string`, `unixNsInt(): int` | A PHP int holds nanoseconds only for 1677–2262. The string form covers everything; `unixNsInt()` throws outside the range, `fitsUnixNsInt()` tells you first. |
| Unix seconds / ms / µs | `fromUnixSeconds($s, $nanos = 0)`, `fromUnixMillis()`, `fromUnixMicros()` | `unixSeconds()`, `unixMillis()`, `unixMicros()` | Floored; `unixMillis()`/`unixMicros()` throw `EmtException` outside 64 bits. |
| `DateTimeImmutable`, `DateTime`, any `DateTimeInterface` | `Emt::fromDateTime()` | `toDateTimeImmutable()`, `toDateTime()` | UTC out. `DateTime` holds microseconds: output is floored to the microsecond. |
| Carbon / CarbonImmutable | `CarbonAdapter::fromCarbon()` (or `Emt::fromDateTime()`) | `CarbonAdapter::toCarbonImmutable()`, `toCarbon()` | Needs `nesbot/carbon` 3.x (suggested, not required). `CarbonAdapter::now()` honours `Carbon::setTestNow()`. |
| Carbon macros (opt-in) | `CarbonAdapter::registerMacros()` | `$carbon->toEmt()`, `$carbon->emtStamp(5)` | Nothing is added to Carbon unless you call this. |
| EMT fields | `Emt::of($weekYear, $day, $nsOfDay = 0)` | the field accessors | |
| MJD | `Emt::fromMjdDay($mjdDay, $nsOfDay = 0)` | `mjdDay()`, `formatMjd()` | Never a float day count. |
| Days | `Emt::fromUnixDay($unixDay, $nsOfDay = 0)` | `unixDay()` | |

## Arithmetic

```php
$t->plusDays(1); $t->plusWeeks(2); $t->plusMillidays(250); $t->plusNanos(-1);
$t->plus(Duration::ofMillidays(62));           // Duration: ofNanos, ofDays, ofMillidays, ofMicrodays, ofSeconds
$t->until($other)->format('md', 1);            // "62.5md"
$t->plusYears(1);                              // same day number next week-year; day 364-370 clamps to 363
$t->plusYears(1, YearOverflow::Reject);        // ... or throws EmtException instead
```

Written durations parse strictly (`-?DIGITS[.DIGITS]` then `d`, `md`, `ud` or `µd`; no spaces, no `+`,
no leading zeros, at most 18 fraction digits). A written duration names an interval, and parsing returns
the smallest whole-nanosecond magnitude inside it (else its start truncated toward zero), then the sign —
the same rule as for instants. So `Duration::parse($d->format($u, $p))->format($u, $p)` never changes, and
`format('d', 14)` (or `'md', 15`, `'ud', 12`) carries a nanosecond duration exactly:

```php
Duration::parse('62.5md');                     // a Duration; ParseException if not one
Duration::parseNanos('0.0625d');               // "5400000000000" (decimal string: it may exceed 64 bits)
Duration::parseNanosInt('-1.5d');              // -129600000000000 (int; EmtException if it does not fit)
Duration::tryParse('1 d');                     // null
```

There is no year-length duration unit: week-years are 364 or 371 days long.

`DateInterval`: `$d->toDateInterval()` gives days, hours, minutes, seconds and microseconds (never months
or years; `invert` for negative durations) and throws if the duration is not a whole number of
microseconds unless you pass `truncate: true`. `Duration::fromDateInterval($i)` accepts an interval with
no month or year part, or one made by `diff()` (its total day count is used). A day is 86 400 s, so add
the result to UTC values.

Spoken English (optional part of the spec): `$t->spoken()` and `Emt::spokenMillidays(534)` give
`"five thirty-four E M T"`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. PHP's `filter_var()` rejects it as an e-mail address,
URL, host name and IP address (this package's tests assert that), but other validators and
auto-linkers may not, so:

- Show stamps in `<time>`/`<code>`; never auto-link them. `Emt::isStamp($s)` lets you exclude them
  before running a mention or address detector.
- Never put a stamp directly after `//`: PHP's `parse_url('http://2026@046.534/')` reads user
  `2026` at host `046.534`, and `FILTER_VALIDATE_URL` calls it valid. In a path or query use
  `formatUrl()` (`2026%40346.534`).
- Where `@` is forbidden use `formatRestricted()` (`2026emt346.534`) and nothing else.
- Keep machine logs on ISO 8601 UTC and add the stamp as an extra field; e-mail-redacting log
  scrubbers will otherwise delete it.

## Range

Week-years −999 999 999 to 999 999 999, to the nanosecond. See `STATUS.md` for exactly what has
been tested.
