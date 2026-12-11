# earthmetrictime 0.1.0

Not yet released. Everything below is the content of the first release.

## SPEC draft 7

* Durations accept and can be written in decidays (`dd`) and centidays (`cd`); the default output is unchanged.
* Unit constants `EMT_DAY`, `EMT_DECIDAY`, `EMT_CENTIDAY`, `EMT_MILLIDAY`, `EMT_MICRODAY` (whole nanoseconds) and `emt_units()`.
* Durations in words: `emt_duration_words()` ("2 centi", "2 centidays") and the strict `emt_parse_duration_words()`.
* Moons: `emt_moon()`, `emt_day_of_moon()`, the `moon` columns of `emt_labels()` and `emt_fields()`, the `"moon"` style of `emt_words()` ("moon 13, day 11, 2026"), read back by `emt_parse_words()`.

## SPEC draft 6

* 1-based display labels: `emt_iso_week()`, `emt_iso_weekday()`, `emt_quarter_number()`, `emt_week_of_quarter()`, `emt_weekday_name()`, `emt_labels()`.
* Dates in words: `emt_words()`, `emt_parse_words()`, `emt_ordinal()`.
* Recurrences: `emt_nth_weekday_of_quarter()`, `emt_nth_weekday_of_year()`, `emt_next_quarterly()`.
* `duplicated()`, `match()`, `%in%`, `min()`, `max()`, `range()` and `summary()` work on exact instants.

## Earlier drafts

* The `emt` vector class, written forms, strict parsing, durations, `POSIXct`/`Date` adapters.
