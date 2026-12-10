# EarthMetricTime.jl — Earth Metric Time for Julia

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package
provides `EMTInstant`, an `isbits` nanosecond-resolution instant with `Dates` adapters, and formats
and strictly parses every written form of the [specification](../../SPEC.md). Its only dependency is
the `Dates` standard library.

## Install

```julia
using Pkg
Pkg.develop(path="libs/julia")      # not registered; from a checkout of the repository
```

Requires Julia 1.9 or later.

## Example

```julia
using EarthMetricTime, Dates

t = parse(EMTInstant, "2026@346.534")        # strict; throws EMTFormatError
println(t, "  ", stamp(t, 3), "  ", timeofday(t))   # 2026@346.53400  2026@346.534  534emt
(t.week_year, t.day, t.weekday)              # (2026, 346, 3)     weekday 0 = Monday
DateTime(t)                                  # 2026-12-10T12:48:57.600
EMTInstant(now(UTC)), emtnow()               # from Dates, or straight from the system clock
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `year`
property (asking for `t.year` is an error that says so) — use `t.week_year`, and convert to and from
other calendars through the instant (`DateTime(t)`, `EMTInstant(dt)`), never by copying the year
number. Days, weeks, weekdays (0 = Monday, unlike `Dates.dayofweek`) and quarters all count from 0.

## Adapters

| Julia type | From EMT | To EMT | Notes |
|---|---|---|---|
| `Dates.DateTime` | `DateTime(t)` | `EMTInstant(dt)` | To EMT is exact; from EMT floors to DateTime's millisecond. A `DateTime` is taken as UTC, as `Dates` does. |
| `Dates.Date` | `Date(t)` (the UTC day) | `EMTInstant(d)` (start of that day) | exact |
| `TimesDates.TimeDate` | `TimeDate(t)` | `EMTInstant(td)` | exact to the nanosecond; a package extension, loaded when TimesDates is. |
| `Dates.Period` (`Day`, `Hour`, `Millisecond`, `Nanosecond`, …) | `t - u` → `Nanosecond` | `t + p`, `t - p` | `nsbetween(t, u)` gives an `Int128` when the difference exceeds 292 years. |
| `Int128` Unix nanoseconds | `t.unix_ns` | `EMTInstant(unix_ns=n)` | the representation itself |
| `String` | `string(t)`, `stamp`, `datestamp`, `restricted`, `urlstamp`, `shortstamp`, `timeofday`, `clockface`, `mjd`, `spoken` | `parse(EMTInstant, s)`, `tryparse`, `parseurl`, `parsetime` | fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly |
| durations as text | `formatduration(ns; unit=:md, precision=1)` | `parseduration("62.5md")` → `Int128` ns | also accepts a `Dates.Period` |
| `isless`, `==`, `hash`, broadcasting | yes | — | sorts, works in `Set`/`Dict`, `stamp.(ts, 3)` |

## Representation and range

`EMTInstant` wraps one `Int128` of nanoseconds since the Unix epoch, so it is `isbits`, compares and
hashes trivially, and is exact over week-years −999,999,999 to 999,999,999. `Int64` nanoseconds would
only reach from 1677 to 2262. There is no floating point in the package; fractions are truncated,
never rounded.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host` and e-mail patterns match it. Check `isstamp(s)` before
classifying text as an address, host or mention, never auto-link a stamp, and in URLs use
`urlstamp(t, 3)` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@` is
forbidden use `restricted(t, 3)` (`2026emt346.534`) and nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
