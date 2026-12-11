# emt.hpp — Earth Metric Time for C++

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. `emt.hpp` is a
single header for C++17 (with `std::format` and `sys_time` support under C++20) that converts between
`<chrono>`/POSIX time and EMT and formats and strictly parses every written form of the
[specification](../../SPEC.md); it uses only 64-bit integers and the standard library.

## Install

Not yet published: there is no release tag and no vcpkg or Conan port yet. Today, copy
`include/emt/emt.hpp` into your project (it carries its licence line), or build from a checkout:

```sh
cmake -S libs/cpp -B build && cmake --install build --prefix /your/prefix
```

```cmake
find_package(emt 0.1 REQUIRED CONFIG)          # after cmake --install
target_link_libraries(your_target PRIVATE emt::emt)
```

Once the first release is tagged, this will work without a checkout (the tag name is not chosen
yet; `cpp-v0.1.0` is a placeholder):

```cmake
include(FetchContent)
FetchContent_Declare(emt
  GIT_REPOSITORY https://github.com/wrodenbusch/metric-time.git
  GIT_TAG        cpp-v0.1.0   # TODO(owner): placeholder until the first release is tagged
  SOURCE_SUBDIR  libs/cpp)
FetchContent_MakeAvailable(emt)
target_link_libraries(your_target PRIVATE emt::emt)
```

## Example

```cpp
#include <emt/emt.hpp>
#include <iostream>

const emt::instant t = emt::parse("2026@346.534");           // strict; throws emt::error
std::cout << t.stamp(3) << "  " << t.time() << "  "          // 2026@346.534  534emt
          << t.words(emt::words_style::display) << '\n';     // Thursday · week 50 · Q4
std::cout << t.words() << '\n';                              // the 11th Thursday of Q4 2026
std::cout << (t + emt::days(200000)).stamp(3) << '\n';       // 2574@188.534
// C++20:  std::format("{:.3} {:t} {:m}", t, t, t)  ->  "2026@346.534 534emt mjd61384.53400"
```

`emt::try_parse` returns `std::optional` instead of throwing. Parsing, field access and arithmetic are
`constexpr`.

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this library — use `week_year()`, and convert to and from other calendars through the
instant, never by copying the year number.

Days count from 0 (day 346 is the 347th day). For arithmetic, `week()`, `weekday()` (`0` = Monday) and
`quarter()` count from 0 too; for display use the 1-based labels below.

## Weeks, quarters and dates in words

| Accessor | 2026@346 | Range |
|---|---|---|
| `t.iso_week()` | 50 | 1–53, the ISO 8601 week number |
| `t.iso_weekday()` | 4 | 1 = Monday … 7 = Sunday |
| `t.quarter_number()` | 4 | `std::optional<int>`, 1–4; empty in the leap week (days 364–370) |
| `t.week_of_quarter()` | 11 | `std::optional<int>`, 1–13; empty in the leap week |
| `t.weekday_name()` | `"Thursday"` | |
| `t.moon()` | 13 | `std::optional<int>`, 1–13, four-week moons (optional labels); empty in the leap week |
| `t.day_of_moon()` | 11 | `std::optional<int>`, 1–28; every moon begins on a Monday |
| `t.labels()` / `emt::labels_of(week_year, day)` | all of the above | |

`t.words(style)` or `emt::words(week_year, day, style)` writes the day out in English:

| `emt::words_style` | 2026@346 | 2026@368 (leap week) |
|---|---|---|
| `day` | `2026 day 346` | `2026 day 368` |
| `quarter` (default) | `the 11th Thursday of Q4 2026` | `leap Friday 2026` |
| `season` | `the 11th Thursday of Fall 2026` | `leap Friday 2026` |
| `year` | `the 50th Thursday of 2026` | `the 53rd Friday of 2026` |
| `week` | `Thursday of week 50, 2026` | `Friday of week 53, 2026` |
| `display` | `Thursday · week 50 · Q4` | `Friday · leap week` |
| `moon` | `moon 13, day 11, 2026` | `leap Friday 2026` |

`emt::parse_words(s)` (or `try_parse_words`, which returns `std::optional`) reads every form but
`display` back into an `emt::calendar_day{week_year, day}`, strictly: exact casing and spacing, the
right ordinal suffix, "Autumn" accepted for "Fall". Seasons are names for quarters (Q2 begins near
1 April), not astronomical seasons; use Q1–Q4 in schedules and software.

Moons are an optional month-sized label ("rent is due on day 1 of each moon"); quarters stay the
primary division, and the two never mix in one written date.

Recurrences: `emt::nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday)` (n = 1…13, or
−1…−13 from the end) and `emt::nth_weekday_of_year(week_year, n, iso_weekday)` return a day number;
`emt::next_quarterly(t, n, iso_weekday)` is the start of the next such day strictly after `t`
("every third Monday of the quarter" is days 014, 105, 196, 287 in every year).

## Units of duration

| Constant (`std::chrono::nanoseconds`) | `<chrono>` type | Symbol | Formal name | Everyday name | Size |
|---|---|---|---|---|---|
| `emt::DAY` | `emt::days` | `d` | day | day | 24 h |
| `emt::DECIDAY` | `emt::decidays` | `dd` | deciday | deci | 2 h 24 min |
| `emt::CENTIDAY` | `emt::centidays` | `cd` | centiday | centi | 14 min 24 s |
| `emt::MILLIDAY` | `emt::millidays` | `md` | milliday | milli | 86.4 s |
| `emt::MICRODAY` | `emt::microdays` | `ud` (`µd` read too) | microday | micro | 0.0864 s |

```cpp
emt::parse_duration("2cd") == 2 * emt::CENTIDAY;                          // true
emt::format_duration(std::chrono::minutes(30), emt::unit::cd, 2);         // "2.08cd"
emt::duration_words(std::chrono::minutes(30));                            // "2 centi"
emt::duration_words(std::chrono::minutes(30), emt::unit::cd,
                    emt::duration_style::formal);                         // "2 centidays"
emt::parse_duration_words("1 deci") == emt::DECIDAY;                      // true
```

`duration_words` writes the number exactly as `format_duration` would (truncated, `precision` decimals,
default 0); with no unit it picks the largest one the duration holds at least once (3 hours is
"1 deci", 36 hours "1 day"). The everyday style (the spec's "short") says deci, centi, milli, micro with
no plural; the formal style says decidays, centidays, …; the singular is used only for exactly 1 or −1.
`emt::units` lists all five with their symbols and names. A clock reads digit by digit: `.534` is
5 deci, 3 centi, 4 milli.

## Adapters

| Type | From EMT | To EMT | Notes |
|---|---|---|---|
| `std::chrono::system_clock::time_point` | `t.to_time_point()` | `instant::from_time_point(tp)`, `instant::now()` | Any `time_point<system_clock, D>` with an integer `D`. Throws `errc::range` if `D` cannot hold the instant (nanoseconds: 1677–2262; seconds: everything). |
| `std::chrono::sys_time<D>` (C++20) | `t.to_sys_time<D>()` | `instant::from_sys_time(st)` | Same thing under its C++20 name; `sys_days` works. |
| `std::time_t` | `t.to_time_t()` (floored) | `instant::from_time_t(s)` | POSIX seconds. Where `time_t` is 32 bits, instants it cannot hold (after 2038) throw `errc::range`. |
| `std::timespec` | `t.to_timespec()` (exact) | `instant::from_timespec(ts)` | |
| `std::int64_t` Unix nanoseconds | `t.unix_ns()` → `optional` | `instant::from_unix_ns(ns)` | `nullopt` outside 1677–2262. |
| decimal string of Unix nanoseconds | `t.unix_ns_string()` | `instant::from_unix_ns_string(s)` | Any instant in range. |
| `<chrono>` durations | `a - b` → `nanoseconds` | `t + d`, `t - d` | Any integer duration: `emt::days`, `weeks`, `decidays`, `centidays`, `millidays`, `microdays`, `std::chrono::hours`, … Exact for any count (`t + emt::days(200000)` does not pass through int64 nanoseconds). `emt::format_duration` writes `62.5md` or `2.08cd` for any duration; `emt::parse_duration` reads it (up to ±292 years). |
| `std::ostream` | `os << t` | — | The stamp with 5 fraction digits. |
| `std::format` (C++20) | `{}`, `{:.3}`, `{:t}`, `{:m}`, … | — | `[.precision][s d r u h t c m]`, see the header. |
| `std::hash` | yes | — | Usable in unordered containers. |

### Optional adapter headers

Each is a separate header that you include only if you use that library; `emt.hpp` needs none of them.

| Library | Header | Functions | Notes |
|---|---|---|---|
| C++20 `<chrono>` calendar | `emt/chrono_calendar.hpp` | `to_ymd`, `from_ymd`, `to_sys_days`, `to_weekday` | `std::chrono::year` holds −32767…32767; `constexpr`. |
| Howard Hinnant's `date` | `emt/date.hpp` | `to_date_ymd`, `from_date_ymd`, `to_iso_week`, `from_iso_week` | `iso_week::year_weeknum_weekday` is the EMT calendar (`weeknum = week + 1`). |
| Abseil | `emt/absl.hpp` | `to_absl`, `from_absl` for `absl::Time` and `absl::Duration` | Exact to the nanosecond over the whole range; quarter-nanosecond ticks are floored. Link `absl::time`. |
| Boost.DateTime | `emt/boost.hpp` | `to_ptime`, `from_ptime`, `to_boost_date`, `from_boost_date` | Years 1400–9999; microseconds by default (floored). |
| Qt 6 Core | `emt/qt.hpp` | `to_qdatetime`, `from_qdatetime`, `to_qdate`, `from_qdate`, `to_qstring`, `from_qstring` | Milliseconds (floored); the result is in UTC. |

All of them go through the instant, so `week_year()` and the other library's Gregorian year can differ.

Floating-point time points are rejected at compile time: EMT instants are never carried as binary
floating point.

**Exactness.** A stamp names an interval, and parsing returns the earliest nanosecond inside it. With
14 or more fraction digits that is the original instant, so `emt::parse(t.stamp(18)) == t`; shorter
stamps (`t.stamp(3)`) are readings and parse to the start of the millidays they name.

### Portability notes

- `emt::days` and `emt::weeks` use `int64_t` counts. With libc++ or the Microsoft STL they are distinct
  types from `std::chrono::days`/`weeks`, so `using namespace std::chrono; using namespace emt;` makes
  `days` ambiguous; qualify one of them.
- `<windows.h>` defines `min` and `max` macros. Define `NOMINMAX`, or write `(emt::instant::min)()`.
- MSVC: the header reads `_MSVC_LANG`, so C++20 features are enabled with `/std:c++20` even without
  `/Zc:__cplusplus` (the CMake target adds that flag for you).

## Range and representation

`emt::instant` holds a Unix day number and the nanoseconds of that day in two `int64_t`, so it is not
limited to the 1677–2262 range of 64-bit nanoseconds: it covers week-years −999,999,999 to
999,999,999 without `__int128`. Out-of-range arithmetic throws `emt::error` with `errc::range`; it
never wraps. Formatting takes 0–18 fraction digits and truncates, never rounds.

## Spoken form

`emt::spoken(534)` / `t.spoken()` gives the English reading, "five thirty-four E M T" (SPEC §3).

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host` and e-mail validators accept it. Check `emt::is_stamp(s)`
before classifying text as an address, host or mention, never auto-link a stamp, and in URLs use
`t.url(3)` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@` is
forbidden use `t.restricted(3)` (`2026emt346.534`) and nothing else.

## Building and testing

```sh
tests/run_all.sh          # C++17 and C++20, -Wall -Wextra -Werror, ASan + UBSan, then install and three consumer builds
```

A plain `cmake` configure is packager-friendly: warnings are not errors (`EMT_WERROR`), sanitizers are
off (`EMT_SANITIZE`), the command-line tool is not installed (`EMT_INSTALL_TOOLS`), and the tests are
skipped with a warning if the shared vectors (outside `libs/cpp`) are missing.

See [STATUS.md](STATUS.md) for exactly what has been tested, and [CHANGELOG.md](CHANGELOG.md).

## Licence

Licensed under either of [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE) at your option
(`SPDX-License-Identifier: MIT OR Apache-2.0`). Both texts are installed to `share/doc/emt`.

Project: <https://earthmetrictime.org> · Source and issues: <https://github.com/wrodenbusch/metric-time>
