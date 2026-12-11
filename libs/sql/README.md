# Earth Metric Time for SQL databases

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of
the UTC day elapsed, as in `2026@346.534`. These scripts (emt-sql 0.1.0, specification 1.0 draft 7)
add EMT formatting, fields, strict parsing, durations (also in words), dates in words, moons and quarterly recurrences to PostgreSQL,
MySQL/MariaDB and SQL Server, and a formatting view to SQLite.

| Database | Install | What you get |
|---|---|---|
| PostgreSQL 14+ | `psql -v ON_ERROR_STOP=1 -f postgres/emt.sql`, or as an extension: `CREATE EXTENSION emt` (see below) | schema `emt`: immutable functions for `timestamptz` and for exact nanoseconds; usable in indexes, generated columns and CHECK constraints |
| MySQL 8.0, MariaDB (tested on 11.4) | `mysql --database=mydb < mysql/emt.sql` (the same file for both) | `emt_*` deterministic stored functions over `DECIMAL` nanoseconds, plus `DATETIME(6)`-as-UTC adapters |
| SQL Server 2016+ (tested on 2022) | `sqlcmd -b -I -d mydb -i sqlserver/emt.sql` | schema `emt`: deterministic, schema-bound scalar functions for `datetimeoffset`/`datetime2` and for exact nanoseconds; usable in persisted computed columns, indexes and CHECK constraints |
| SQLite 3.8.3+ | run `sqlite/emt.sql` | **formatting view — partial, not SPEC §5 conforming**: view `emt_view` over your `emt_source(id, unix_ns)` with every field, written form and date in words; no parsing, no recurrences |

Nothing is published to a package registry yet. Download the script for your database from
https://github.com/wrodenbusch/metric-time (`libs/sql/`). Website: https://earthmetrictime.org.

## PostgreSQL in five lines

```sql
SELECT emt.stamp(now(), 3);                          -- 2026@346.534
SELECT emt.time(now()), emt.mjd(now(), 3);           -- 534emt   mjd61384.534
SELECT emt.parse('2026@346.534');                    -- 2026-12-10 12:48:57.6+00 (shown in a UTC session; earliest instant in the interval)
SELECT emt.words(now()), emt.words(now(), 'display'); -- the 11th Thursday of Q4 2026   Thursday · week 50 · Q4
CREATE INDEX ON events (emt.week_year(created_at), emt.day(created_at));
```

Durations and moons:

```sql
SELECT emt.duration(interval '30 minutes', 'cd', 0);        -- 2cd
SELECT emt.duration_words(interval '30 minutes');           -- 2 centi   ('formal' style: 2 centidays)
SELECT emt.parse_duration_words_ns('1 deciday');            -- 8640000000000 (= emt.unit_ns('DECIDAY'))
SELECT emt.words(2026, 346, 'moon'), emt.moon(now());       -- moon 13, day 11, 2026   13
```

Generated column and constraint:

```sql
ALTER TABLE events ADD COLUMN stamp text GENERATED ALWAYS AS (emt.stamp(created_at, 5)) STORED;
ALTER TABLE notes  ADD CONSTRAINT label_is_emt CHECK (emt.is_valid(label));
```

### Installing as an extension

`postgres/` is also a PGXS extension (`emt.control`, `Makefile`, `sql/emt--0.1.0.sql`, `META.json`):

```sh
cd libs/sql/postgres && make install      # needs pg_config and the server development files
psql -c 'CREATE EXTENSION emt'            # creates schema emt; trusted, so a database owner may run it
```

Once the extension is published on PGXN (not yet), `pgxn install emt` will do the first step.
The plain script and the extension install the same functions; use one or the other in a database.

### `week_year`, never `year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days
around most New Years: `emt.date('2027-01-01 00:00+00')` is `2026@368`. There is deliberately no
`emt.year()`; do not mix `emt.week_year(ts)` with `extract(year from ts)` (the matching built-in is
`extract(isoyear ...)` **in UTC**).

### Days count from 0; weeks and quarters are shown from 1

A day number is a measurement (days elapsed), so `2026@000` is the first day. Weeks, weekdays and
quarters exist twice: the 0-based fields `week`, `weekday` (0 = Monday) and `quarter` (0–3, 4 in the
leap week) for arithmetic, and the 1-based display labels `iso_week` (1–53, the ISO week number),
`iso_weekday` (1 = Monday … 7 = Sunday), `quarter_number` (1–4) and `week_of_quarter` (1–13). The leap
week (days 364–370 of a long year) has no quarter number and no week of quarter: it is "the leap week".
Anything shown to people uses the labels: `Thursday · week 50 · Q4`, never "week 49 · quarter 3".
The optional four-week moons are labels too: `moon` (1–13) and `day_of_moon` (1–28), so 2026@346 is
"moon 13, day 11, 2026"; the leap week belongs to no moon.

### Units of duration

A day divides decimally: a deciday (`dd`, 2 h 24 min), a centiday (`cd`, 14 min 24 s), a milliday
(`md`, 86.4 s) and a microday (`ud`, 0.0864 s). In everyday speech they are deci, centi, milli and micro
("a meeting of 2 centi"). Each engine exposes the five as integer nanoseconds (`emt.unit_ns('CENTIDAY')`,
`emt.units()`, `emt_unit_ns('cd')`, SQLite's `emt_units` table), never as floating-point numbers.

### Functions (PostgreSQL)

Each formatter and field exists twice: `emt.x(timestamptz, …)` for the native type and
`emt.x_ns(numeric, …)` for integer nanoseconds since the Unix epoch of any size.

| Purpose | `timestamptz` | exact nanoseconds |
|---|---|---|
| Stamp `2026@346.53412` (digits 0–18, default 5) | `emt.stamp(ts, digits)` | `emt.stamp_ns(ns, digits)` |
| Date `2026@346` | `emt.date(ts)` | `emt.date_ns(ns)` |
| Time alone `534emt` (digits ≥ 3, default 3) | `emt.time(ts, digits)` | `emt.time_ns(ns, digits)`, `emt.format_time_of_day(ns_of_day, digits)` |
| Clock face `.534` | `emt.clock(ts, digits)` | `emt.clock_ns` |
| Short stamp `@346.534` (display only) | `emt.short(ts, digits)` | `emt.short_ns` |
| Day count `mjd61384.53412` | `emt.mjd(ts, digits)` | `emt.mjd_ns` |
| Restricted `2026emt346.534` | `emt.restricted(ts, digits)` | `emt.restricted_ns` |
| URL `2026%40346.534` | `emt.url(ts, digits)` | `emt.url_ns` |
| Fields (0-based) | `emt.week_year`, `emt.day`, `emt.ns_of_day`, `emt.weekday`, `emt.week`, `emt.quarter`, `emt.leap_week`, `emt.long_year`, `emt.mjd_day`, all at once `emt.fields(ts)` | `emt.fields_ns(ns)` |
| Display labels (1-based) | `emt.iso_week`, `emt.iso_weekday`, `emt.quarter_number`, `emt.week_of_quarter`, `emt.weekday_name`, `emt.moon`, `emt.day_of_moon`, all at once `emt.labels(ts)` | `emt.labels_ns(ns)`; `emt.labels(week_year, day)` |
| Date in words (styles `day`, `quarter` (default), `season`, `year`, `week`, `display`, `moon`) | `emt.words(ts, style)` | `emt.words_ns(ns, style)`; `emt.words(week_year, day, style)`; `emt.ordinal(n)` |
| Read a date in words → `(week_year, day)` | `emt.parse_words(text)`, `emt.is_valid_words(text)` | |
| Recurrences | `emt.next_quarterly(ts, n, iso_weekday)` (00:00 UTC of the next nth weekday of a quarter strictly after `ts`) | `emt.next_quarterly_ns`; `emt.nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday)`, `emt.nth_weekday_of_year(week_year, n, iso_weekday)` → day number |
| Parse stamp / restricted / `mjd…` | `emt.parse(text)` | `emt.parse_ns(text)` |
| Parse the `%40` spelling too | `emt.parse_url(text)` | `emt.parse_url_ns(text)` |
| Parse `534emt` → ns of day | `emt.parse_time(text)` | |
| Validate without raising | `emt.is_valid(text)`, `emt.is_stamp(text)` (shape only) | |
| Build from fields | `emt.make(week_year, day, ns_of_day)` | `emt.make_ns(…)` |
| N week-years later (clamps to day 363, or raises if `strict`) | `emt.plus_years(ts, n, strict)` | `emt.plus_years_ns` |
| Durations `0.062d`, `2cd`, `62.5md`, `62500ud` (units `d`, `dd`, `cd`, `md`, `ud`) | `emt.duration(interval, unit, digits)` | `emt.duration_ns(ns, unit, digits)` |
| Durations in words `2 centi` / `2 centidays` (unit `auto` or a symbol; style `short` or `formal`) | `emt.duration_words(interval, unit, style, digits)`; read back `emt.parse_duration_words(text)` → `interval` | `emt.duration_words_ns(ns, unit, style, digits)`; `emt.parse_duration_words_ns(text)` |
| Unit constants (integer nanoseconds) | `emt.units()` (name, symbol, ns) | `emt.unit_ns('cd')`, `emt.unit_ns('CENTIDAY')` |
| Parse a duration (`62.5md`, `2cd`, `-1.5d`) | `emt.parse_duration(text)` → `interval` of hours/minutes/seconds, at microsecond resolution | `emt.parse_duration_ns(text)` → exact signed nanoseconds (`emt.duration_ns(…, 'd', 14)` or more digits is lossless) |
| Spoken English `five thirty-four E M T` | `emt.spoken_time(ts)` | `emt.spoken(millidays)` |
| Year table | `emt.year_start(week_year)` (a Unix day), `emt.year_length`, `emt.is_long_year` | |
| Conversions | `emt.unix_ns(ts)` | `emt.to_timestamptz(ns)` (floors to the microsecond) |
| Now (STABLE, not immutable) | `emt.now(digits)` | |

Dates in words, for 2026@346: `2026 day 346` (`day`), `the 11th Thursday of Q4 2026` (`quarter`),
`the 11th Thursday of Fall 2026` (`season`; "Autumn" is read as well as "Fall"), `the 50th Thursday of 2026`
(`year`), `Thursday of week 50, 2026` (`week`), `moon 13, day 11, 2026` (`moon`), `Thursday · week 50 · Q4` (`display`, not readable back);
a leap-week day is `leap Thursday 2026`. Reading is strict: exact casing and spacing and the right ordinal
suffix; free-form text is refused. In recurrences `n` is 1…13 (or −1…−13 from the end) for a quarter and
1…52/53 (or negative) for a year; "every third Monday of the quarter" is
`emt.nth_weekday_of_quarter(y, q, 3, 1)`, day 014, 105, 196 or 287 every year.

Adapters: `timestamptz` is the instant type. For `timestamp` (without zone) say which zone it is in:
`emt.stamp(col AT TIME ZONE 'UTC')`. For a `date` meaning a UTC day: `emt.date(d::timestamp AT TIME ZONE 'UTC')`.
For Unix seconds or milliseconds in a `bigint`: `emt.stamp_ns(sec * 1000000000::numeric)`.

Facts worth knowing: fractions are truncated, never rounded; nothing depends on the session `TimeZone`,
`DateStyle` or `search_path`; parsing returns the earliest representable instant inside the interval a string names, so
`emt.stamp_ns(emt.parse_ns(s), p) = s` always and `emt.parse_ns(emt.stamp_ns(ns, 14)) = ns` exactly (write 14+
digits, 18 at most, when a stamp must be lossless); `timestamptz` holds microseconds, so `emt.parse` applies the
same rule at microsecond resolution (earliest microsecond in the interval, else the floor of its start) and
`emt.parse(emt.stamp(ts, 11)) = ts` for every `timestamptz`; `'infinity'` gives NULL; week-years
are limited to ±999 999 999 (formatting an instant beyond that raises); day arithmetic is ordinary `ts + interval '1 day'`.

Performance: the functions are PL/pgSQL and cost roughly 30–40 µs per call (about 100 times `to_char`),
so a generated column or index over 100 million rows takes on the order of an hour to build. Reads of a
stored column or index cost nothing extra.

Privileges: installing the plain script needs `CREATE` on the database (to create schema `emt`); it refuses
to install into a pre-existing schema `emt` owned by another role. It grants `USAGE` on the schema to
`PUBLIC`, and functions are executable by `PUBLIC` by default, so any role can call them.

## MySQL and MariaDB

Same functions with an `emt_` prefix, no defaults and no overloads: `emt_stamp(unix_ns, p)`,
`emt_date`, `emt_time`, `emt_clock`, `emt_short`, `emt_mjd`, `emt_restricted`, `emt_url`, the nine field
functions (`emt_week_year`, …), the display labels `emt_iso_week`, `emt_iso_weekday`, `emt_quarter_number`,
`emt_week_of_quarter`, `emt_weekday_name`, `emt_moon`, `emt_day_of_moon` (all taking `unix_ns`), `emt_words(unix_ns, style)`, `emt_ordinal`,
`emt_parse_words` / `emt_try_parse_words` (a date in words → `unix_ns` of 00:00 UTC that day),
`emt_nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday)`, `emt_nth_weekday_of_year`,
`emt_next_quarterly(unix_ns, n, iso_weekday)`, `emt_parse`, `emt_try_parse` (NULL instead of an error),
`emt_parse_url`, `emt_parse_time`, `emt_is_valid`, `emt_is_stamp`, `emt_make`, `emt_plus_years`, `emt_duration`,
`emt_parse_duration` (units `d`, `dd`, `cd`, `md`, `ud`), `emt_duration_words(ns, unit, style, p)`,
`emt_parse_duration_words` / `emt_try_parse_duration_words`, `emt_unit_ns('cd' or 'CENTIDAY')`, `emt_spoken`, `emt_year_start`, `emt_year_length`, `emt_is_long_year`.

| MySQL type | To EMT | From EMT |
|---|---|---|
| `DATETIME(6)` holding UTC | `emt_from_utc(dt)` → `unix_ns` | `emt_to_utc(unix_ns)` (floors to the microsecond; NULL outside years 1–9999); `emt_parse_utc(text)` parses straight to the earliest microsecond in the named interval |
| `TIMESTAMP` | `emt_from_utc(CONVERT_TZ(ts, @@session.time_zone, '+00:00'))` | |
| Unix seconds | `sec * 1000000000` | |

```sql
SELECT emt_stamp(emt_from_utc(UTC_TIMESTAMP(6)), 3);        -- 2026@346.534
SELECT emt_to_utc(emt_parse('2026@346.534'));               -- 2026-12-10 12:48:57.600000
SELECT emt_words(emt_from_utc(UTC_TIMESTAMP(6)), 'display'); -- Thursday · week 50 · Q4
```

- MySQL does not allow stored functions in generated columns or functional indexes. To index a stamp,
  keep an ordinary column up to date with `BEFORE INSERT` / `BEFORE UPDATE` triggers (the test suite does
  exactly this).
- `unix_ns` parameters are `DECIMAL(40,0)`: a fractional argument is silently **rounded** by the conversion,
  so pass integers.
- The script sets its own `sql_mode` while it installs (and restores yours afterwards), so it works under
  `NO_BACKSLASH_ESCAPES` or `ANSI_QUOTES`. A NULL argument, including a NULL precision, gives NULL.
- Privileges: installing needs `CREATE ROUTINE` and `ALTER ROUTINE` on the database (the script drops and
  recreates its functions), and with binary logging on, `SUPER` or `log_bin_trust_function_creators=1`.
  Calling needs `EXECUTE`. The functions are `SQL SECURITY INVOKER`, so they keep working if the account
  that installed them is dropped.

## SQL Server

The PostgreSQL function set under the same names, in a schema `emt`: `emt.stamp(t, digits)`, `emt.date`,
`emt.time`, `emt.clock`, `emt.short`, `emt.mjd`, `emt.restricted`, `emt.url`, `emt.spoken_time`, the nine field
functions, the display labels `emt.iso_week`, `emt.iso_weekday`, `emt.quarter_number`, `emt.week_of_quarter`,
`emt.weekday_name`, `emt.moon`, `emt.day_of_moon`, `emt.words(t, style)`, `emt.parse_words` (→ `datetimeoffset` at 00:00 UTC that day),
`emt.next_quarterly(t, n, iso_weekday)`, `emt.parse`, `emt.parse_url`, `emt.make`, `emt.plus_years`, each with an
exact-nanosecond twin ending in `_ns` over `decimal(38,0)`; plus `emt.ordinal`, `emt.nth_weekday_of_quarter`,
`emt.nth_weekday_of_year`, `emt.parse_time`, `emt.parse_duration_ns`, `emt.duration_ns` (units `d`, `dd`, `cd`, `md`, `ud`),
`emt.duration_words_ns(ns, unit, style, digits)`, `emt.parse_duration_words_ns`, `emt.unit_ns`, `emt.units()`, `emt.spoken`,
`emt.is_valid`, `emt.is_stamp`, `emt.year_start`, `emt.year_length`, `emt.is_long_year`, `emt.unix_ns(t)`,
`emt.to_datetimeoffset(ns)` and `emt.now(digits)`. T-SQL has no overloading or usable default
arguments, so the number of digits and the words style are always passed.

```sql
SELECT emt.stamp(SYSUTCDATETIME(), 3), emt.[time](SYSDATETIMEOFFSET(), 3);   -- 2026@346.534   534emt
SELECT emt.parse(N'2026@346.534');                                           -- 2026-12-10 12:48:57.6000000 +00:00
SELECT emt.words(SYSUTCDATETIME(), N'quarter');                              -- the 11th Thursday of Q4 2026
ALTER TABLE events ADD stamp AS emt.stamp(created_at, 5) PERSISTED;          -- then CREATE INDEX ... (stamp)
ALTER TABLE notes ADD CONSTRAINT label_is_emt CHECK (emt.is_valid(label) = 1);
```

| SQL Server type | To EMT | From EMT |
|---|---|---|
| `datetimeoffset(7)` — the instant type | pass it to any `emt.x(t, …)` | `emt.parse`, `emt.make`, `emt.to_datetimeoffset(ns)` return it at `+00:00` |
| `datetime2`, `datetime`, `smalldatetime` | converts implicitly and is **read as UTC**; for local times apply `AT TIME ZONE` first | `CAST(emt.parse(s) AS datetime2(7))` is the UTC wall time |
| Unix seconds / nanoseconds | `emt.stamp_ns(CAST(sec AS decimal(38,0)) * 1000000000, 3)` | `emt.unix_ns(t)`, `emt.parse_ns(s)` |

Things that differ from PostgreSQL:

- **Invalid input.** A scalar function cannot `THROW`, so the strict functions fail with error 245 whose text
  carries the reason (`Conversion failed when converting the nvarchar value 'emt: not a valid Earth Metric Time
  string: …' to data type int`). Outside `TRY…CATCH` that error aborts the **whole batch**, not just the
  statement. Every strict parser has a twin that returns NULL instead: `emt.try_parse`, `emt.try_parse_ns`,
  `emt.try_parse_url`, `emt.try_parse_url_ns`, `emt.try_parse_time`, `emt.try_parse_duration_ns`,
  `emt.try_parse_words`, `emt.try_parse_words_ns`, `emt.try_parse_duration_words_ns`, `emt.try_to_datetimeoffset`.
- **Resolution.** `datetimeoffset(7)` holds 100 ns and years 1–9999. `emt.parse` applies the specification's
  rule at that resolution (the earliest 100 ns tick inside the interval the string names, else the floor of its
  start), so `emt.parse(emt.stamp(t, 12)) = t` for every value of the type. `emt.parse_ns` is exact to the nanosecond.
- **No duration type.** SQL Server has no interval type, so durations are nanoseconds in `decimal(38,0)` only.
- **Strictness without regular expressions.** The parsers compare code points character by character, so the
  database collation, case-insensitivity, trailing-space padding and non-ASCII digits cannot let a string through.
  Pass `nvarchar` (`N'…'`).
- A `decimal(38,0)` parameter silently rounds a fractional argument; pass integers. Keywords used as function
  names may be bracketed: `emt.[time]`, `emt.[day]`, `emt.[date]`.
- Re-running `emt.sql` drops and recreates **only its own functions** (a fixed list of names); anything else
  you keep in a schema called `emt` is left alone, except a function of yours with the same name as one of
  these. If a computed column, constraint or function of yours depends on them, the script stops before
  changing anything and says so; drop those first.
- Privileges: installing needs `CREATE FUNCTION` in the database and `ALTER` on schema `emt` (or
  `CREATE SCHEMA` the first time). Callers need `EXECUTE`: `GRANT EXECUTE ON SCHEMA::emt TO some_role;`.
- Performance: these are multi-statement scalar functions with loops, which SQL Server does not inline; for
  bulk work persist the result in a computed column.

## SQLite

Partial: a formatting view, **not a conforming library** under SPEC §5 (that needs parsing). Define
`emt_source` as a view of your table with columns `id` and `unix_ns` (INTEGER nanoseconds), run
`sqlite/emt.sql`, then `SELECT * FROM emt_view`. Columns: `week_year, day, ns_of_day, weekday, week,
quarter, leap_week, long_year, mjd_day, unix_day, date, stamp3, stamp5, stamp9, restricted3,
restricted5, url3, url5, short3, time3, time5, clock3, clock5, mjd0, mjd3, mjd5`, the display labels
`iso_week, iso_weekday, quarter_number, week_of_quarter, weekday_name`, and the dates in words
`words_day, words_quarter, words_season, words_year, words_week, words_display`, and the moons `moon,
day_of_moon, words_moon`. The script also creates a table `emt_units(name, symbol, ns)` with the five
units of duration (`CENTIDAY`, `cd`, 864000000000 …). SQLite integers are
64-bit, so only 1677-09-21 … 2262-04-11 can be represented. SQLite has no stored functions, so there is
no parser (neither for stamps, words nor durations), no year arithmetic and no recurrences.

## Stamps are not e-mail addresses

`2026@346.534` has the shape of `user@host`. None of these databases ships an e-mail or URL validator,
so there is nothing here that could misclassify a stamp; the risk is in your own constraints and
application code. Do not store stamps in a column guarded by an e-mail regex, and use `emt.is_stamp`
/ `emt_is_stamp` to recognise one before applying e-mail handling. Where `@` is forbidden use the
restricted form and nothing else; in URLs use the `%40` form. Keep `timestamptz`/UTC columns as the
stored truth and treat the stamp as a derived, additional column.

## Licence

Licensed under either of the MIT licence (`LICENSE-MIT`) or the Apache License 2.0 (`LICENSE-APACHE`),
at your option (`SPDX-License-Identifier: MIT OR Apache-2.0`). Each script carries the SPDX line, so a
single downloaded file states its terms.

See `STATUS.md` for exactly what has been tested and `CHANGELOG.md` for what changed.
