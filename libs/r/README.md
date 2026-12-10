# earthmetrictime — Earth Metric Time for R

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package gives R
a vectorised `emt` class with `POSIXct` and `Date` adapters and formats and strictly parses every
written form of the [specification](../../SPEC.md), in base R with no compiled code.

## Install

```r
# not on CRAN; from a checkout of the repository:
install.packages("libs/r", repos = NULL, type = "source")
```

Suggested packages: `bit64` (to pass nanoseconds as `integer64`) and `jsonlite` (tests only).

## Example

```r
library(earthmetrictime)
x <- as_emt(Sys.time())                       # or emt_now(), or emt_parse("2026@346.534")
x                                             # <emt[1]>  2026@346.53400
emt_stamp(x, 3); emt_time(x); emt_spoken(x)   # "2026@346.534" "534emt" "five thirty-four E M T"
emt_week_year(x); emt_day(x); emt_weekday(x)  # 2026 346 3   (weekday 0 = Monday)
as.POSIXct(emt_parse(c("2026@346.534", "mjd61384.534", "2026emt346")))
```

Everything is vectorised: all functions take and return vectors, an `emt` vector subsets, sorts,
compares and sits in a data-frame column, and `NA` is carried through.

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this package — use `emt_week_year()`, and convert to and from other calendars through the
instant (`as_emt()`, `as.POSIXct()`), never by copying the year number. Days, weeks, weekdays (0 =
Monday) and quarters all count from 0.

## Adapters

| R type | From EMT | To EMT | Exactness |
|---|---|---|---|
| `POSIXct` / `POSIXlt` | `as.POSIXct(x)` | `as_emt(ct)`, `emt_now()` | A `POSIXct` is a double of seconds. To EMT reads it to the **nearest microsecond**; from EMT gives the nearest double. Time zones are irrelevant. |
| `Date` | `as.Date(x)` (the UTC day) | `as_emt(d)` (start of that day) | exact |
| `character` Unix nanoseconds | `emt_unix_ns(x)` | `emt_from_unix_ns("1796906937600000000")` | exact, any size |
| `bit64::integer64` Unix nanoseconds | `bit64::as.integer64(emt_unix_ns(x))` | `emt_from_unix_ns(i64)` | exact within int64 (1677–2262) |
| `numeric` Unix nanoseconds | — | `emt_from_unix_ns(n)` | accepted only up to 2^53 (an error beyond, never a rounded value) |
| `character` stamps | `emt_stamp()`, `format()`, `as.character()`, … | `emt_parse()`, `as_emt()` | 18-digit stamps round-trip exactly |
| durations | `emt_format_duration(ns, "md", 1)` | `emt_parse_duration("62.5md")` | nanoseconds as exact character strings by default; `as = "numeric"` or `"integer64"` on request |
| data frames, `sort`, `order`, `==`, `<` | yes | — | comparison is exact to the nanosecond |

## Resolution: what is guaranteed

R has no 64-bit integer, and a double is exact only up to 2^53 — which nanoseconds since 1970 pass
after 104 days. So an `emt` vector does **not** store nanoseconds since the epoch: it stores the Unix
day number and the nanoseconds within that day, two whole doubles that are always far below 2^53.
That gives **exact one-nanosecond resolution over the whole range** (week-years −999,999,999 to
999,999,999) in base R. Whole-epoch nanosecond counts are exchanged only as character strings or
`integer64`. There is no rounding anywhere: fractions are truncated on output, and no function
returns a floating-point day count.

The one place precision is limited is `POSIXct` itself (about a microsecond now, coarser far from
1970); that is a property of the type, stated in `?as_emt`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and e-mail patterns match it. Check `emt_is_stamp(s)`
before classifying text as an address, host or mention, never auto-link a stamp, and in URLs use
`emt_url(x, 3)` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@` is
forbidden use `emt_restricted(x, 3)` (`2026emt346.534`) and nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
