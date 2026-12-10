# Earth Metric Time

One clock and one calendar for the whole Earth, written in plain decimal numbers.

    2026@346.534     year 2026, day 346, 53.4% of the day elapsed — everywhere at once
    534emt           the time of day alone

- The **time** is the fraction of the UTC day that has elapsed. No hours, minutes, AM/PM, time zones or daylight saving.
- The **date** is a year and a day number. The year is the ISO 8601 week-numbering year (364 or 371 days, always
  starting on a Monday), so the day number alone gives the weekday, the week and the quarter. No months.
- It is an exact conversion of ordinary UTC time, built only from existing international standards.

`SPEC.md` is the specification, `reference/` the reference implementation, `vectors/` the shared test suite,
`libs/` the libraries for each language, `apps/` the phone, watch and widget apps, `os/` the operating-system
integrations, and `research/` the history and the adversarial review the design was tested against.

Website: https://earthmetrictime.com

Status: first draft, built in one pass. Each directory has a `STATUS.md` saying what has and has not been tested.
