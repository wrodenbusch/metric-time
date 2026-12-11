# libemt — Earth Metric Time for C

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere
on Earth: a week-year, a day number and the fraction of the day elapsed, `2026@346.534`. `libemt`
is the C99 library for it: no dependencies, no allocation, no floating point, and it passes the
project's shared test vectors.

## Install

libemt is **not yet published** to any package manager; build it from source:

    make                       # build/libemt.a, build/libemt.so.0.1.0 (SONAME libemt.so.0.1), build/emt.pc
    make check                 # vectors, API tests, sanitizers, fuzz, version consistency
    make install PREFIX=/usr/local        # DESTDIR= is honoured; licences go to share/licenses/emt

or with CMake. It builds one library, static by default, shared with `-DBUILD_SHARED_LIBS=ON`:

    cmake -S . -B build-cmake && cmake --build build-cmake && ctest --test-dir build-cmake
    cmake --install build-cmake

and a CMake project then uses it with

    find_package(emt 0.1 REQUIRED)
    target_link_libraries(app PRIVATE emt::emt)

`emt::emt` also works after `add_subdirectory(libemt)` or `FetchContent`; the tests are then not
built (they need Python and this repository's `vectors/`; turn them on with `-DEMT_BUILD_TESTS=ON`).
The library is built without `-Werror`; `-DEMT_WERROR=ON` (or `make check`) adds it.

Then `cc prog.c $(pkg-config --cflags --libs emt)`. The two source files can also simply be
dropped into a project: `src/emt.c` (the core, C99 only) and `src/emt_adapters.c` (POSIX types).

Once it is published, these are the commands that will work (**not yet: there is no vcpkg port
or Conan recipe yet**):

    vcpkg install emt                     # not yet published
    conan install --requires=emt/0.1.0    # not yet published

## Example

```c
#include <emt.h>
#include <emt_adapters.h>
#include <stdio.h>

int main(void) {
    char buf[EMT_BUFSIZE];
    int64_t now, later;
    emt_now(&now);                                   /* Unix nanoseconds */
    emt_format_stamp(buf, sizeof buf, now, 3);       /* "2026@346.534" */
    puts(buf);
    emt_parse("2026@346.534", &later);               /* start of that milliday */
    emt_format_template(buf, sizeof buf, "%A, day %D, %T", later);
    puts(buf);                                       /* "Thursday, day 346, 534emt" */
    emt_format_words(buf, sizeof buf, later, EMT_WORDS_QUARTER);
    puts(buf);                                       /* "the 11th Thursday of Q4 2026" */
    emt_format_words(buf, sizeof buf, later, EMT_WORDS_MOON);
    puts(buf);                                       /* "moon 13, day 11, 2026" */
    emt_add_ns(later, 2 * EMT_CENTIDAY, &later);     /* or emt_parse_duration("2cd", &d) */
    emt_duration_words(buf, sizeof buf, 2 * EMT_CENTIDAY, EMT_UNIT_AUTO, EMT_DURATION_SHORT, 0);
    puts(buf);                                       /* "2 centi" */
    return 0;
}
```

## The year is `week_year`, not the Gregorian year

EMT's year number is the ISO week-numbering year. It differs from the Gregorian year on a few
days around most New Years: 1 January 2027 is `2026@368`. That is why nothing in this library is
called plain `year`: the field is `week_year`, and `struct tm`'s `tm_year` (Gregorian) is never
copied into it. Convert through the instant, always.

Days count from 0 (a day number is a measurement: days elapsed). Weeks, weekdays and quarters are
labels and, for people, count from 1: `emt_fields_t` carries `iso_week` (1–53), `iso_weekday`
(1 = Monday), `quarter_number` (1–4) and `week_of_quarter` (1–13), and a display reads
`Thursday · week 50 · Q4`. The leap week (days 364–370 of a long year) has no quarter: there
`quarter_number` and `week_of_quarter` are 0. The 0-based `week`, `weekday` and `quarter` fields
stay for arithmetic (`quarter` is 4 in the leap week); do not show them as week or quarter numbers.

## Instants and range

| Type | What it is | Range | Outside it |
|---|---|---|---|
| `int64_t` nanoseconds since the Unix epoch | the everyday instant | `1677@260.00883` to `2262@102.99116` (1677-09-21 to 2262-04-11); every `int64_t` is valid | functions return `EMT_ERANGE`; nothing wraps or saturates |
| `emt_wide_t { unix_day, ns_of_day }` | extended range, same resolution | week-years −999 999 999 to 999 999 999 | `EMT_ERANGE` |

The reference implementation has unbounded integers; this library does not. A well-formed stamp
beyond the wide range (a ten-digit year) is reported as `EMT_ERANGE`, not as a syntax error.

## Adapters (`emt_adapters.h`)

Every adapter goes through the instant.

| Platform type | Resolution | From | To | Notes |
|---|---|---|---|---|
| `time_t` | 1 s | `emt_from_time_t` | `emt_to_time_t` | to: floors toward −∞; `EMT_ERANGE` on a 32-bit `time_t` that cannot hold it |
| `struct timespec` | 1 ns | `emt_from_timespec` | `emt_to_timespec` | exact; `EMT_ERANGE` beyond ±292 years from 1970 |
| `struct timeval` | 1 µs | `emt_from_timeval` | `emt_to_timeval` | to: truncates to the microsecond |
| `struct tm` (UTC) | 1 s | `emt_from_tm_utc` | `emt_to_tm_utc` | like `timegm`/`gmtime_r`, without needing either; `tm_year` is Gregorian |
| the system clock | — | `emt_now` | — | `CLOCK_REALTIME` |

Local-time `struct tm` values are deliberately not accepted: EMT never takes a location as input.
Convert them to an instant with `mktime` first.

## API in one screen

- Fields: `emt_fields_from_unix_ns`, `emt_fields_to_unix_ns` → `week_year`, `day`, `ns_of_day`,
  `weekday`, `week`, `quarter`, `leap_week`, `long_year`, `mjd_day`, and the 1-based labels
  `iso_week`, `iso_weekday`, `quarter_number`, `week_of_quarter`. `emt_labels(week_year, day, &l)`
  gives the labels (and the weekday name) for a day number.
- Calendar: `emt_year_start`, `emt_year_length`, `emt_is_long_year`.
- Format (into your buffer; `EMT_BUFSIZE` always suffices; fractions are truncated, never rounded):
  `emt_format_stamp` `2026@346.53412`, `emt_format_date` `2026@346`, `emt_format_time` `534emt`,
  `emt_format_clock` `.534`, `emt_format_short` `@346.534`, `emt_format_mjd` `mjd61384.53412`,
  `emt_format_restricted` `2026emt346.534`, `emt_format_url` `2026%40346.534`,
  `emt_format_template` (strftime-like, see `emt.h`; `%V %i %q %k` are the 1-based labels and
  `%P` the display line), `emt_format_iso8601` for interchange.
- Dates in words (English, exactly the specification's wording), `emt_words(buf, size, week_year,
  day, style)` or `emt_format_words(buf, size, unix_ns, style)`:

  | Style | 2026@346 | In the leap week (2026@366) |
  |---|---|---|
  | `EMT_WORDS_DAY` | `2026 day 346` | `2026 day 366` |
  | `EMT_WORDS_QUARTER` | `the 11th Thursday of Q4 2026` | `leap Wednesday 2026` |
  | `EMT_WORDS_SEASON` | `the 11th Thursday of Fall 2026` | `leap Wednesday 2026` |
  | `EMT_WORDS_YEAR` | `the 50th Thursday of 2026` | `the 53rd Wednesday of 2026` |
  | `EMT_WORDS_WEEK` | `Thursday of week 50, 2026` | `Wednesday of week 53, 2026` |
  | `EMT_WORDS_DISPLAY` | `Thursday · week 50 · Q4` | `Wednesday · leap week` |
  | `EMT_WORDS_MOON` | `moon 13, day 11, 2026` | `leap Wednesday 2026` |

  `emt_parse_words` reads the first five strictly (exact casing and spacing, the right ordinal
  suffix, `Autumn` as well as `Fall`) and returns `week_year` and `day`. Season names are for
  casual use; schedules and software should say Q1–Q4. The display line uses U+00B7 in UTF-8.
- Recurrences: `emt_nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday, &day)`
  (n = 1…13, or −1…−13 from the end), `emt_nth_weekday_of_year`, and
  `emt_next_quarterly(after, n, iso_weekday, &next)`, the start of the next "nth weekday of the
  quarter" strictly after an instant. "Every third Monday of the quarter" is days 014, 105, 196
  and 287 of every week-year.
- Parse (strict): `emt_parse` (stamp, restricted, day count), `emt_parse_url`, `emt_parse_time`.
  A written value names an interval; parsing returns the earliest nanosecond inside it, so
  `format(parse(s), p) == s` always and **14 or more fraction digits carry a nanosecond exactly**.
  A stamp with fewer digits is a reading, not a lossless encoding: store the `int64_t` (or 14+
  digits) when nothing may be lost.
  The short stamp and the clock face are display-only and are never parsed.
- Arithmetic: `emt_add_ns`, `emt_add_days`, `emt_add_weeks`, `emt_diff_ns` (checked),
  `emt_plus_years` / `emt_add_years` with `EMT_CLAMP` or `EMT_REJECT` for leap-week days.
- Moons (optional, draft 7): `emt_fields_t` and `emt_labels_t` carry `moon` (1–13) and
  `day_of_moon` (1–28), 0 in the leap week; every moon begins on a Monday. Quarters stay the
  primary division, and the two are never mixed in one date.
- Units of duration (SPEC §3b), as `int64_t` nanoseconds: `EMT_DAY`, `EMT_DECIDAY` (2 h 24 min,
  "deci"), `EMT_CENTIDAY` (14 min 24 s, "centi"), `EMT_MILLIDAY` (86.4 s, "milli") and
  `EMT_MICRODAY` (0.0864 s, "micro"). A clock reads digit by digit: `.534` is 5 deci, 3 centi,
  4 milli.
- Durations: `emt_format_duration` (`0.062d`, `2.083cd`, `62.5md`, `62500ud`; units `d`, `dd`,
  `cd`, `md`, `ud`, always `ud`, never `µd`) and `emt_parse_duration` (accepts `µd` too).
  In words, `emt_duration_words(buf, size, ns, unit, style, precision)`: `EMT_DURATION_SHORT`
  gives `2 centi`, `1 deci`, `0.5 days` (the short names have no plural), `EMT_DURATION_FORMAL`
  gives `2 centidays`; `EMT_UNIT_AUTO` picks the largest unit holding one whole (30 minutes is
  `2 centi`); the singular only for exactly 1 or −1. `emt_parse_duration_words` reads both back
  strictly.
- Spoken English: `emt_spoken(buf, size, 534)` gives `five thirty-four E M T`; `%v` in templates.
- The extended range: `emt_fields_from_wide`/`emt_fields_to_wide`, `emt_format_wide`,
  `emt_format_template_wide`, `emt_format_iso8601_wide`, `emt_format_words_wide`,
  `emt_parse_wide`, `emt_parse_url_wide`, `emt_wide_add_days`, `emt_wide_add_ns`,
  `emt_wide_add_years` and `emt_next_quarterly_wide`. The other functions take `int64_t`
  nanoseconds only (there is, for example, no `emt_format_stamp_wide`: use
  `emt_format_wide(buf, size, EMT_FORM_STAMP, t, p)`).
- Version: `EMT_VERSION_MAJOR`/`MINOR`/`PATCH`/`NUMBER` and `EMT_VERSION_STRING` for the header,
  `emt_version()` for the library actually linked. During 0.x a minor release may change the
  ABI, so the shared library's SONAME carries major.minor (`libemt.so.0.1`).

Stamps look like e-mail addresses and like `user@host`. Do not auto-link them, do not pass them to
tools that take `user@host`, and use `emt_format_url` inside URLs (SPEC §4).

See `STATUS.md` for exactly what has been verified.

## Licence

Dual-licensed under the MIT licence or the Apache License 2.0, at your option
(`SPDX-License-Identifier: MIT OR Apache-2.0`): see [`LICENSE-MIT`](LICENSE-MIT) and
[`LICENSE-APACHE`](LICENSE-APACHE). Both are installed to `share/licenses/emt/` by `make install`
and `cmake --install`. Source: https://github.com/wrodenbusch/metric-time; website:
https://earthmetrictime.org; bugs: https://github.com/wrodenbusch/metric-time/issues
