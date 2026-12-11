# Changelog — emt-sql

## 0.1.0 — unreleased

First release candidate. Implements specification 1.0 draft 7.

- Draft 7 in PostgreSQL, MySQL/MariaDB and SQL Server: decidays (`dd`) and centidays (`cd`) as duration
  units for parsing and as explicit output units (the default output is unchanged); the five unit
  constants in integer nanoseconds (`unit_ns`, plus `units()` in PostgreSQL and SQL Server); durations in
  words ("2 centi", "2 centidays") and their strict reading; four-week moons (`moon`, `day_of_moon`) in the
  labels, the `moon` words style ("moon 13, day 11, 2026") and its reading. SQLite's view gains `moon`,
  `day_of_moon` and `words_moon`, and the script creates an `emt_units` table.

- Draft 6 in PostgreSQL, MySQL/MariaDB and SQL Server: 1-based display labels (`iso_week`, `iso_weekday`,
  `quarter_number`, `week_of_quarter`, weekday name) beside the 0-based arithmetic fields; dates in words
  (styles `day`, `quarter`, `season`, `year`, `week`, `display`) and their strict reading; recurrences (nth
  weekday of a quarter or week-year, next quarterly occurrence after an instant). SQLite's view gains the
  label and words columns.
- PostgreSQL: packaged as a PGXS extension (`emt.control`, `sql/emt--0.1.0.sql`, `META.json`) as well as the
  plain script; the plain script grants `USAGE` on schema `emt` to `PUBLIC`, refuses a pre-existing schema
  `emt` owned by another role, and no longer drops helpers of earlier versions; formatting an instant beyond
  week-year ±999 999 999 now raises instead of producing a stamp the parser rejects.
- MySQL/MariaDB: installs correctly under `NO_BACKSLASH_ESCAPES` / `ANSI_QUOTES`; functions are
  `SQL SECURITY INVOKER`; a NULL precision gives NULL; week-years limited to ±999 999 999 like the others.
- SQL Server: the installer drops only its own functions, and stops before changing anything if objects
  of yours depend on them.
- Licensed MIT OR Apache-2.0; every script carries an SPDX line and a version header.
