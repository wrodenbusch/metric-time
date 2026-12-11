# Status — libs/sql

emt-sql 0.1.0 implements specification 1.0 draft 7 in PostgreSQL, MySQL/MariaDB and SQL Server, and all
three pass the whole of `vectors/vectors.json`, including the draft-7 sections for decidays and centidays,
durations in words and moons: PostgreSQL 14, 15, 16, 17 and 18 (as a plain script and as an extension), MySQL 8.0, MariaDB
11.4 and SQL Server 2022. SQLite is a partial formatting view, not a conforming library: no parsing.
Nothing is published to any registry yet.

All tests run in throwaway containers from official images: each has a unique name, publishes no port
and is removed afterwards. Last run 2026-12-11.

## PostgreSQL (`postgres/`) — tested on 14, 15, 16, 17 and 18

Command: `postgres/test/run.sh 17 14 18 16 15`. Per version it checks that the extension script
`sql/emt--0.1.0.sql` matches what `gen-extension.sh` makes from `emt.sql`, then:

1. the plain script refuses a pre-existing schema `emt` owned by another role and leaves nothing behind;
2. the plain script installs, `test/test.sql` passes (104 checks), the script installs again over itself
   and the suite passes again;
3. a role without superuser can call `emt.stamp` and `emt.words` (the script grants `USAGE` on the schema);
4. the extension: `CREATE EXTENSION emt` in a fresh database, the full suite passes there, drop and
   re-create work, an ordinary role can call it, and a database owner without superuser can create it.

All of this passed on every version. What the suite covers:

- `instants` through the exact `*_ns` functions: **6576 of 6576 rows**, nine fields plus fourteen written
  forms each; `make_ns` inverse; the parse/format interval property. None skipped.
- `instants` through `timestamptz`: **6572 rows**; the other **4 lie before 4713 BC**, outside the type, and
  are asserted to raise. The 9-digit stamp and `ns_of_day` are compared exactly on the **2769** whole-microsecond
  rows. PostgreSQL's own `extract(isoyear/week/isodow)` agrees on all 6401 AD rows.
- `roundtrip` **407 × 3 precisions (1221)** at nanosecond resolution, and through `timestamptz` against an
  expected microsecond derived from the written digits; `parse(format(t, 14 and 18)) = t` on all 6576.
- Draft 6: `words` **377 rows** — the six labels, all six styles written exactly (also through `words_ns`,
  `timestamptz` and the label accessors), `parse_words` reading the day, quarter, season, year and week forms
  back (**1885**), "Autumn" read as "Fall" on all **93** Q4 rows; `words_bad` **17** rejected (by
  `parse_words` and `is_valid_words`); `recur_quarter` **60**; `recur_year` **25**; `next_quarterly` **60**
  (also all 60 through `timestamptz`).
- Draft 7: `units` **5**; `duration_units` **52 rows × 6 forms (312)**, formatted and parsed, also through
  `interval`; `duration_words` **50 rows × 14 forms (700)**, each also read back (700); `duration_words_ok`
  **19**; `duration_words_bad` **24** rejected; `moons` **377** (labels, the moon words form, read back, also
  through `timestamptz`); `moons_bad` **14** rejected; the changed `duration_ok` **27** and `duration_bad` **26**.
- `parse_ok` 29, `parse_bad` 41, `parse_url_ok` 3, `time_ok` 9, `time_bad` 17, `years` 863, `plus_years` 9,
  `durations` 9, `duration_roundtrip` 200 × 5 forms (also as `interval`),
  `spoken` 1000.
- Regression tests for the pre-release review: formatting an instant beyond week-year ±999 999 999 raises a
  clean `emt:` error (before, `stamp_ns(5e25, 3)` returned a stamp the parser rejected and `1e30` failed
  with `integer out of range`); the schema-ownership refusal; non-superuser access.
- Microsecond exactness of `to_timestamptz`/`unix_ns` (200 000 scattered instants, every microsecond of one
  second, the top of the type, a BC date); generated columns, expression indexes (the planner is shown to use
  one), a CHECK constraint; identical results under other `TimeZone`, `DateStyle` and an empty `search_path`;
  every function except `emt.now()` is IMMUTABLE, STRICT and PARALLEL SAFE, and none is called `year`.

Not verified: PostgreSQL 13 or older; `make install` through PGXS (the test copies the control file and the
generated script into the server's extension directory, because the official images have no server
development files); execution inside a parallel worker; managed services. Performance was measured by
the reviewer at about 27–40 µs per call (PL/pgSQL, not tuned); the README says so.

## MySQL and MariaDB (`mysql/emt.sql`) — tested on MySQL 8.0.46 and MariaDB 11.4.14

Command: `mysql/test/run.sh` (the `mysql:8.0` and `mariadb:11.4` images in turn). The same script and test
file run on both servers: 83 checks each, all pass. The script is installed twice (idempotent), and a second
database is installed under `sql_mode = 'NO_BACKSLASH_ESCAPES,ANSI_QUOTES'` by a throwaway account that is
then dropped; the whole suite runs again there, and an EXECUTE-only caller still gets correct answers.

- `instants` **6576 of 6576** on nine fields and fourteen forms; `DATETIME(6)` adapters on the **6081 rows**
  inside 1000-01-01…9999-12-31 (the other 495 are outside MySQL's `DATETIME` range), cross-checked against
  `YEARWEEK(utc, 3)`/`WEEKDAY`, unchanged under session `time_zone = '+13:00'`.
- Draft 6: `words` **377** (labels, six styles, five forms read back), Autumn on **93** Q4 rows, `words_bad`
  **17**, `recur_quarter` **60**, `recur_year` **25**, `next_quarterly` **60**.
- Draft 7: `units` **5** (through `emt_unit_ns`, by name and by symbol); `duration_units` **52 × 6 (312)**;
  `duration_words` **50 × 14 (700)** written and all read back; `duration_words_ok` **19**;
  `duration_words_bad` **24** rejected; `moons` **377**; `moons_bad` **14** rejected; `duration_ok` **27**,
  `duration_bad` **26**.
- `roundtrip` 407 × 3; `emt_parse_utc` on the 957 roundtrip cases inside the `DATETIME` range with
  `unix_ns >= 0`; `parse_ok` 29, `parse_bad` 41, `parse_url_ok` 3, `time_ok` 9, `time_bad` 17, `years` 863,
  `plus_years` 9, `durations` 9, `duration_roundtrip` 200 × 5, `spoken` 1000; a trigger-maintained indexed column.
- Review regressions: every routine is `SQL SECURITY INVOKER` and was created under the script's own
  `sql_mode` (catalogue checks); a NULL precision gives NULL; instants beyond week-year ±999 999 999 raise.

Limits: stored functions cannot be used in MySQL generated columns or functional indexes (use triggers).
Not verified: MySQL 8.4/9.x, MariaDB other than 11.4, replication with binary logging.

## SQL Server (`sqlserver/emt.sql`) — tested on 2022 (16.0.4335.5, Developer Edition, Linux container)

Command: `sqlserver/test/run.sh` (`mcr.microsoft.com/mssql/server:2022-latest`). It installs, runs 109
checks, installs again over itself and runs them again; all pass.

- `instants` through the exact `*_ns` functions: **6576 of 6576**. Through `datetimeoffset(7)`/`datetime2(7)`:
  **6209 rows**; the other **367 lie outside years 1–9999** and are asserted to give NULL from
  `try_to_datetimeoffset`; cross-checked against `DATEPART(ISO_WEEK)` and `DATEPART(weekday)`.
- Draft 6: `words` **377** (labels, six styles, five forms read back through `parse_words_ns`; 375 also through
  `datetimeoffset`, 2 are outside years 1–9999), Autumn on **93** Q4 rows, `words_bad` **17** (NULL from the
  `try_` forms, error from the strict ones), `recur_quarter` **60**, `recur_year` **25**, `next_quarterly`
  **60** (also through `datetimeoffset`).
- Draft 7: `units` **5** (`emt.unit_ns` and `emt.units()`); `duration_units` **52 × 6 (312)**;
  `duration_words` **50 × 14 (700)** written and read back; `duration_words_ok` **19**; `duration_words_bad`
  **24** rejected; `moons` **377** (375 also through `datetimeoffset`); `moons_bad` **14** rejected;
  `duration_ok` **27**, `duration_bad` **26**.
- `roundtrip` 407 × 3 at nanosecond resolution and 1164 cases through `emt.parse` at 100 ns; `parse_ok` 29,
  `parse_bad` 41, `parse_url_ok` 3, `time_ok` 9, `time_bad` 17, `years` 863, `plus_years` 9, `durations` 9,
  `duration_roundtrip` 200 × 5, `spoken` 1000.
- Review regressions: the installer's list names exactly the 119 functions it creates; a user's own function
  in schema `emt` survives two installs; install refuses, dropping nothing, while a computed column depends
  on `emt`; a low-privilege user is refused until `GRANT EXECUTE ON SCHEMA::emt`; error 245 is shown to abort
  the whole batch.
- Determinism: all 117 functions other than `emt.now` and the table function `emt.units()` are deterministic, precise and schema-bound; persisted
  computed columns, indexes on them and a CHECK constraint work; identical results under `SET DATEFIRST 3`,
  `LANGUAGE German`, `DATEFORMAT dmy`.

Limits and not verified: week-years ±999 999 999 and a 20-digit whole part for parsed durations; only SQL
Server 2022 was run (not 2016/2017/2019, Azure SQL, Windows hosts or other collations); performance not
measured (multi-statement scalar functions are not inlined).

## SQLite (`sqlite/emt.sql`) — tested on 3.45.1

Partial: a formatting view, not SPEC §5 conforming. Command: `python3 sqlite/test/test_sqlite.py` (Python's
bundled SQLite, in memory): **5297 instants rows × 23 columns** and the seven label columns (draft 6 labels and moons) on those rows,
0 mismatches; **1279 rows skipped** because their `unix_ns` does not fit a 64-bit integer. Draft 6 `words`:
**374 of 377 rows × 14 columns**, 0 mismatches; 3 skipped (week-years −1, 0 and 9999 lie outside 64-bit
nanoseconds). Draft 7 `moons`: **374 of 377 rows** (moon, day of moon, `words_moon`), 0 mismatches, the same
3 skipped; the `emt_units` table equals the `units` section. There is no parser of any kind, no duration formatting, no year arithmetic and no recurrences.

## Notes

- Licence: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`; copies inside `postgres/` for the PGXN
  archive). Every script starts with an SPDX line.
- PGXN: `postgres/META.json` is ready, but uploading needs the owner — a PGXN account and a real
  maintainer contact (marked `TODO(owner)` in `META.json`).
- SPEC §4: these databases ship no e-mail/URL/host validator, so there is no guard test to run; `is_stamp`
  is provided and the README says where the hazard lies.
- Nothing here reads or sets the system clock except `emt.now()`, which reads the transaction timestamp.
