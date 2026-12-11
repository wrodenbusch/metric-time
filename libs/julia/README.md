# EarthMetricTime.jl — Earth Metric Time for Julia

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package
provides `EMTInstant`, an `isbits` nanosecond-resolution instant with `Dates` adapters, and formats
and strictly parses every written form of the [specification](../../SPEC.md). Its only dependency is
the `Dates` standard library.

## Install

The package is **not yet registered** in Julia's General registry. Today, from a checkout of
[the repository](https://github.com/wrodenbusch/metric-time):

```julia
using Pkg
Pkg.develop(path="libs/julia")
```

Once it is registered, this will work:

```julia
using Pkg
Pkg.add("EarthMetricTime")          # not yet: works only after registration
```

Requires Julia 1.9 or later (tested on 1.9, 1.10 and 1.13).

## Example

```julia
using EarthMetricTime, Dates

t = parse(EMTInstant, "2026@346.534")        # strict; throws EMTFormatError
println(t, "  ", stamp(t, 3), "  ", timeofday(t))   # 2026@346.53400  2026@346.534  534emt
(t.week_year, t.day, t.weekday)              # (2026, 346, 3)     weekday 0 = Monday
DateTime(t)                                  # 2026-12-10T12:48:57.600
words(t), words(t; style=:display)          # "the 11th Thursday of Q4 2026", "Thursday · week 50 · Q4"
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `year`
property (asking for `t.year` is an error that says so) — use `t.week_year`, and convert to and from
other calendars through the instant (`DateTime(t)`, `EMTInstant(dt)`), never by copying the year
number.

## Weeks and quarters: labels count from 1

Day numbers count from 0, because a day number measures days elapsed. The arithmetic fields
`t.week` (0–52), `t.weekday` (0 = Monday, unlike `Dates.dayofweek`) and `t.quarter` (0–3, 4 in the
leap week) also count from 0. For anything a person reads, use the display labels, which count
from 1 like every calendar's: `t.iso_week` (1–53, the ISO week number), `t.iso_weekday`
(1 = Monday), `t.quarter_number` (1–4) and `t.week_of_quarter` (1–13) — the last two are `nothing`
in the leap week (days 364–370), which belongs to no quarter — and `t.weekday_name`.

| `words(t; style=…)` | 2026@346 |
|---|---|
| `:day` | `2026 day 346` |
| `:quarter` (default) | `the 11th Thursday of Q4 2026` |
| `:season` | `the 11th Thursday of Fall 2026` |
| `:year` | `the 50th Thursday of 2026` |
| `:week` | `Thursday of week 50, 2026` |
| `:display` | `Thursday · week 50 · Q4` |
| `:moon` | `moon 13, day 11, 2026` |

Moons are an optional month-sized label: thirteen four-week moons per week-year, each starting on a
Monday, as `t.moon` (1–13) and `t.day_of_moon` (1–28), `nothing` in the leap week. 2026@094 is
`moon 4, day 11, 2026`. Quarters stay the primary division; moons and quarters never mix in one
date. In the leap week the quarter, season and moon styles give `leap Friday 2026`. `parsewords(s)` reads every
form but `:display` back strictly (exact casing and spacing, the correct ordinal suffix, "Autumn"
accepted for "Fall") and returns `(week_year, day)`; `tryparsewords` returns `nothing` instead of
throwing.

Recurrences: `nthweekdayofquarter(week_year, quarter_number, n, iso_weekday)` and
`nthweekdayofyear(week_year, n, iso_weekday)` give a day number (`n` negative counts from the end;
every quarter is 13 weeks, so "the third Monday of the quarter" is days 14, 105, 196 and 287 in every
year), and `nextquarterly(t, n, iso_weekday)` gives the start of the next such day strictly after `t`.

## Adapters

| Julia type | From EMT | To EMT | Notes |
|---|---|---|---|
| `Dates.DateTime` | `DateTime(t)` | `EMTInstant(dt)` | To EMT is exact; from EMT floors to DateTime's millisecond. A `DateTime` is taken as UTC, as `Dates` does. |
| `Dates.Date` | `Date(t)` (the UTC day) | `EMTInstant(d)` (start of that day) | exact |
| `TimesDates.TimeDate` | `TimeDate(t)` | `EMTInstant(td)` | exact to the nanosecond; a package extension, loaded when TimesDates is. |
| `Dates.Period` (`Day`, `Hour`, `Millisecond`, `Nanosecond`, …) | `t - u` → `Nanosecond` | `t + p`, `t - p` | `nsbetween(t, u)` gives an `Int128` when the difference exceeds 292 years. |
| `Int128` Unix nanoseconds | `t.unix_ns` | `EMTInstant(unix_ns=n)` | the representation itself |
| `String` | `string(t)`, `stamp`, `datestamp`, `restricted`, `urlstamp`, `shortstamp`, `timeofday`, `clockface`, `mjd`, `spoken` | `parse(EMTInstant, s)`, `tryparse`, `parseurl`, `parsetime` | fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly |
| dates in words | `words(t; style=:quarter)`, `labels(t)` | `parsewords(s)`, `tryparsewords(s)` → `(week_year, day)` | English only; exactly the reference's wording |
| durations as text | `formatduration(ns; unit=:cd, precision=0)` (`:d`, `:dd`, `:cd`, `:md`, `:ud`) | `parseduration("2cd")` → `Int128` ns | also accepts a `Dates.Period` |
| durations in words | `durationwords(ns; unit=:auto, style=:short)` → `"2 centi"` | `parsedurationwords("2 centidays")` | English only |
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

## Units of duration

A day divides decimally, and a clock reads digit by digit: `.534` is 5 deci, 3 centi, 4 milli.
The five units are exported as `Dates.Nanosecond` constants, so they work directly with instants:

| Constant | Symbol | Formal / everyday name | Length |
|---|---|---|---|
| `DAY` | `d` | day | 24 h |
| `DECIDAY` | `dd` | deciday / deci | 2 h 24 min |
| `CENTIDAY` | `cd` | centiday / centi | 14 min 24 s |
| `MILLIDAY` | `md` | milliday / milli | 86.4 s |
| `MICRODAY` | `ud` (`µd`) | microday / micro | 0.0864 s |

```julia
t + 2CENTIDAY                                 # two centi later
formatduration(Minute(30); unit=:cd, precision=2)   # "2.08cd"
parseduration("2cd")                          # 1728000000000 (ns)
durationwords(Minute(30))                     # "2 centi"   (unit=:auto: largest unit with one whole)
durationwords(Minute(30); style=:formal)      # "2 centidays"
parsedurationwords("1 deciday")               # 8640000000000
```

The number is written exactly as `formatduration` writes it (truncated toward zero, `precision`
decimals, default 0); the singular is used only for exactly `1` or `-1` ("1 day", "1.0 days"); the
everyday names have no plural ("2 centi"). `UNITS` lists all five as `(name, symbol, size)`.

## Command line

`julia --project=libs/julia libs/julia/bin/emt.jl now -p 3` prints the current stamp;
`… emt.jl words -style display now` prints `Thursday · week 50 · Q4`-style lines, and
`-style moon` prints `moon 13, day 11, 2026`.

## Licence

MIT OR Apache-2.0, at your option: [LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE).
Website: <https://earthmetrictime.org>. Bugs: <https://github.com/wrodenbusch/metric-time/issues>.

See [STATUS.md](STATUS.md) for exactly what has been tested.
