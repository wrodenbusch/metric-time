# emt.lua — Earth Metric Time for Lua

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. `emt.lua` is a single
pure-Lua file with no dependencies that runs unchanged on Lua 5.1, 5.2, 5.3, 5.4 and LuaJIT, converts
POSIX time to and from EMT, and formats and strictly parses every written form of the
[specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md), including dates in
words ("the 11th Thursday of Q4 2026").

## Install

Not yet published. Once it is on LuaRocks this will work:

```sh
luarocks install earthmetrictime     # module "emt", command "emt-lua"
```

Until then, or if you prefer, copy `emt.lua` somewhere on your `package.path`; the file carries its
own licence line.

## Example

```lua
local emt = require("emt")

local t = emt.parse("2026@346.534")              -- strict; returns nil, message on bad input
print(t, t:stamp(3), t:time())                   --> 2026@346.53400   2026@346.534   534emt
print(t:week_year(), t:day(), t:weekday())       --> 2026   346   3      (weekday 0 = Monday)
print(t:words("display"), t:words())             --> Thursday · week 50 · Q4   the 11th Thursday of Q4 2026
print(os.date("!%Y-%m-%d %H:%M:%S", (t:to_time())))   --> 2026-12-10 12:48:57
print(emt.from_time(os.time()))                  -- or emt.now()
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `year`
method — use `t:week_year()`, and convert to and from other calendars through the instant
(`emt.from_time`, `t:to_time()`), never by copying the year number.

## Weeks, quarters and dates in words

Days count from 0 (`t:day()` is days elapsed in the week-year). For arithmetic, `t:week()`,
`t:weekday()` (0 = Monday) and `t:quarter()` count from 0 too. For display use the labels, which
count from 1 like every calendar's: `t:iso_week()` (1–53, the ISO week number), `t:iso_weekday()`
(1 = Monday), `t:quarter_number()` (1–4) and `t:week_of_quarter()` (1–13), plus `t:weekday_name()`.
For a month-sized unit there are optional four-week **moons**: `t:moon()` (1–13) and `t:day_of_moon()`
(1–28); every moon starts on a Monday. The leap week (days 364–370) belongs to no quarter and no moon,
so those four return `nil` there.

```lua
local t = emt.parse("2026@346")
t:words("day")       --> 2026 day 346
t:words("quarter")   --> the 11th Thursday of Q4 2026     (the default)
t:words("season")    --> the 11th Thursday of Fall 2026   (casual; Q1-Q4 = Winter, Spring, Summer, Fall)
t:words("year")      --> the 50th Thursday of 2026
t:words("week")      --> Thursday of week 50, 2026
t:words("moon")      --> moon 13, day 11, 2026
t:words("display")   --> Thursday · week 50 · Q4
emt.parse_words("the 1st Thursday of Spring 2026")   --> 2026  94   (strict: exact wording only)
emt.nth_weekday_of_quarter(2026, 4, -1, 5)           --> 361  (the last Friday of Q4)
emt.next_quarterly(t, 3, 1)                          --> the next "third Monday of the quarter"
```

`emt.words(week_year, day, style)`, `emt.labels(week_year, day)` and `emt.nth_weekday_of_year(week_year,
n, iso_weekday)` work without an instant.

## Durations

Durations use the decimal units of SPEC §3b, exposed as integer nanoseconds: `emt.DAY` (d),
`emt.DECIDAY` (dd, 2 h 24 min), `emt.CENTIDAY` (cd, 14 min 24 s), `emt.MILLIDAY` (md, 86.4 s) and
`emt.MICRODAY` (ud, 0.0864 s), also listed in `emt.UNITS`.

```lua
emt.parse_duration("2cd")                         --> "1728000000000"  1728000000000
emt.format_duration(1800000000000, "cd", 2)       --> 2.08cd           (30 minutes, truncated)
emt.duration_words(1800000000000)                 --> 2 centi          (unit "auto", style "short")
emt.duration_words(1800000000000, "cd", "formal") --> 2 centidays
emt.parse_duration_words("1 deci")                --> "8640000000000"  8640000000000
```

The everyday names deci, centi, milli and micro have no plural ("2 centi"); the formal names do
("2 centidays"), and the singular goes only with exactly 1 or -1.

## Errors

Arguments of the wrong type (a fractional number, an unknown style or precision) raise an error.
Data that is merely invalid — a string that does not parse, a day that does not exist in that
week-year, a result out of range — returns `nil` and a message, so `local t, err = emt.parse(s)`.

## Adapters

| Lua value | From EMT | To EMT | Notes |
|---|---|---|---|
| POSIX seconds (`os.time()`) | `t:to_time()` → seconds, nanoseconds | `emt.from_time(seconds [, nanoseconds])`, `emt.now()` | Exact. Standard Lua's clock has one-second resolution; pass nanoseconds yourself if you have them. |
| `os.date` | `os.date("!…", (t:to_time()))` | — | For Gregorian display, through the instant. |
| Unix nanoseconds as a decimal string | `t:unix_ns()` | `emt.from_unix_ns("1796906937600000000")` | Exact, any size. |
| Unix nanoseconds as a number | — | `emt.from_unix_ns(n)` | Only whole numbers up to 2^53; an error beyond, never a rounded value. |
| dates in words | `t:words(style)`, `emt.words(week_year, day, style)` | `emt.parse_words(s)` → week_year, day | English only; the reference's exact wording. |
| strings | `tostring(t)`, `t:stamp(p)`, `t:date()`, `t:restricted(p)`, `t:url(p)`, `t:short(p)`, `t:time(p)`, `t:clock(p)`, `t:mjd(p)`, `t:spoken()` | `emt.parse`, `emt.parse_url`, `emt.parse_time` | Fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly. |
| durations | `emt.format_duration(ns, "cd", 2)`, `emt.duration_words(ns)`, `a:diff_ns(b)` (string) | `emt.parse_duration("2cd")`, `emt.parse_duration_words("2 centi")` → string, number-or-nil | Units d, dd, cd, md, ud; nanoseconds as exact decimal strings, also as a number when a double can hold them. |
| `==`, `<`, `<=` | yes | — | Metamethods; exact to the nanosecond. |

## Numbers, and LuaJIT

Lua 5.1 and LuaJIT have only doubles, exact up to 2^53 — and nanoseconds since 1970 pass 2^53 after
104 days. So an instant stores a Unix day number and the nanoseconds within that day (both far below
2^53), every intermediate value stays below 2^53, and anything larger is a decimal string. The same
file therefore gives **exact nanosecond resolution on every Lua**, 64-bit integers or not, over
week-years −999,999,999 to 999,999,999. Two details that matter on 5.1/LuaJIT are handled inside:
the `%` operator is not exact for large operands there (floor division is built on `math.fmod`), and
`math.fmod` can return negative zero. On Lua 5.3 and 5.4 every whole number the library returns is an integer
(`346`, never `346.0`), so it prints and concatenates cleanly. The source uses no 5.3-only syntax (`//`, bit operators,
integer literals beyond 2^53).

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host` and the usual e-mail patterns match it. Check
`emt.is_stamp(s)` before classifying text as an address, host or mention, never auto-link a stamp, and
in URLs use `t:url(3)` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@`
is forbidden use `t:restricted(3)` (`2026emt346.534`) and nothing else.

## Command line

`emt-lua` (or `lua bin/emt.lua` from this directory): `emt-lua now`, `emt-lua now -form display`
(`Thursday · week 50 · Q4`), `emt-lua format -p 3 1796906937600000000`, `emt-lua parse 2026@346.534`.

## Licence

MIT OR Apache-2.0, at your option ([LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE)).
Source and issues: https://github.com/wrodenbusch/metric-time

See [STATUS.md](STATUS.md) for exactly what has been tested.
