# Changelog: `earthmetrictime` (Python)

Nothing has been published to PyPI yet; every entry below is unreleased.

## Unreleased: 0.1.0 (specification 1.0-draft7)

### Draft 7
- Durations accept `dd` (deciday) and `cd` (centiday), and `format_duration` / `Duration.format`
  write them on request. The default output (days, 3 digits) is unchanged.
- Unit constants `DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` (exact `Duration`s),
  `NS_PER_DECIDAY`, `NS_PER_CENTIDAY`, and `UNITS` (name, symbol, nanoseconds).
  `Duration.of()` takes `decidays=` and `centidays=`.
- Durations in words: `duration_words` / `Duration.words()` ("2 centi", "2 centidays"),
  strict `parse_duration_words` / `Duration.parse_words()`, and `auto_unit`.
- Moons: `moon` (1–13) and `day_of_moon` (1–28) on `Labels` and `EMT`, `None` in the leap week;
  the `moon` words style ("moon 13, day 11, 2026"), read back by `parse_words`.
- pandas accessor: `moon`, `day_of_moon`. Templates: `emt_duration_words` (Jinja2 and Django),
  and the `moon` style through `emt_words`. `emt-py explain` shows the moon.
- pydantic `EMTDuration` accepts `dd` / `cd`.

### Draft 6
- 1-based display labels (`iso_week`, `iso_weekday`, `quarter_number`, `week_of_quarter`,
  `weekday_name`, `labels`), dates in words (`words`) and strict reading (`parse_words`),
  recurrences (`nth_weekday_of_quarter`, `nth_weekday_of_year`, `next_quarterly`).
- Displays (CLI, docs) show weeks and quarters counted from 1.
- Packaging per the release review: PEP 639 licence metadata (MIT OR Apache-2.0, licence files
  shipped), public source and issue URLs, an `all` extra that includes every integration, tests
  pruned from the sdist.

### Drafts 1–5
- The instant (`EMT`), `Duration`, every written form, strict parsing, adapters for `datetime`,
  NumPy, pandas, Arrow, Pendulum, dateutil and `logging`, and integrations for pydantic, Django,
  Django REST framework, SQLAlchemy and Jinja2.
