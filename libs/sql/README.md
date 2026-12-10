# Earth Metric Time for SQL databases

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of
the UTC day elapsed, as in `2026@346.534`. These scripts add EMT formatting, fields and strict parsing
to PostgreSQL (complete), MySQL 8.0 (stored functions) and SQLite (a formatting view).

| Database | Install | What you get |
|---|---|---|
| PostgreSQL 14+ | `psql -v ON_ERROR_STOP=1 -f postgres/emt.sql` | schema `emt`: immutable functions for `timestamptz` and for exact nanoseconds; usable in indexes, generated columns and CHECK constraints |
| MySQL 8.0, MariaDB 11.4 | `mysql --database=mydb < mysql/emt.sql` (the same file for both) | `emt_*` deterministic stored functions over `DECIMAL` nanoseconds, plus `DATETIME(6)`-as-UTC adapters |
| SQL Server 2016+ | `sqlcmd -b -I -d mydb -i sqlserver/emt.sql` | schema `emt`: deterministic, schema-bound scalar functions for `datetimeoffset`/`datetime2` and for exact nanoseconds; usable in persisted computed columns, indexes and CHECK constraints |
| SQLite 3.8.3+ | run `sqlite/emt.sql` | view `emt_view` over your `emt_source(id, unix_ns)`: every field and written form; no parsing |

## PostgreSQL in five lines

```sql
SELECT emt.stamp(now(), 3);                          -- 2026@346.534
SELECT emt.time(now()), emt.mjd(now(), 3);           -- 534emt   mjd61384.534
SELECT emt.parse('2026@346.534');                    -- 2026-12-10 12:48:57.6+00 (earliest instant in the interval)
SELECT emt.week_year(ts), emt.day(ts), emt.weekday(ts) FROM (SELECT now() AS ts) t;
CREATE INDEX ON events (emt.week_year(created_at), emt.day(created_at));
```

Generated column and constraint:

```sql
ALTER TABLE events ADD COLUMN stamp text GENERATED ALWAYS AS (emt.stamp(created_at, 5)) STORED;
ALTER TABLE notes  ADD CONSTRAINT label_is_emt CHECK (emt.is_valid(label));
```

### `week_year`, never `year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days
around most New Years: `emt.date('2027-01-01 00:00+00')` is `2026@368`. There is deliberately no
`emt.year()`; do not mix `emt.week_year(ts)` with `extract(year from ts)` (the matching built-in is
`extract(isoyear ...)` **in UTC**). Days, weeks, weekdays and quarters count from 0; weekday 0 is Monday.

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
| Fields | `emt.week_year`, `emt.day`, `emt.ns_of_day`, `emt.weekday`, `emt.week`, `emt.quarter`, `emt.leap_week`, `emt.long_year`, `emt.mjd_day`, all at once `emt.fields(ts)` | `emt.fields_ns(ns)` |
| Parse stamp / restricted / `mjd…` | `emt.parse(text)` | `emt.parse_ns(text)` |
| Parse the `%40` spelling too | `emt.parse_url(text)` | `emt.parse_url_ns(text)` |
| Parse `534emt` → ns of day | `emt.parse_time(text)` | |
| Validate without raising | `emt.is_valid(text)`, `emt.is_stamp(text)` (shape only) | |
| Build from fields | `emt.make(week_year, day, ns_of_day)` | `emt.make_ns(…)` |
| N week-years later (clamps to day 363, or raises if `strict`) | `emt.plus_years(ts, n, strict)` | `emt.plus_years_ns` |
| Durations `0.062d`, `62.5md`, `62500ud` | `emt.duration(interval, unit, digits)` | `emt.duration_ns(ns, unit, digits)` |
| Parse a duration (`62.5md`, `-1.5d`) | `emt.parse_duration(text)` → `interval` of hours/minutes/seconds, at microsecond resolution | `emt.parse_duration_ns(text)` → exact signed nanoseconds (`emt.duration_ns(…, 'd', 14)` or more digits is lossless) |
| Spoken English `five thirty-four E M T` | `emt.spoken_time(ts)` | `emt.spoken(millidays)` |
| Year table | `emt.year_start(week_year)` (a Unix day), `emt.year_length`, `emt.is_long_year` | |
| Conversions | `emt.unix_ns(ts)` | `emt.to_timestamptz(ns)` (floors to the microsecond) |
| Now (STABLE, not immutable) | `emt.now(digits)` | |

Adapters: `timestamptz` is the instant type. For `timestamp` (without zone) say which zone it is in:
`emt.stamp(col AT TIME ZONE 'UTC')`. For a `date` meaning a UTC day: `emt.date(d::timestamp AT TIME ZONE 'UTC')`.
For Unix seconds or milliseconds in a `bigint`: `emt.stamp_ns(sec * 1000000000::numeric)`.

Facts worth knowing: fractions are truncated, never rounded; nothing depends on the session `TimeZone`,
`DateStyle` or `search_path`; parsing returns the earliest representable instant inside the interval a string names, so
`emt.stamp_ns(emt.parse_ns(s), p) = s` always and `emt.parse_ns(emt.stamp_ns(ns, 14)) = ns` exactly (write 14+
digits, 18 at most, when a stamp must be lossless); `timestamptz` holds microseconds, so `emt.parse` applies the
same rule at microsecond resolution (earliest microsecond in the interval, else the floor of its start) and
`emt.parse(emt.stamp(ts, 11)) = ts` for every `timestamptz`; `'infinity'` gives NULL; week-years
are limited to ±999 999 999; day arithmetic is ordinary `ts + interval '1 day'`.

## MySQL and MariaDB

Same functions with an `emt_` prefix, no defaults and no overloads: `emt_stamp(unix_ns, p)`,
`emt_date`, `emt_time`, `emt_clock`, `emt_short`, `emt_mjd`, `emt_restricted`, `emt_url`, the nine field
functions (`emt_week_year`, …), `emt_parse`, `emt_try_parse` (NULL instead of an error), `emt_parse_url`,
`emt_parse_time`, `emt_is_valid`, `emt_is_stamp`, `emt_make`, `emt_plus_years`, `emt_duration`, `emt_parse_duration`, `emt_spoken`,
`emt_year_start`, `emt_year_length`, `emt_is_long_year`.

| MySQL type | To EMT | From EMT |
|---|---|---|
| `DATETIME(6)` holding UTC | `emt_from_utc(dt)` → `unix_ns` | `emt_to_utc(unix_ns)` (floors to the microsecond; NULL outside years 1–9999); `emt_parse_utc(text)` parses straight to the earliest microsecond in the named interval |
| `TIMESTAMP` | `emt_from_utc(CONVERT_TZ(ts, @@session.time_zone, '+00:00'))` | |
| Unix seconds | `sec * 1000000000` | |

```sql
SELECT emt_stamp(emt_from_utc(UTC_TIMESTAMP(6)), 3);        -- 2026@346.534
SELECT emt_to_utc(emt_parse('2026@346.534'));               -- 2026-12-10 12:48:57.600000
```

MySQL does not allow stored functions in generated columns or functional indexes. To index a stamp,
keep an ordinary column up to date with `BEFORE INSERT` / `BEFORE UPDATE` triggers (the test suite does
exactly this).

## SQL Server

The PostgreSQL function set under the same names, in a schema `emt`: `emt.stamp(t, digits)`, `emt.date`,
`emt.time`, `emt.clock`, `emt.short`, `emt.mjd`, `emt.restricted`, `emt.url`, `emt.spoken_time`, the nine field
functions, `emt.parse`, `emt.parse_url`, `emt.make`, `emt.plus_years`, each with an exact-nanosecond twin
ending in `_ns` over `decimal(38,0)`; plus `emt.parse_time`, `emt.parse_duration_ns`, `emt.duration_ns`,
`emt.spoken`, `emt.is_valid`, `emt.is_stamp`, `emt.year_start`, `emt.year_length`, `emt.is_long_year`,
`emt.unix_ns(t)`, `emt.to_datetimeoffset(ns)` and `emt.now(digits)`. T-SQL has no overloading or usable default
arguments, so the number of digits is always passed.

```sql
SELECT emt.stamp(SYSUTCDATETIME(), 3), emt.[time](SYSDATETIMEOFFSET(), 3);   -- 2026@346.534   534emt
SELECT emt.parse(N'2026@346.534');                                           -- 2026-12-10 12:48:57.6000000 +00:00
ALTER TABLE events ADD stamp AS emt.stamp(created_at, 5) PERSISTED;          -- then CREATE INDEX ... (stamp)
ALTER TABLE notes ADD CONSTRAINT label_is_emt CHECK (emt.is_valid(label) = 1);
```

| SQL Server type | To EMT | From EMT |
|---|---|---|
| `datetimeoffset(7)` — the instant type | pass it to any `emt.x(t, …)` | `emt.parse`, `emt.make`, `emt.to_datetimeoffset(ns)` return it at `+00:00` |
| `datetime2`, `datetime`, `smalldatetime` | converts implicitly and is **read as UTC**; for local times apply `AT TIME ZONE` first | `CAST(emt.parse(s) AS datetime2(7))` is the UTC wall time |
| Unix seconds / nanoseconds | `emt.stamp_ns(CAST(sec AS decimal(38,0)) * 1000000000, 3)` | `emt.unix_ns(t)`, `emt.parse_ns(s)` |

Things that differ from PostgreSQL:

- **Invalid input.** A scalar function cannot `THROW`, so the strict functions stop the statement with error
  245 whose text carries the reason (`Conversion failed when converting the nvarchar value 'emt: not a valid
  Earth Metric Time string: …' to data type int`). Every strict parser has a twin that returns NULL instead:
  `emt.try_parse`, `emt.try_parse_ns`, `emt.try_parse_url`, `emt.try_parse_url_ns`, `emt.try_parse_time`,
  `emt.try_parse_duration_ns`, `emt.try_to_datetimeoffset`.
- **Resolution.** `datetimeoffset(7)` holds 100 ns and years 1–9999. `emt.parse` applies the specification's
  rule at that resolution (the earliest 100 ns tick inside the interval the string names, else the floor of its
  start), so `emt.parse(emt.stamp(t, 12)) = t` for every value of the type. `emt.parse_ns` is exact to the nanosecond.
- **No duration type.** SQL Server has no interval type, so durations are nanoseconds in `decimal(38,0)` only.
- **Strictness without regular expressions.** The parsers compare code points character by character, so the
  database collation, case-insensitivity, trailing-space padding and non-ASCII digits cannot let a string through.
  Pass `nvarchar` (`N'…'`).
- A `decimal(38,0)` parameter silently rounds a fractional argument; pass integers. Keywords used as function
  names may be bracketed: `emt.[time]`, `emt.[day]`, `emt.[date]`.
- Re-running `emt.sql` drops and recreates the functions; SQL Server refuses while a computed column or
  constraint of yours depends on them (the script says so), so drop those first.

## SQLite

Define `emt_source` as a view of your table with columns `id` and `unix_ns` (INTEGER nanoseconds), run
`sqlite/emt.sql`, then `SELECT * FROM emt_view`. Columns: `week_year, day, ns_of_day, weekday, week,
quarter, leap_week, long_year, mjd_day, unix_day, date, stamp3, stamp5, stamp9, restricted3,
restricted5, url3, url5, short3, time3, time5, clock3, clock5, mjd0, mjd3, mjd5`. SQLite integers are
64-bit, so only 1677-09-21 … 2262-04-11 can be represented. There is no parser for SQLite (neither for stamps nor for durations).

## Stamps are not e-mail addresses

`2026@346.534` has the shape of `user@host`. None of these databases ships an e-mail or URL validator,
so there is nothing here that could misclassify a stamp; the risk is in your own constraints and
application code. Do not store stamps in a column guarded by an e-mail regex, and use `emt.is_stamp`
/ `emt_is_stamp` to recognise one before applying e-mail handling. Where `@` is forbidden use the
restricted form and nothing else; in URLs use the `%40` form. Keep `timestamptz`/UTC columns as the
stored truth and treat the stamp as a derived, additional column.

See `STATUS.md` for exactly what has been tested.
