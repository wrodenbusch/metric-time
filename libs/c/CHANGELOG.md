# Changelog — libemt (C)

All notable changes to the C library. Before 1.0 a minor release may change the API and ABI;
the shared library's SONAME carries major.minor (`libemt.so.0.1`) and the CMake package uses
`SameMinorVersion`.

## 0.1.0 — unreleased

First release, implementing specification 1.0 draft 7.

- Instants as `int64_t` Unix nanoseconds and, for week-years ±999 999 999, `emt_wide_t`; every
  field; all written forms of SPEC §3 with strict parsing (earliest-instant rule); checked
  arithmetic; ISO 8601 and strftime-like templates; POSIX adapters (`time_t`, `timespec`,
  `timeval`, `struct tm`); spoken English times.
- Draft 6 (SPEC §3a): 1-based labels (`iso_week`, `iso_weekday`, `quarter_number`,
  `week_of_quarter`), dates in words in six styles, strict `emt_parse_words`, and the recurrences
  `emt_nth_weekday_of_quarter`, `emt_nth_weekday_of_year`, `emt_next_quarterly`.
- Draft 7 (SPEC §3a, §3b): `dd` (deciday) and `cd` (centiday) in durations (`EMT_UNIT_DECIDAY`,
  `EMT_UNIT_CENTIDAY`, appended to `emt_unit` so earlier values are unchanged); the unit constants
  `EMT_DAY`, `EMT_DECIDAY`, `EMT_CENTIDAY`, `EMT_MILLIDAY`, `EMT_MICRODAY` (int64 nanoseconds);
  `emt_duration_words` ("2 centi", "2 centidays", `EMT_UNIT_AUTO`) and strict
  `emt_parse_duration_words`; `moon` and `day_of_moon` in `emt_fields_t` and `emt_labels_t`,
  `EMT_WORDS_MOON` ("moon 13, day 11, 2026"), read back by `emt_parse_words`.
- Pre-release review fixes: the installed CMake package exports `emt::emt` (one target, static or
  shared by `BUILD_SHARED_LIBS`) with a version file; tests only when top-level; no `-Werror` in
  library builds; SPDX headers and installed licence texts; checked Gregorian helpers; exact wide
  range in `emt_wide_valid`; version macros and `emt_version()`; `emt_parse_url_wide`;
  `EMT_ESYS`; a libFuzzer-compatible fuzz target for formatters, templates and words.
