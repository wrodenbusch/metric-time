# earthmetrictime — Earth Metric Time for R

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package gives R
a vectorised `emt` class with `POSIXct` and `Date` adapters and formats and strictly parses every
written form of the [specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md),
including dates in words ("the 11th Thursday of Q4 2026") and recurring days, in base R with no
compiled code.

## Install

The package is **not yet on CRAN**. Once it is published, this will install it:

```r
install.packages("earthmetrictime")   # after the CRAN release; does not work yet
```

Until then, from a checkout of https://github.com/wrodenbusch/metric-time:

```r
install.packages("libs/r", repos = NULL, type = "source")
```

Requires R 4.1 or later. Suggested packages: `bit64` (to pass nanoseconds as `integer64`) and
`jsonlite` (tests only).

## Example

```r
library(earthmetrictime)
x <- as_emt(Sys.time())                       # or emt_now(), or emt_parse("2026@346.534")
x                                             # <emt[1]>  2026@346.53400
emt_stamp(x, 3); emt_time(x); emt_spoken(x)   # "2026@346.534" "534emt" "five thirty-four E M T"
emt_words(x); emt_words(x, "display")        # "the 11th Thursday of Q4 2026" "Thursday · week 50 · Q4"
emt_parse_words("the 1st Thursday of Spring 2026")   # 2026@094
emt_nth_weekday_of_quarter(2026, 1:4, 3, 1)   # 14 105 196 287: every third Monday of the quarter
emt_words(x, "moon"); emt_moon(x)            # "moon 13, day 11, 2026" 13
emt_parse_duration("2cd"); emt_duration_words(30 * 60e9)   # "1728000000000" (ns)  "2 centi"
as.POSIXct(emt_parse(c("2026@346.534", "mjd61384.534", "2026emt346")))
```

## Weeks, quarters and dates in words

Day numbers count from 0 (they measure days elapsed). Weeks, weekdays and quarters are labels and,
for display, count from 1: `emt_iso_week()` (1–53, the ISO week), `emt_iso_weekday()` (1 = Monday),
`emt_quarter_number()` (1–4), `emt_week_of_quarter()` (1–13) and `emt_weekday_name()`. The leap week
(days 364–370 of a long year) has no quarter: those two are `NA` there and `emt_leap_week()` is
`TRUE`. The 0-based `emt_week()`, `emt_weekday()` and `emt_quarter()` remain for arithmetic.

| `emt_words(x, style)` for 2026@346 | |
|---|---|
| `"quarter"` (default) | the 11th Thursday of Q4 2026 |
| `"season"` | the 11th Thursday of Fall 2026 |
| `"year"` | the 50th Thursday of 2026 |
| `"week"` | Thursday of week 50, 2026 |
| `"day"` | 2026 day 346 |
| `"moon"` | moon 13, day 11, 2026 |
| `"display"` | Thursday · week 50 · Q4 |

Moons are an optional month-sized label: 13 moons of four weeks, `emt_moon()` (1–13) and
`emt_day_of_moon()` (1–28), each moon beginning on a Monday; the leap week belongs to no moon.

In the leap week the quarter, season and moon styles say `leap Thursday 2026`. `emt_parse_words()` reads
these forms back strictly (exact casing and spacing, correct ordinal suffix, "Autumn" as well as
"Fall"). Seasons are names for quarters, not astronomical seasons; use Q1–Q4 in software.
`emt_nth_weekday_of_quarter()`, `emt_nth_weekday_of_year()` and `emt_next_quarterly()` compute
recurring days such as "the last Friday of every quarter" (`n = -1`).

Everything is vectorised: all functions take and return vectors, an `emt` vector subsets, sorts,
compares and sits in a data-frame column, and `NA` is carried through.

## Units of duration

A day divides decimally: `EMT_DECIDAY` (`dd`, 2 h 24 min, everyday name "deci"), `EMT_CENTIDAY`
(`cd`, 14 min 24 s, "centi"), `EMT_MILLIDAY` (`md`, 86.4 s, "milli") and `EMT_MICRODAY` (`ud`,
0.0864 s, "micro"), alongside `EMT_DAY`. The constants are whole nanoseconds, exact as doubles;
`emt_units()` lists them. A clock reading `.534` is 5 deci, 3 centi, 4 milli.

```r
emt_format_duration(30 * 60e9, "cd", 2)                # "2.08cd"   (30 minutes)
emt_parse_duration(c("2cd", "1dd"))                    # nanoseconds, as exact strings
emt_duration_words(30 * 60e9)                          # "2 centi"
emt_duration_words(30 * 60e9, style = "formal")        # "2 centidays"
emt_parse_duration_words(c("2 centi", "0.5 days"))
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this package — use `emt_week_year()`, and convert to and from other calendars through the
instant (`as_emt()`, `as.POSIXct()`), never by copying the year number.

## Adapters

| R type | From EMT | To EMT | Exactness |
|---|---|---|---|
| `POSIXct` / `POSIXlt` | `as.POSIXct(x)` | `as_emt(ct)`, `emt_now()` | A `POSIXct` is a double of seconds. To EMT reads it to the **nearest microsecond**; from EMT gives the nearest double. Time zones are irrelevant. |
| `Date` | `as.Date(x)` (the UTC day) | `as_emt(d)` (start of that day) | exact |
| `character` Unix nanoseconds | `emt_unix_ns(x)` | `emt_from_unix_ns("1796906937600000000")` | exact, any size |
| `bit64::integer64` Unix nanoseconds | `bit64::as.integer64(emt_unix_ns(x))` | `emt_from_unix_ns(i64)` | exact within int64 (1677–2262) |
| `numeric` Unix nanoseconds | — | `emt_from_unix_ns(n)` | accepted only up to 2^53 (an error beyond, never a rounded value) |
| `character` stamps | `emt_stamp()`, `format()`, `as.character()`, … | `emt_parse()`, `as_emt()` | 18-digit stamps round-trip exactly |
| durations | `emt_format_duration(ns, "cd", 1)`, `emt_duration_words(ns)` | `emt_parse_duration("2cd")`, `emt_parse_duration_words("2 centi")` | nanoseconds as exact character strings by default; `as = "numeric"` or `"integer64"` on request |
| data frames, `sort`, `order`, `min`/`max`/`range`, `==`, `<`, `match`, `unique`, `duplicated` | yes | — | exact to the nanosecond |

## Resolution: what is guaranteed

R has no 64-bit integer, and a double is exact only up to 2^53 — which nanoseconds since 1970 pass
after 104 days. So an `emt` vector does **not** store nanoseconds since the epoch: it stores the Unix
day number and the nanoseconds within that day, two whole doubles that are always far below 2^53.
That gives **exact one-nanosecond resolution over the whole range** (week-years −999,999,999 to
999,999,999) in base R. Whole-epoch nanosecond counts are exchanged only as character strings or
`integer64`. There is no rounding anywhere: fractions are truncated on output, and no function
returns a floating-point day count.

**Saving.** `print()`, `format()` and `as.character()` write the 5-digit display form (a 0.864-second
interval), and `write.csv()`, `paste()` and `factor()` go through `as.character()`. To save instants
without loss, write `emt_stamp(x, 18)` or `emt_unix_ns(x)`. Comparison, `match()`, `%in%`, `unique()`
and `duplicated()` always use the exact instant.

The one place precision is limited is `POSIXct` itself (about a microsecond now, coarser far from
1970); that is a property of the type, stated in `?as_emt`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and e-mail patterns match it. Check `emt_is_stamp(s)`
before classifying text as an address, host or mention, never auto-link a stamp, and in URLs use
`emt_url(x, 3)` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@` is
forbidden use `emt_restricted(x, 3)` (`2026emt346.534`) and nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
