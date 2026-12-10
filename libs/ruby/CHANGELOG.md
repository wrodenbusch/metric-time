# Changelog

All notable changes to the `earthmetrictime` gem. Versions follow Semantic Versioning; the
specification version each release implements is `EarthMetricTime::SPEC_VERSION`.

## 0.1.0 (unreleased)

First release, implementing Earth Metric Time SPEC 1.0 draft 6.

- `Instant`: integer-nanosecond instant with the EMT fields (`week_year`, `day`, `week`,
  `weekday`, `quarter`, all 0-based) and the 1-based display labels (`iso_week`, `iso_weekday`,
  `quarter_number`, `week_of_quarter`, `weekday_name`).
- Written forms: stamp, restricted, URL, short, time, clock, MJD; strict parsing that returns the
  earliest instant inside the written interval.
- Dates in words (`Instant#words`, styles `:quarter`, `:season`, `:year`, `:week`, `:day`,
  `:display`) and their strict reading (`EarthMetricTime.parse_words`).
- Recurrences: `nth_weekday_of_quarter`, `nth_weekday_of_year`, `next_quarterly`.
- `Duration` with strict parsing and formatting in d, md and ud; the spoken English form.
- Conversions to and from `Time`, `Date`, `DateTime`; opt-in refinements, core extension and
  ActiveSupport integration; the `:emt_instant` ActiveModel/ActiveRecord attribute type.
- Dual-licensed MIT OR Apache-2.0.
