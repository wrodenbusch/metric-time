# Status — Lua library (`libs/lua`)

Everything below was run on Linux x86-64 in a container built from the official `debian:stable-slim`
image with Debian's interpreters: **Lua 5.4.7, Lua 5.3.6, Lua 5.1.5 and LuaJIT 2.1** (there is no
official Lua image). Lua 5.2 was not installed and not run.

## Verified

| What | How | Result |
|---|---|---|
| Shared vectors, read at run time from `../../vectors/vectors.json` by a small JSON reader in `test/json_min.lua` (no converted copy is committed) | `lua test/run.lua` under each of the four interpreters | **6576 of 6576 instants pass field-for-field, 0 skipped**, on all four; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip` (SPEC draft 5), 1000 `spoken` pass. About 405,000 checks per interpreter, 0 failures. |
| Independent calendar check | same runs | ISO week-year, week and weekday agree with the C library's `os.date("!%G %V %u")` for the 5110 rows in years 1970–9000 (the range tried). |
| Properties | same runs | 20,000 random instants × random precision 0–18 × stamp, restricted and MJD: parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| Behaviour and SPEC §4 guards | same runs | arithmetic with numbers and with decimal strings beyond int64, comparison metamethods, range limits, precision limits, `emt.is_stamp` on the spec examples (and that a typical e-mail pattern does match a stamp). |
| Command-line script | `lua bin/emt.lua …`, by hand and by the cross-check | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py lua=libs/cpp/tests/drivers/lua-batch.sh` with `EMT_LUA` set to each interpreter (seed 1, 150,000 cases each; seed 2 for LuaJIT) | 246,758 answers identical to `reference/emt_ref.py` on each of the four interpreters, and 246,713 more on LuaJIT; stamps formatted by LuaJIT parse identically in Go and vice versa. |

The cross-check earned its keep here: it found that `math.fmod` returns negative zero for negative
multiples, so a weekday could print as `-0` for some instants before 1970 (the unit tests compared
numbers, where `-0 == 0`). Fixed, and now covered by a text comparison in the tests.

## Not verified

- Lua 5.2, and any Lua on Windows or macOS. Interpreters built with non-default number types
  (for example 32-bit integers or single-precision floats) will not work and were not tried.
- `luarocks make` was not run; the rockspec's source URL is a placeholder.
- `emt.now()` has one-second resolution (that is `os.time()`); it was only checked to be plausible.
- `os.date("!%G")` is not used by the library, only by the tests.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; precision to 0–18 fraction digits.
- Numbers passed as nanoseconds must be whole and no larger than 2^53; use decimal strings beyond.

## Licence

The owner has not chosen a licence. There is no LICENSE file; the rockspec's licence field says so.
