# Changelog

## 0.1.0 — unreleased

Initial release, for specification 1.0-draft7 (`SPEC_VERSION`).

- `Emt`: an `i128` nanosecond instant read as Earth Metric Time; every written form (stamp, date,
  restricted, URL, short, time, clock, MJD), strict parsing (earliest instant of the named interval),
  `plus_years`, and conversions with `SystemTime`, `chrono`, `time`, `jiff`, serde, sqlx 0.9
  (`sqlx09-postgres`, `sqlx09-sqlite`) and diesel 2 (`diesel-postgres`).
- `Duration`: signed nanoseconds, written and read in `d`, `dd`, `cd`, `md` and `ud` (`µd` accepted);
  the unit constants `DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` (and on `Duration`);
  durations in words, `Duration::words` / `Duration::parse_words` ("2 centi", "2 centidays").
- Labels for display, counted from 1: ISO week, weekday, quarter, week of quarter, and the four-week
  moons (`moon` 1–13, `day_of_moon` 1–28).
- Dates in words (`words`, `parse_words`): day, quarter, season, year, week, moon and display styles.
- Recurrences: `nth_weekday_of_quarter`, `nth_weekday_of_year`, `Emt::next_quarterly`.
- Spoken English time of day (`spoken`), the §4 guards (`is_stamp`, `Emt::url`, `Emt::restricted`).
- `#![no_std]` without allocation at the core, no `unsafe`, no floating point.
- The `emt` command-line tool (feature `cli`).
