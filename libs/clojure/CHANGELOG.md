# Changelog

## 0.1.0 — unreleased

Initial release: functions over the Java library `org.earthmetrictime/emt` 0.1.0 for specification
1.0-draft7. Includes stamps and every written form, strict parsing, durations, the 1-based display labels,
dates in words, recurrences, and the `#emt/instant` tagged literal.

Draft 7 additions: decidays (`:dd`) and centidays (`:cd`) in `format-duration` and `parse-duration`; the
constants `DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY`; `duration-words` ("2 centi", "2 centidays")
and `parse-duration-words`; `moon` and `day-of-moon` (also in `labels`) and the `:moon` style of `words`
("moon 13, day 11, 2026"), read back by `parse-words`.
