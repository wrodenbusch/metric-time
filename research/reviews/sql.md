# Pre-release review: `libs/sql` (PostgreSQL, MySQL/MariaDB, SQL Server, SQLite)

**Verdict: READY AFTER FIXES** — the arithmetic is right and well tested on every engine, but the
PGXN package does not exist yet, two documents contradict the licence that is now in place, and
three engine-specific defects (MySQL install mode, PostgreSQL range check, SQL Server installer)
should be fixed before anyone else installs this.

Reviewed 2026-12-10 against SPEC.md 1.0 draft 5, `reference/emt_ref.py` and `vectors/vectors.json`,
at commit `22954d9`. Read-only; tests and probes run in throwaway containers (unique names, no
published ports, removed afterwards).

## What I ran

TEST_RESULTS_PLACEHOLDER

Probes of my own (PostgreSQL 17, MySQL 8.0, throwaway containers):

- README PostgreSQL examples: `emt.parse('2026@346.534')` → `2026-12-10 12:48:57.6+00` (in a UTC session),
  `emt.date('2027-01-01 00:00+00')` → `2026@368`. Correct.
- NULL and `'infinity'` give NULL; `E'2026@346.534\n'` and full-width digits are rejected; `-0d` parses to 0.
- 100 000 rows: `emt.stamp(ts,5)` 4.0 s, `emt.week_year(ts)` 2.7 s, `to_char(ts,'IYYY-IDDD')` 0.04 s.
- Findings marked "confirmed" below were reproduced.

## Correctness against SPEC / reference

Checked line by line and found correct in all four engines: floor division and modulo (`_fdiv`, `_fmod`,
`_nfdiv`; SQLite's `((x % n) + n) % n`), week-year as the civil year of the week's Thursday, `year_start`
as the Monday of the week holding 4 January, `week = day/7`, `quarter = day/91` (4 = leap week), fractions
by integer truncation (never rounding, never floats), MJD truncated toward minus infinity (including the
negative-MJD branch of the SQLite view), the earliest-instant parse rule (`_earliest` is a transcription
of the reference, and the native-type parsers apply it at microsecond / 100 ns resolution rather than
flooring the nanosecond answer), strict regexes identical to the reference (`\z`/`$` anchoring, ASCII
`[0-9]`, `MJD ?`, ` EMT`, no `-0000`, no leading zeros), duration magnitude rule and `ud` on output,
`week_year` naming (no function or column is called `year`; the PostgreSQL test asserts this). All four
test suites load the full `vectors.json` and assert the count of every section (6576 instants etc.),
so a truncated or stale vectors file fails loudly. Skips are explicit and counted (PostgreSQL
`timestamptz` 4 rows, SQL Server native 367, MySQL `DATETIME` 495, SQLite 1279).

Range limits are a deliberate, documented divergence from the reference (which has none): week-years
±999 999 999, MJD whole part 12 digits, SQL Server duration whole part 20 digits. Acceptable for 0.1,
but see should-fix 4: PostgreSQL does not enforce its own limit on the formatting side.

## Blockers

1. **There is no PostgreSQL extension to publish.** `libs/sql/postgres/` holds a plain `psql` script.
   PGXN (and `CREATE EXTENSION`) need `META.json`, `emt.control`, a PGXS `Makefile` and a versioned
   `emt--0.1.sql`. The current script also cannot be used as an extension script as is:
   `postgres/emt.sql:20` `BEGIN;`, `:22` `CREATE SCHEMA IF NOT EXISTS emt;`, `:670` `COMMIT;` and the
   `DROP FUNCTION IF EXISTS emt._frac_to_ns / _try_parse_ns` lines (`:25-26`, leftovers "of earlier
   versions of this script" that print NOTICEs on every fresh install) are all wrong inside an extension.
   **Fix:** add `emt.control` (`default_version = '0.1'`, `schema = emt`, `relocatable = false`,
   `superuser = false`, `trusted = true` if wanted), generate `sql/emt--0.1.sql` from `emt.sql` without
   the transaction/schema/legacy-drop lines, a three-line PGXS `Makefile`, and `META.json`
   (`"license": ["mit", "apache_2_0"]`, `provides.emt.version = "0.1.0"`). Keep the plain script as the
   "downloadable" form. Test `CREATE EXTENSION emt` in the throwaway container in `run.sh`. If PGXN is
   not part of 0.1, demote this to should-fix and drop the PGXN claim from the release notes.

2. **The documents contradict the licence.** `STATUS.md:107` "No licence file: the owner has not chosen
   a licence." while `LICENSE-MIT` and `LICENSE-APACHE` are present (commit `da6d34c`). The README has no
   licence section; no `.sql` file carries an SPDX line, and the scripts are the thing people download
   alone. **Fix:** delete the STATUS line; add "Licensed under MIT OR Apache-2.0" to the README; add
   `-- SPDX-License-Identifier: MIT OR Apache-2.0` to the top of each of the four `emt.sql` files.

## Should-fix

1. **MySQL: every parser silently returns "invalid" if installed under `NO_BACKSLASH_ESCAPES`** (confirmed).
   Stored routines capture the installing session's `sql_mode`; the patterns at `mysql/emt.sql:303,321,369,376,394,399`
   are written `'\\.'` and `'\\z'`, which under that mode become a literal backslash. Installed that way,
   `emt_is_valid('2026@346.534')` returns 0 and `emt_try_parse` NULL, so a CHECK constraint rejects every
   stamp. **Fix:** at the top of the script `SET @emt_old_mode = @@sql_mode; SET SESSION sql_mode =
   'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION';` and restore it at the end; or write `[.]` instead of
   `\\.` and avoid `\z` (e.g. check `CHAR_LENGTH` separately). Add a test that installs under
   `NO_BACKSLASH_ESCAPES,ANSI_QUOTES`.

2. **MySQL: functions are `SQL SECURITY DEFINER` with the installer as definer** (confirmed: `DEFINER
   root@%`). They read no data, so no escalation, but if the installing account is later dropped or
   renamed every `emt_*` call fails with "The user specified as a definer does not exist", including
   inside the triggers the README recommends. **Fix:** add `SQL SECURITY INVOKER` to every
   `CREATE FUNCTION` in `mysql/emt.sql`.

3. **SQL Server installer drops every function in schema `emt`, not just its own**
   (`sqlserver/emt.sql:31-54`). Anyone with an existing `emt` schema (a plausible name for an "emissions",
   "EMT staff" etc. schema) loses their functions on install. **Fix:** drop only names in a fixed list
   (the 82 this script creates), or refuse to run when the schema contains objects not in that list.

4. **PostgreSQL formats instants outside its own range, producing stamps it then rejects** (confirmed).
   `emt._split` (`postgres/emt.sql:75`) allows `|unix_ns| < 1e32`, but the documented limit is ±999 999 999
   week-years (~3.16e25 ns). `emt.stamp_ns(5e25, 3)` returns `1584438895@121.703`, which `emt.parse_ns`
   rejects and `emt.year_start` refuses; `emt.stamp_ns(1e30, 3)` fails with a bare `integer out of range`
   from `fields_ns`. That breaks "parse accepts what format produces" at the edge. **Fix:** in `_split`
   use the same bound SQL Server uses (`abs(unix_ns) >= 31600000000000000000000000`, `sqlserver/emt.sql:112`)
   or call `emt._check_year(wy)` in `fields_ns` before the integer assignment.

5. **Permissions to call the functions are not granted or documented.** PostgreSQL `CREATE SCHEMA` grants
   no `USAGE` to `PUBLIC`, so any role other than the installer gets "permission denied for schema emt";
   SQL Server likewise needs `GRANT EXECUTE ON SCHEMA::emt`; MySQL needs `EXECUTE` on the database.
   **Fix:** `GRANT USAGE ON SCHEMA emt TO PUBLIC;` in the PostgreSQL script (functions already carry
   PUBLIC EXECUTE), and a "Privileges" paragraph in the README for each engine (install needs CREATE on
   the database / `CREATE FUNCTION` + `ALTER` on schema / `CREATE ROUTINE` and, with binlog,
   `log_bin_trust_function_creators`).

6. **PostgreSQL: adopting a pre-existing `emt` schema** (`postgres/emt.sql:22`, `CREATE SCHEMA IF NOT
   EXISTS`). If an unprivileged role already owns a schema called `emt`, a superuser running the
   installer puts the functions in that role's schema; the owner can then add a better-matching overload
   (e.g. `emt._nfdiv(numeric, bigint)` — the literal `86400000000000` is `bigint`) and it runs with the
   privileges of whoever calls `emt.stamp`. **Fix:** after creating, `DO $$ BEGIN IF (SELECT nspowner
   FROM pg_namespace WHERE nspname='emt') <> current_user::regrole THEN RAISE ... END IF; END $$;`
   (the extension packaging in blocker 1 gets this check for free).

7. **Stale and incomplete text in README/STATUS.** `README.md:5` lists "PostgreSQL (complete), MySQL 8.0
   (stored functions) and SQLite" — SQL Server is missing. `STATUS.md:3` "All three were run" — there are
   four. Nothing says which version this is: no `0.1` anywhere, the schema comment says `1.0-draft5`
   (`postgres/emt.sql:670`), there is no CHANGELOG. `COMMENT ON SCHEMA` points at
   `https://earthmetrictime.com` — confirm that domain is owned and live before shipping it in a catalogue.
   **Fix:** correct both lines; add a version header ("emt-sql 0.1, implements spec 1.0 draft 5") to each
   script and a short CHANGELOG.

8. **SQLite is not a conforming library and should say so where people will see it.** SPEC §5.2-5.3
   require parsing and the `parse_*`, `time_*`, `duration*`, `plus_years`, `roundtrip` vectors; the view
   formats only (README:150 and STATUS:101 do say "no parser"). **Fix:** label it "formatting view —
   partial, not SPEC §5 conforming" in the README table row (`README.md:12`).

9. **PostgreSQL performance.** About 27-40 µs per row (PL/pgSQL, several nested calls; `emt.week_year`
   and `emt.day` each recompute everything), roughly 70-100x `to_char`. A generated column or index
   backfill on 100 M rows is about an hour. Acceptable for 0.1 if stated; STATUS says "not tuned" but the
   README advertises indexes and generated columns without the cost. **Fix (later):** rewrite
   `fields_ns`, `_civil_year`, `_year_start` as single-statement `LANGUAGE sql` functions so they inline;
   for now, one sentence in the README.

## Nits

- `mysql/emt.sql:51-56`: a NULL precision raises (`emt_check_precision`) where a NULL instant returns NULL;
  PostgreSQL and SQL Server return NULL for both (confirmed). Return NULL for consistency.
- `mysql/emt.sql:88` allows week-years up to ±1 000 000 000; PostgreSQL and SQL Server stop at
  ±999 999 999. Use the same bound.
- MySQL `DECIMAL(40,0)` parameters round a fractional argument (README warns about this for SQL Server
  only); mention it in the MySQL section too.
- `postgres/emt.sql:625` `emt.parse_duration`: `trunc(us / 3600000000)` uses rounded numeric division
  (the script's own comment at `:42` warns against this). The result stays correct because the
  remainder is added back, but the overflow check can be off by one hour at the boundary; use `div()`.
- README `emt.parse(...)` sample output `+00` assumes a UTC session; say so.
- SQL Server: verify the README's "stops the statement" — conversion error 245 normally aborts the whole
  batch outside `TRY…CATCH`; if so, say "batch".
- MySQL header says MariaDB 10.6+; only 11.4 was run. Say "tested on 11.4".
- STATUS lists PostgreSQL 15/16/18 as unverified; `run.sh 18 16 15` is a free addition before release.

## SPEC §4 guards

No engine ships an e-mail/URL/host validator, so there is nothing to misclassify a stamp; `is_stamp` is
provided in all three parsing engines and the README section "Stamps are not e-mail addresses" gives the
right advice (code formatting is a document concern, not this library's). No binary floating-point day
count is exposed anywhere (§4.5): instants are `numeric`/`DECIMAL`/`decimal(38,0)` nanoseconds or the
native timestamp type; the only `double precision` use (`postgres/emt.sql:487-488`, `:631-632`) builds
intervals from integer seconds and microseconds, which is exact.

## Security

No dynamic SQL in any library script (the only `EXEC` is the SQL Server installer's own `DROP FUNCTION`,
built with `QUOTENAME` over catalogue names), so no injection surface; user strings reach only regex
matching, `substr`/`SUBSTRING` and casts of already-validated digit runs. Everything is
`SECURITY INVOKER` except MySQL (should-fix 2). Error messages echo the input string (fine; it is the
caller's own value). Remaining issues are installer hygiene: should-fix 3, 5, 6.
