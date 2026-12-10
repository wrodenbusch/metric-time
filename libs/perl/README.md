# Time::EarthMetric — Earth Metric Time for Perl

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere on
Earth: a week-year, a day number and the fraction of the UTC day elapsed, as in `2026@346.534`.
This distribution converts between POSIX time and EMT, formats and strictly parses every written form
of the specification, and has adapters for `DateTime` and `Time::Piece`.

## Install

Not on CPAN yet. From this directory:

    perl Makefile.PL && make && make test && make install

It needs perl with 64-bit integers and only core modules. `DateTime` is optional (used only by
`Time::EarthMetric::DateTime`).

## Example

```perl
use Time::EarthMetric;
my $t = Time::EarthMetric->now;                       # or ->from_epoch($seconds, $nanoseconds)
print $t->stamp(3), "  ", $t->time, "\n";             # 2026@346.534  534emt
my $u = Time::EarthMetric->parse('2026@346.534');     # strict; dies on anything else
printf "%d %d %d\n", $u->week_year, $u->day, $u->weekday;   # 2026 346 3   (weekday 0 = Monday)
```

## `week_year`, never `year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few
days around most New Years: 1 January 2027 is `2026@368`. There is deliberately **no `year`
method**. Convert to and from other calendars through the instant, never by copying the year number.
Days, weeks, weekdays and quarters all count from 0.

## What is in it

| Need | Call |
|---|---|
| From POSIX time | `from_epoch($s, $ns)`, `from_epoch_ms($ms)`, `from_unix_ns($int_or_string_or_bigint)`, `now` |
| From fields | `from_fields($week_year, $day, $ns_of_day)`, `from_unix_day`, `from_mjd_day` |
| Parse | `parse` (stamp, restricted form, `mjd…`), `parse_url` (`%40`), `parse_time` (`534emt` → ns of day) |
| Fields | `week_year day ns_of_day weekday week quarter leap_week long_year mjd_day unix_day iso_week iso_weekday` |
| Back to POSIX | `epoch` + `nanosecond`, `epoch_ms` (a `Math::BigInt` beyond 64 bits), `unix_ns` (decimal string), `unix_ns_bigint` |
| Format | `stamp($p)`, `date`, `restricted($p)`, `url($p)`, `short($p)`, `time($p)`, `clock($p)`, `mjd($p)` |
| Arithmetic | `plus_ns`, `plus_days`, `plus_weeks`, `plus_years($n, overflow => 'clamp'\|'error')`, `diff_ns`, `<=>`, `==` |
| Durations | `format_duration($ns, 'd'\|'md'\|'ud', $p)`, `parse_duration('62.5md')` → signed nanoseconds (14+ fraction digits of a day are lossless) |
| Spoken English | `Time::EarthMetric::spoken(534)` or `$t->spoken` → `five thirty-four E M T` |
| Year table | `year_start($week_year)`, `year_length`, `is_long_year` |

Fractions are truncated, never rounded, and no floating point is used. `parse` returns the earliest
nanosecond inside the interval a string names, so `parse($t->stamp($p))->stamp($p)` never changes and
`parse($t->stamp(14)) == $t` exactly: write 14 or more digits (18 at most) when a stamp must be lossless.
An instant is held as two 64-bit integers (Unix day, nanoseconds of day); `Math::BigInt` is loaded only
when a nanosecond count does not fit in 64 bits or a parsed fraction has 12 or more digits. Week-years are limited to ±999 999 999.

## Adapters

| Type | Module | To EMT | From EMT | Resolution |
|---|---|---|---|---|
| `DateTime` | `Time::EarthMetric::DateTime` | `emt_from_datetime($dt)` | `emt_to_datetime($emt)` (UTC) | exact nanoseconds; floating DateTimes refused |
| `Time::Piece` | `Time::EarthMetric::TimePiece` | `emt_from_time_piece($tp)` | `emt_to_time_piece($emt)` (UTC) | whole seconds, floored |
| epoch seconds / ms / ns | core | `from_epoch`, `from_epoch_ms`, `from_unix_ns` | `epoch`, `epoch_ms`, `unix_ns` | exact |

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. `Email::Valid->address('2026@346.534')` **accepts it**
(its default checks syntax only); with `-tldcheck => 1` it is rejected. Call
`Time::EarthMetric::looks_like_stamp($string)` before handing a string to an e-mail validator or
linkifier, never put a stamp straight after `//` in a URL (use `$t->url`, which writes `%40`), and
where `@` is forbidden use `$t->restricted` and nothing else. Keep machine logs on ISO 8601 UTC and
carry the stamp as an extra field.

See `STATUS.md` for exactly what has been tested.
