# libemt — Earth Metric Time for C

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere
on Earth: a week-year, a day number and the fraction of the day elapsed, `2026@346.534`. `libemt`
is the C99 library for it: no dependencies, no allocation, no floating point, and it passes the
project's shared test vectors.

## Install

    make                       # build/libemt.a, build/libemt.so.0.1.0, build/emt.pc
    make check                 # vectors, API tests, sanitizers, fuzz
    make install PREFIX=/usr/local        # DESTDIR= is honoured

or with CMake (targets `emt::emt` and `emt::emt_static`):

    cmake -S . -B build-cmake && cmake --build build-cmake && ctest --test-dir build-cmake
    cmake --install build-cmake

Then `cc prog.c $(pkg-config --cflags --libs emt)`. The two source files can also simply be
dropped into a project: `src/emt.c` (the core, C99 only) and `src/emt_adapters.c` (POSIX types).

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
    return 0;
}
```

## The year is `week_year`, not the Gregorian year

EMT's year number is the ISO week-numbering year. It differs from the Gregorian year on a few
days around most New Years: 1 January 2027 is `2026@368`. That is why nothing in this library is
called plain `year`: the field is `week_year`, and `struct tm`'s `tm_year` (Gregorian) is never
copied into it. Convert through the instant, always. Days, weeks, weekdays (0 = Monday) and
quarters count from 0; quarter 4 means the leap week (days 364–370 of a long year).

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
  `weekday`, `week`, `quarter`, `leap_week`, `long_year`, `mjd_day`.
- Calendar: `emt_year_start`, `emt_year_length`, `emt_is_long_year`.
- Format (into your buffer; `EMT_BUFSIZE` always suffices; fractions are truncated, never rounded):
  `emt_format_stamp` `2026@346.53412`, `emt_format_date` `2026@346`, `emt_format_time` `534emt`,
  `emt_format_clock` `.534`, `emt_format_short` `@346.534`, `emt_format_mjd` `mjd61384.53412`,
  `emt_format_restricted` `2026emt346.534`, `emt_format_url` `2026%40346.534`,
  `emt_format_template` (strftime-like, see `emt.h`), `emt_format_iso8601` for interchange.
- Parse (strict): `emt_parse` (stamp, restricted, day count), `emt_parse_url`, `emt_parse_time`.
  A written value names an interval; parsing returns the earliest nanosecond inside it, so
  `format(parse(s), p) == s` always and **14 or more fraction digits carry a nanosecond exactly**.
  A stamp with fewer digits is a reading, not a lossless encoding: store the `int64_t` (or 14+
  digits) when nothing may be lost.
  The short stamp and the clock face are display-only and are never parsed.
- Arithmetic: `emt_add_ns`, `emt_add_days`, `emt_add_weeks`, `emt_diff_ns` (checked),
  `emt_plus_years` / `emt_add_years` with `EMT_CLAMP` or `EMT_REJECT` for leap-week days.
- Durations: `emt_format_duration` (`0.062d`, `62.5md`, `62500ud`; always `ud`, never `µd`) and
  `emt_parse_duration` (accepts `µd` too).
- Spoken English: `emt_spoken(buf, size, 534)` gives `five thirty-four E M T`; `%v` in templates.
- Every one of these has a `_wide` twin for the extended range.

Stamps look like e-mail addresses and like `user@host`. Do not auto-link them, do not pass them to
tools that take `user@host`, and use `emt_format_url` inside URLs (SPEC §4).

See `STATUS.md` for exactly what has been verified.
