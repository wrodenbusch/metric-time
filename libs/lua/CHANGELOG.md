# Changelog — emt.lua (Lua)

All notable changes to the Lua library. The project follows semantic versioning; before 1.0 a minor
release may change the API.

## 0.1.0 — unreleased

First release, implementing specification 1.0 draft 7 (`emt.SPEC_VERSION`).

- One pure-Lua file for Lua 5.1–5.4 and LuaJIT, exact to the nanosecond without 64-bit integers;
  whole numbers are integers on 5.3/5.4 (`346`, never `346.0`).
- Instants from and to POSIX seconds, Unix nanoseconds (a whole number up to 2^53 or a decimal string
  of any size), Unix days and EMT fields; every written form of SPEC §3 with strict parsing; spoken
  English times.
- Durations in days, decidays, centidays, millidays and microdays (`d`, `dd`, `cd`, `md`, `ud`/`µd`),
  of any size; the constants `emt.DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` and `emt.UNITS`;
  durations in words, short ("2 centi") and formal ("2 centidays"), with strict reading.
- 1-based display labels (`iso_week`, `iso_weekday`, `quarter_number`, `week_of_quarter`,
  `weekday_name`) and optional four-week moons (`moon`, `day_of_moon`); dates in words in seven styles
  (`day`, `quarter`, `season`, `year`, `week`, `moon`, `display`) with strict `parse_words`; the
  recurrences `nth_weekday_of_quarter`, `nth_weekday_of_year`, `next_quarterly`.
- Command-line tool, installed by LuaRocks as `emt-lua` (it would otherwise shadow the OS-level `emt`).
- Licensed MIT OR Apache-2.0; both licence texts install with the rock.
