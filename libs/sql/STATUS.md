# Status — libs/sql

All three were run here against the whole of `vectors/vectors.json` (specification 1.0 draft 5). Nothing is published anywhere.

## PostgreSQL (`postgres/emt.sql`) — tested on 17.12 and 14.25

Command: `postgres/test/run.sh 17 14` (official `postgres` images; a uniquely named throwaway container
per version, no published port, removed afterwards). The script installs, tests, installs again over
itself and tests again. All checks pass on both versions:

- `instants` through the exact `*_ns` functions: **6576 of 6576 rows**, nine fields plus fourteen written
  forms each; `make_ns` inverse on 6576; the parse/format interval property on 6576. None skipped.
- `instants` through `timestamptz`: **6572 rows**; the other **4 lie before 4713 BC**, outside the type, and
  are asserted to raise. Fields and every form of five digits or fewer match on all 6572 (flooring to a
  microsecond cannot cross those boundaries); the 9-digit stamp and `ns_of_day` are compared on the
  **2769** rows that are whole microseconds. PostgreSQL's own `extract(isoyear/week/isodow)` agrees on all
  6401 AD rows.
- `roundtrip` (draft 2), exact nanoseconds: all **407 rows × 3 precisions (1221)** — format, `parse_ns` of stamp, MJD,
  restricted and URL forms equal to `parsedN`, `format(parse(s)) = s`, `time18` both ways. Over all 6576 instants:
  `parse_ns(format(t, p)) = t` at 14 and 18 digits, and `format(parse(s), p) = s` at 11, 12 and 13.
- `roundtrip` through `timestamptz` (microseconds): `emt.parse` applies the same rule at microsecond resolution —
  earliest microsecond inside the written interval, else the floor of its start. All 1221 are checked against an
  expected value the test derives from the written digits (not from `parsedN` by truncation); on the 488 whose
  `parsedN` is a whole microsecond the result equals `parsedN`; in 720 the interval holds no microsecond and the
  floor applies. `emt.parse(emt.stamp(ts, 11)) = ts` on all 6572 representable instants.
- Durations (drafts 3 and 5): `duration_ok` 17 through `emt.parse_duration_ns`, `duration_bad` 20 rejected;
  `duration_roundtrip` **200 rows × 5 forms (1000)** — format, parse to `parsed_*`, `format(parse(s)) = s` — and the same
  1000 through `emt.parse_duration` (returning `interval`), which applies the rule at microsecond resolution (smallest
  microsecond magnitude inside the written interval, else truncation toward zero; expected value derived in the test
  from the digits). `spoken` (draft 4): all 1000 rows. `emt.parse_duration` (hours/minutes/seconds only) matches on 16 of the `duration_ok` rows; the
  17th, `123456789.123456789d`, exceeds an hours-only interval (2^31 hours) and is asserted to raise.
- `parse_ok` 29, `parse_bad` 41 rejected (by `parse_ns`, `parse` and `is_valid`), `parse_url_ok` 3, `time_ok` 9,
  `time_bad` 17 rejected, `years` 863, `plus_years` 9 (clamp, strict, and via `timestamptz`), `durations` 9.
- Microsecond exactness of `to_timestamptz`/`unix_ns`: 200 000 scattered instants and every microsecond of one second. The top of the type (294276-12-31 23:59:59.999999, beyond the 64-bit interval that `ts - timestamp '1970-01-01'` would need after 294247-01-10) and a BC date are asserted exactly; `unix_ns` uses date subtraction plus time of day, never a timestamp difference.
- Generated columns, two expression indexes (the planner is shown to choose one), a CHECK constraint, and
  identical results under `TimeZone=Pacific/Kiritimati`, `America/St_Johns`, `DateStyle=German` and an
  empty `search_path`. A catalogue query asserts every function except `emt.now()` is IMMUTABLE and
  PARALLEL SAFE and that no function is called `year`.

Not verified: PostgreSQL 13 or older (expected not to work: exact `extract()` arrived in 14); versions
15, 16 and 18; execution inside an actual parallel worker; managed services; performance (PL/pgSQL, not tuned).

## MySQL and MariaDB (`mysql/emt.sql`) — tested on MySQL 8.0.46 and MariaDB 11.4.14

Command: `mysql/test/run.sh` (the `mysql:8.0` and `mariadb:11.4` images in turn; a throwaway container each, no
published port). The **same script and the same test file** run on both servers and print identical results, 44
checks each. To make that possible the parsers no longer use `REGEXP_LIKE` or capture-group `REGEXP_REPLACE` (MariaDB
has neither in MySQL's form): strings are validated with `COLLATE utf8mb4_bin REGEXP` and cut up by position. All pass:
`instants` **6576 of 6576** on nine fields and fourteen forms and the interval property; `DATETIME(6)`
adapters on the **6081 rows** inside 1000-01-01…9999-12-31 (the other 495 are outside MySQL's supported
`DATETIME` range and are not tested through it), cross-checked against `YEARWEEK(utc, 3)`/`WEEKDAY`, and
unchanged under session `time_zone = '+13:00'`; `duration_ok` 17, `duration_bad` 20 and `duration_roundtrip` 200 × 5 forms (`emt_parse_duration`, exact `DECIMAL` nanoseconds; there is no MySQL-native duration type worth adapting to — `TIME` stops at 838 hours); `spoken` 1000 (`emt_spoken`); `roundtrip` **407 rows × 3 precisions** at nanosecond resolution, plus `parse(format(t, 14)) = t` on all 6576;
`emt_parse_utc` (the rule at microsecond resolution, expected value derived from the written digits) on the 957
roundtrip cases with `unix_ns >= 0` inside the `DATETIME` range — the other 264 (234 before 1970, 30 after year 9999) are not tested through `DATETIME(6)`; `parse_ok` 29, `parse_bad` 41, `parse_url_ok` 3, `time_ok` 9,
`time_bad` 17, `years` 863, `plus_years` 9, `durations` 9; 15 spot checks; a trigger-maintained indexed column.

Limits: stored functions cannot be used in MySQL generated columns or functional indexes (error 3763,
observed on MySQL; not tried on MariaDB) — use triggers, which is what the suite tests on both. Not verified: MySQL
8.4/9.x, MariaDB releases other than 11.4 (the header says 10.6+, the first with `JSON_TABLE`, which only the tests
need; nothing older than 11.4 was run), replication with binary logging.

## SQL Server (`sqlserver/emt.sql`) — tested on 2022 (16.0.4335.5, Developer Edition, Linux container)

Command: `sqlserver/test/run.sh` (official `mcr.microsoft.com/mssql/server:2022-latest` image; a uniquely named
throwaway container, no published port, removed afterwards). It installs, tests, installs again over itself
and tests again; `sqlcmd -b` aborts on the first failed assertion. All pass:

- `instants` through the exact `*_ns` functions (`decimal(38,0)`): **6576 of 6576 rows**, nine fields and fourteen
  written forms, `make_ns` inverse, `parse_ns(format(t, 14 or 18)) = t`, `format(parse(s), p) = s` at 12 and 13
  digits. None skipped.
- `instants` through `datetimeoffset(7)` and `datetime2(7)` (read as UTC): **6209 rows**; the other **367 lie outside
  years 1–9999** and are asserted to give NULL from `try_to_datetimeoffset`. The type holds 100 ns: 2675 of the rows
  are whole ticks and are compared exactly; the other 3534 are floored to the tick first, which cannot change any
  field or any written form of nine digits or fewer (10⁻⁹ day is 864 ticks), so all fourteen forms and all fields
  are compared on all 6209, with `ns_of_day` compared against the value floored to the tick. Also with other
  offsets (+05:30, −08:00, +14:00, −11:00), and cross-checked against SQL Server's own `DATEPART(ISO_WEEK)`,
  `DATEPART(weekday)` and the calendar year of the week's Thursday (there is no built-in ISO year).
- `roundtrip`: all **407 rows × 3 precisions (1221)** at nanosecond resolution. Through `emt.parse` (100 ns): the
  **1164** cases inside years 1–9999 (57 are outside) against an expected value the test derives from the written
  digits; in 87 of them the tick rule gives a different answer from truncating the nanosecond result, and on the 478
  whose `parsedN` is a whole tick the result equals `parsedN`. `emt.parse(emt.stamp(t, 12)) = t` on all 6209.
- `parse_ok` 29; `parse_bad` 41 (NULL from the `try_` forms, error 245 from `emt.parse_ns` and `emt.parse`);
  `parse_url_ok` 3; `time_ok` 9; `time_bad` 17; `years` 863; `plus_years` 9 (clamp; strict raises on the 2 clamped
  rows; 8 through `datetimeoffset`, the ninth lands in week-year 0); `durations` 9; `duration_ok` 17; `duration_bad`
  20; `duration_roundtrip` 200 × 5 forms; `spoken` 1000. 17 spot checks and 14 error paths.
- Determinism: all 81 functions other than `emt.now` report `IsDeterministic`, `IsPrecise` and `IsSchemaBound`;
  persisted computed columns over both `datetimeoffset` and `datetime2`, three indexes on them and a CHECK
  constraint work; results are identical under `SET DATEFIRST 3`, `LANGUAGE German`, `DATEFORMAT dmy`.

Limits and not verified: week-years ±999 999 999 and a 20-digit whole part for parsed durations (so that everything
stays inside `decimal(38,0)`); only SQL Server 2022 was run — 2016/2017/2019 (the script avoids newer syntax),
Azure SQL Database, Managed Instance, Windows hosts and other database collations than the image default were not;
performance was not measured (these are multi-statement scalar functions with loops, which SQL Server does not
inline — for bulk work persist the result in a computed column); there is no table-valued `fields` function.

## SQLite (`sqlite/emt.sql`) — tested on 3.45.1

Command: `python3 sqlite/test/test_sqlite.py` (Python's bundled SQLite, in memory): **5297 rows × 23 columns,
0 mismatches; 1279 rows skipped** because their `unix_ns` does not fit a 64-bit integer, which is all SQLite
has. Formatting and fields only, so the parse rules of drafts 2, 3 and 5 do not touch it, and it has no spoken form: there is **no parser of any kind, no duration formatting and no year arithmetic** for
SQLite. Older SQLite versions were not tested.

## Notes

- SPEC §4: these databases ship no e-mail/URL/host validator, so there is no guard test to run; `is_stamp`
  is provided and the README says where the hazard lies.
- No licence file: the owner has not chosen a licence.
- Nothing here reads or sets the system clock except `emt.now()`, which reads the transaction timestamp.
