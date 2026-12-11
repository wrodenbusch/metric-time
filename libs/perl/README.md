# Time::EarthMetric — Earth Metric Time for Perl

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere on
Earth: a week-year, a day number and the fraction of the UTC day elapsed, as in `2026@346.534`.
This distribution converts between POSIX time and EMT, formats and strictly parses every written form
of the specification (including dates in words such as "the 11th Thursday of Q4 2026"), and has
adapters for `DateTime` and `Time::Piece`.

## Install

**Not yet published on CPAN.** Once it is, this will work:

    cpanm Time::EarthMetric          # or: cpan Time::EarthMetric

Until then, from this directory:

    perl Makefile.PL && make && make test && make install

It needs a perl with 64-bit integers. Its prerequisites are core modules on current perls
(`Math::BigInt` 1.999717 or later and, for the tests, `JSON::PP`; very old perls may need these from
CPAN). `DateTime` is optional (used only by `Time::EarthMetric::DateTime`).

## Example

```perl
use Time::EarthMetric;
binmode STDOUT, ':utf8';
my $t = Time::EarthMetric->parse('2026@346.534');     # strict; dies on anything else (or ->now, ->from_epoch)
print $t->stamp(3), "  ", $t->time, "\n";             # 2026@346.534  534emt
print $t->words('display'), "\n";                     # Thursday · week 50 · Q4
print $t->words, "\n";                                # the 11th Thursday of Q4 2026
print $t->words('moon'), "\n";                        # moon 13, day 11, 2026   ($t->moon is 13)

use Time::EarthMetric qw(parse_duration duration_words :units);
print parse_duration('2cd') == 2 * CENTIDAY ? "yes\n" : "no\n";       # yes: 2 centidays = 28 min 48 s
print duration_words(30 * 60 * 1_000_000_000), "\n";  # 2 centi        (30 minutes, truncated)
print duration_words(30 * 60 * 1_000_000_000, 'auto', 'formal'), "\n";   # 2 centidays
```

## `week_year`, never `year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few
days around most New Years: 1 January 2027 is `2026@368`. There is deliberately **no `year`
method**. Convert to and from other calendars through the instant, never by copying the year number.
The day number counts from 0. Weeks, weekdays and quarters have two forms: 0-based fields for
arithmetic (`week`, `weekday`, `quarter`) and 1-based labels for display (`iso_week` 1–53,
`iso_weekday` 1 = Monday, `quarter_number` 1–4, `week_of_quarter` 1–13; the leap week, days 364–370,
has no quarter number). Show people the labels: "week 50 · Q4". Optional four-week moons
(`moon` 1–13, `day_of_moon` 1–28, none in the leap week) are another display label: "moon 13, day 11, 2026".

## What is in it

| Need | Call |
|---|---|
| From POSIX time | `from_epoch($s, $ns)`, `from_epoch_ms($ms)`, `from_unix_ns($int_or_string_or_bigint)`, `now` |
| From fields | `from_fields($week_year, $day, $ns_of_day)`, `from_unix_day`, `from_mjd_day` |
| Parse | `parse` (stamp, restricted form, `mjd…`), `parse_url` (`%40`), `parse_time` (`534emt` → ns of day) |
| Fields | `week_year day ns_of_day weekday week quarter leap_week long_year mjd_day unix_day` (0-based) |
| Display labels | `iso_week iso_weekday quarter_number week_of_quarter weekday_name moon day_of_moon`, `labels` (hash ref) |
| Dates in words | `words($style)` with `day`, `quarter`, `season`, `year`, `week`, `moon`, `display`; `parse_words($s)` → `($week_year, $day)`; `from_words($s)` |
| Recurrences | `nth_weekday_of_quarter($wy, $q, $n, $iso_wd)`, `nth_weekday_of_year($wy, $n, $iso_wd)` → day number; `$t->next_quarterly($n, $iso_wd)` |
| Back to POSIX | `epoch` + `nanosecond`, `epoch_ms` (a `Math::BigInt` beyond 64 bits), `unix_ns` (decimal string), `unix_ns_bigint` |
| Format | `stamp($p)`, `date`, `restricted($p)`, `url($p)`, `short($p)`, `time($p)`, `clock($p)`, `mjd($p)` |
| Arithmetic | `plus_ns`, `plus_days`, `plus_weeks`, `plus_years($n, overflow => 'clamp'\|'error')`, `diff_ns`, `<=>`, `==` (`eq` compares the stamp strings) |
| Durations | `format_duration($ns, 'd'\|'dd'\|'cd'\|'md'\|'ud', $p)`, `parse_duration('2cd')` → signed nanoseconds (14+ fraction digits of a day are lossless) |
| Durations in words | `duration_words($ns, 'auto', 'short'\|'formal', $p)` → `2 centi` / `2 centidays`; `parse_duration_words('1.5 deci')` |
| Unit constants | `DAY DECIDAY CENTIDAY MILLIDAY MICRODAY` (integer nanoseconds), `UNITS`; all with `:units` |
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

## Licence

MIT OR Apache-2.0, at your option: `LICENSE-MIT`, `LICENSE-APACHE`. Source and issues:
https://github.com/wrodenbusch/metric-time.
