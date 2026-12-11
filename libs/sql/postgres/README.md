# emt — Earth Metric Time for PostgreSQL

Earth Metric Time writes an instant as a week-year, a day number and the decimal fraction of the UTC
day, as in `2026@346.534`. This package adds formatting, fields, strict parsing, dates in words and
recurrences to PostgreSQL 14 or later, as immutable functions in the schema `emt`.

emt-sql 0.1.0, implementing specification 1.0 draft 6. Licensed under MIT OR Apache-2.0
(`LICENSE-MIT`, `LICENSE-APACHE`). Not yet published on PGXN.

## Install

Either form gives the same functions.

- **Extension** (from this directory, with the server's development files installed):
  `make install`, then in a database `CREATE EXTENSION emt;`. It is a trusted extension, so a database
  owner without superuser may create it. Once published on PGXN, `pgxn install emt` will do the same
  (not yet published).
- **Plain script**: `psql -v ON_ERROR_STOP=1 -f emt.sql` (needs `CREATE` on the database). It refuses to
  install into an existing schema `emt` owned by another role. Re-running it upgrades in place.

Every role may call the functions: the schema grants `USAGE` to `PUBLIC`.

## Five lines

```sql
SELECT emt.stamp(now(), 3);                          -- 2026@346.534
SELECT emt.words(now()), emt.words(now(), 'display'); -- the 11th Thursday of Q4 2026   Thursday · week 50 · Q4
SELECT emt.parse('2026@346.534');                    -- 2026-12-10 12:48:57.6+00 (in a UTC session)
SELECT * FROM emt.parse_words('the 50th Thursday of 2026');   -- week_year 2026, day 346
CREATE INDEX ON events (emt.week_year(created_at), emt.day(created_at));
```

The year is the ISO week-numbering year, so it is always called `week_year`; there is no `emt.year()`.
Full documentation: `../README.md` in the repository, https://github.com/wrodenbusch/metric-time,
and https://earthmetrictime.org.
