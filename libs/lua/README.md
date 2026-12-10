# emt.lua — Earth Metric Time for Lua

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. `emt.lua` is a single
pure-Lua file with no dependencies that runs unchanged on Lua 5.1, 5.2, 5.3, 5.4 and LuaJIT, converts
POSIX time to and from EMT, and formats and strictly parses every written form of the
[specification](../../SPEC.md).

## Install

Copy `emt.lua` somewhere on your `package.path`. (A rockspec is included, but the package is not on
LuaRocks.)

## Example

```lua
local emt = require("emt")

local t = emt.parse("2026@346.534")              -- strict; returns nil, message on bad input
print(t, t:stamp(3), t:time())                   --> 2026@346.53400   2026@346.534   534emt
print(t:week_year(), t:day(), t:weekday())       --> 2026   346   3      (weekday 0 = Monday)
print(os.date("!%Y-%m-%d %H:%M:%S", (t:to_time())))   --> 2026-12-10 12:48:57
print(emt.from_time(os.time()))                  -- or emt.now()
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `year`
method — use `t:week_year()`, and convert to and from other calendars through the instant
(`emt.from_time`, `t:to_time()`), never by copying the year number. Days, weeks, weekdays (0 = Monday)
and quarters all count from 0.

## Adapters

| Lua value | From EMT | To EMT | Notes |
|---|---|---|---|
| POSIX seconds (`os.time()`) | `t:to_time()` → seconds, nanoseconds | `emt.from_time(seconds [, nanoseconds])`, `emt.now()` | Exact. Standard Lua's clock has one-second resolution; pass nanoseconds yourself if you have them. |
| `os.date` | `os.date("!…", (t:to_time()))` | — | For Gregorian display, through the instant. |
| Unix nanoseconds as a decimal string | `t:unix_ns()` | `emt.from_unix_ns("1796906937600000000")` | Exact, any size. |
| Unix nanoseconds as a number | — | `emt.from_unix_ns(n)` | Only whole numbers up to 2^53; an error beyond, never a rounded value. |
| strings | `tostring(t)`, `t:stamp(p)`, `t:date()`, `t:restricted(p)`, `t:url(p)`, `t:short(p)`, `t:time(p)`, `t:clock(p)`, `t:mjd(p)`, `t:spoken()` | `emt.parse`, `emt.parse_url`, `emt.parse_time` | Fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly. |
| durations | `emt.format_duration(ns, "md", 1)`, `a:diff_ns(b)` (string) | `emt.parse_duration("62.5md")` → string, number-or-nil | Nanoseconds as exact decimal strings; also as a number when a double can hold them. |
| `==`, `<`, `<=` | yes | — | Metamethods; exact to the nanosecond. |

## Numbers, and LuaJIT

Lua 5.1 and LuaJIT have only doubles, exact up to 2^53 — and nanoseconds since 1970 pass 2^53 after
104 days. So an instant stores a Unix day number and the nanoseconds within that day (both far below
2^53), every intermediate value stays below 2^53, and anything larger is a decimal string. The same
file therefore gives **exact nanosecond resolution on every Lua**, 64-bit integers or not, over
week-years −999,999,999 to 999,999,999. Two details that matter on 5.1/LuaJIT are handled inside:
the `%` operator is not exact for large operands there (floor division is built on `math.fmod`), and
`math.fmod` can return negative zero. The source uses no 5.3-only syntax (`//`, bit operators,
integer literals beyond 2^53).

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host` and the usual e-mail patterns match it. Check
`emt.is_stamp(s)` before classifying text as an address, host or mention, never auto-link a stamp, and
in URLs use `t:url(3)` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@`
is forbidden use `t:restricted(3)` (`2026emt346.534`) and nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
