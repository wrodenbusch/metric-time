# Changelog — emt.hpp (C++)

All notable changes to the C++ library. The project follows semantic versioning; before 1.0 a
minor release may change the API (the CMake package uses `SameMinorVersion`).

## 0.1.0 — unreleased

First release, implementing specification 1.0 draft 7.

- Draft 7 (SPEC §3b and §3a): decidays (`dd`) and centidays (`cd`) in `format_duration` and
  `parse_duration`; unit constants `emt::DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` and the
  `<chrono>` types `emt::decidays`, `emt::centidays`; the `emt::units` table; durations in words
  (`duration_words`, everyday "2 centi" and formal "2 centidays", automatic unit) and strict
  `parse_duration_words`; optional four-week moons (`moon`, `day_of_moon`, the `moon` words style,
  read back by `parse_words`); `EMT_SPEC_VERSION` is `"1.0-draft7"`.

- `emt::instant`: conversion to and from `<chrono>`, `time_t`, `timespec` and Unix nanoseconds
  (as `int64_t` or a decimal string of any size); every EMT field; all written forms of SPEC §3
  with strict parsing; durations in days, decidays, centidays, millidays and microdays; spoken English times.
- Draft 6 (SPEC §3a): 1-based display labels (`iso_week`, `iso_weekday`, `quarter_number`,
  `week_of_quarter`, `weekday_name`), dates in words in six styles, strict `parse_words`, and the
  recurrences `nth_weekday_of_quarter`, `nth_weekday_of_year`, `next_quarterly`.
- `instant ± duration` accepts any integer `<chrono>` duration and is exact for any count:
  `t + emt::days(200000)` no longer overflows on the way to nanoseconds (it silently wrapped in
  pre-release builds). `format_duration` likewise takes any duration.
- `to_time_point` / `from_time_point` are exact up to the last representable nanosecond.
- `to_time_t` throws `errc::range` where a 32-bit `time_t` cannot hold the instant.
- MSVC: C++20 features are detected through `_MSVC_LANG`; `instant::min`/`max` are safe against
  `<windows.h>` macros when `NOMINMAX` is defined, or written `(instant::min)()`.
- Packaging: licence texts installed; warnings-as-errors and sanitizers opt-in; the command-line
  tool is installed only with `EMT_INSTALL_TOOLS`.
- Optional adapter headers for the C++20 calendar, Howard Hinnant's `date`, Abseil,
  Boost.DateTime and Qt 6.
