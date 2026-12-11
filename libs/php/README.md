# earthmetrictime/emt — Earth Metric Time for PHP

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere on
Earth: a year, a day number, and the fraction of the UTC day elapsed — `2026@346.534`. This package
converts exactly between EMT and Unix time, `DateTimeImmutable`/`DateTime` and Carbon, and formats
and strictly parses every written form in the [specification](https://earthmetrictime.org).

PHP 8.1+, 64-bit. No extensions required (no bcmath, no gmp), no runtime dependencies, no floats.

## Install

**Not yet published to Packagist.** Once it is, this will work:

    composer require earthmetrictime/emt

Until then, clone https://github.com/wrodenbusch/metric-time and add `libs/php` as a
[`path` repository](https://getcomposer.org/doc/05-repositories.md#path):

    composer config repositories.emt path /path/to/metric-time/libs/php
    composer require earthmetrictime/emt:@dev

## Example

```php
use EarthMetricTime\Emt;
use EarthMetricTime\WordStyle;

$t = Emt::fromDateTime(new DateTimeImmutable('2026-12-10T12:48:57.6Z'));
echo $t->format(3);            // 2026@346.534
echo $t->formatTime();         // 534emt
echo Emt::parse('2026@346.534')->toDateTimeImmutable()->format(DATE_ATOM);   // 2026-12-10T12:48:57+00:00
echo $t->toWords();            // the 11th Thursday of Q4 2026
echo $t->toWords(WordStyle::Display);   // Thursday · week 50 · Q4
echo Emt::now();               // e.g. 2026@346.53412
```

## `weekYear()`, not `year()`

The year in a stamp is the **ISO 8601 week-numbering year**, which differs from the Gregorian year
on a few days around most New Years: 1 January 2027 is `2026@368`. There is deliberately no `year()`
accessor. Never copy `weekYear()` into a Gregorian date or the other way round — convert through
the instant (`toDateTimeImmutable()`, `fromDateTime()`). Day numbers count from 0. Weeks,
weekdays, quarters and the optional four-week moons are shown counted from 1 (below).

## Fields

`weekYear()`, `day()` (from 0), `nsOfDay()`, `isLeapWeek()`, `isLongYear()`, `mjdDay()`,
`milliday()`, `unixDay()`.

For display, weeks, weekdays and quarters are labels and count from 1, as on every calendar:

| Accessor | Range | 2026@346 |
|---|---|---|
| `isoWeek()` | 1–53 (the ISO 8601 week number) | 50 |
| `isoWeekday()` | 1 = Monday … 7 = Sunday | 4 |
| `weekdayName()` | `"Monday"` … `"Sunday"` | `"Thursday"` |
| `quarterNumber()` | 1–4; `null` in the leap week (days 364–370) | 4 |
| `weekOfQuarter()` | 1–13; `null` in the leap week | 11 |
| `moon()` | 1–13 (four-week moons, each starting on a Monday); `null` in the leap week | 13 |
| `dayOfMoon()` | 1–28; `null` in the leap week | 11 |

For arithmetic, `week()`, `weekday()` (0 = Monday) and `quarter()` (4 = the leap week) count
from 0. Show the 1-based ones to people: `Thursday · week 50 · Q4`, never "week 49".

## Dates in words

`toWords(WordStyle $style = WordStyle::Quarter)` writes the English forms of the specification,
word for word; `Emt::parseWords()` reads them back strictly (exact casing and spacing, the right
ordinal suffix, `Autumn` accepted for `Fall`) and returns 00:00 UTC of that day, or throws
`ParseException` (`tryParseWords()` returns `null`).

| `WordStyle` | 2026@346 | in the leap week (2026@367) |
|---|---|---|
| `Quarter` (default) | `the 11th Thursday of Q4 2026` | `leap Thursday 2026` |
| `Season` (casual) | `the 11th Thursday of Fall 2026` | `leap Thursday 2026` |
| `Year` | `the 50th Thursday of 2026` | `the 53rd Thursday of 2026` |
| `Week` | `Thursday of week 50, 2026` | `Thursday of week 53, 2026` |
| `Day` | `2026 day 346` | `2026 day 367` |
| `Display` (never parsed) | `Thursday · week 50 · Q4` | `Thursday · leap week` |
| `Moon` (optional) | `moon 13, day 11, 2026` | `leap Thursday 2026` |

Moons are an alternative month-sized label ("rent is due on day 1 of each moon"); quarters stay
the primary division, and the two never mix in one written date.

Season names are names for quarters (Q2 is "Spring"), not astronomical seasons; use Q1–Q4 in
contracts, schedules and software.

## Recurrences

Every quarter is exactly 13 weeks, so "every third Monday of the quarter" is the same four day
numbers every year (014, 105, 196, 287):

```php
Emt::nthWeekdayOfQuarter(2026, 4, 3, 1);       // 2026@287: 3rd Monday of Q4 (n = 1..13, or -1..-13 from the end)
Emt::nthWeekdayOfQuarter(2026, 2, -1, 5);      // the last Friday of Q2, which is its 13th
Emt::nthWeekdayOfYear(2026, 50, 4);            // 2026@346: the 50th Thursday (n = 1..52/53, or negative)
$t->nextQuarterly(3, 1);                       // 00:00 UTC of the next 3rd Monday of a quarter after $t
```

Weekdays are ISO numbers, 1 = Monday … 7 = Sunday. All return an `Emt` at 00:00 UTC and throw
`EmtException` for arguments out of range.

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
| Duration | `Duration::format('d'\|'dd'\|'cd'\|'md'\|'ud', 3)` | `Duration::parse()` | `0.062d`, `2cd`, `62.5md`, `62500ud` |
| Duration in words | `$d->toWords('auto', DurationWordStyle::Short, 0)` | `Duration::parseWords()` | `2 centi`, `2 centidays`, `0.5 days` |
| JSON | `json_encode($t)`, `json_encode($d)` | `Emt::parse()`, `Duration::parse()` | `"2026@346.534000000000000000"`, `"0.06250000000000d"` |

Fractions are **truncated, never rounded**; precision is 0–18 digits. Parsing is strict (whole
string, ASCII digits, the day must exist in that year) and throws `ParseException` (a subclass
of `EmtException`, which every invalid argument throws, including arithmetic beyond the range);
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

Written durations parse strictly (`-?DIGITS[.DIGITS]` then `d`, `dd`, `cd`, `md`, `ud` or `µd`; no spaces, no `+`,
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

### Units and durations in words

| Constant | Symbol | Formal name | Everyday name | Nanoseconds | In old units |
|---|---|---|---|---|---|
| `Duration::DAY` | `d` | day | day | 86 400 000 000 000 | 24 h |
| `Duration::DECIDAY` | `dd` | deciday | deci | 8 640 000 000 000 | 2 h 24 min |
| `Duration::CENTIDAY` | `cd` | centiday | centi | 864 000 000 000 | 14 min 24 s |
| `Duration::MILLIDAY` | `md` | milliday | milli | 86 400 000 000 | 86.4 s |
| `Duration::MICRODAY` | `ud` (`µd`) | microday | micro | 86 400 000 | 0.0864 s |

The constants are integer nanoseconds; `Duration::UNITS` maps each symbol to its size. A clock
reads digit by digit: `.534` is 5 deci, 3 centi, 4 milli.

```php
use EarthMetricTime\DurationWordStyle;

Duration::parse('2cd')->format('md', 0);                 // "20md"
$half = Duration::ofSeconds(1800);
$half->toWords();                                        // "2 centi"  (largest unit with one whole; truncated)
$half->toWords('cd', DurationWordStyle::Formal, 2);      // "2.08 centidays"
Duration::ofSeconds(43200)->toWords('d', precision: 1);  // "0.5 days" (singular only for exactly 1 or -1)
Duration::parseWords('1 deciday')->toNanos();            // "8640000000000"
```

`toWords()` writes the number exactly as `format()` does. `Short` names (deci, centi, milli, micro)
have no plural; `Formal` ones do. `parseWords()` reads both styles strictly and throws
`ParseException` otherwise (`tryParseWords()` returns `null`).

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

`Emt` and `Duration` implement `JsonSerializable` with lossless text (18 digits for an instant, 14
for a duration in days), and `unserialize()` re-validates its input.

## Range

Week-years −999 999 999 to 999 999 999, to the nanosecond. See `STATUS.md` for exactly what has
been tested. `Calendar` and everything under `EarthMetricTime\Internal` are internal helpers, not
public API.

## Licence

MIT OR Apache-2.0, at your option (`LICENSE-MIT`, `LICENSE-APACHE`).
