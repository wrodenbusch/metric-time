# emt.hpp — Earth Metric Time for C++

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. `emt.hpp` is a
single header for C++17 (with `std::format` and `sys_time` support under C++20) that converts between
`<chrono>`/POSIX time and EMT and formats and strictly parses every written form of the
[specification](../../SPEC.md); it uses only 64-bit integers and the standard library.

## Install

Copy `include/emt/emt.hpp` into your project, or use CMake:

```cmake
# after `cmake --install` of this directory:
find_package(emt 0.1 REQUIRED CONFIG)
# or, without installing:
include(FetchContent)
FetchContent_Declare(emt GIT_REPOSITORY <repository URL> GIT_TAG <tag> SOURCE_SUBDIR libs/cpp)
FetchContent_MakeAvailable(emt)

target_link_libraries(your_target PRIVATE emt::emt)
```

## Example

```cpp
#include <emt/emt.hpp>

const emt::instant t = emt::parse("2026@346.534");       // strict; throws emt::error
std::cout << t << "  " << t.stamp(3) << "  " << t.time() // 2026@346.53400  2026@346.534  534emt
          << "  week-year " << t.week_year() << " day " << t.day() << '\n';
std::cout << (t + emt::millidays(250)).stamp(3) << "  " << emt::instant::now() << '\n';
// C++20:  std::format("{:.3} {:t} {:m}", t, t, t)  ->  "2026@346.534 534emt mjd61384.53400"
```

`emt::try_parse` returns `std::optional` instead of throwing. Parsing, field access and arithmetic are
`constexpr`.

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this library — use `week_year()`, and convert to and from other calendars through the
instant, never by copying the year number. Days, weeks, weekdays (`0` = Monday) and quarters all count
from 0.

## Adapters

| Type | From EMT | To EMT | Notes |
|---|---|---|---|
| `std::chrono::system_clock::time_point` | `t.to_time_point()` | `instant::from_time_point(tp)`, `instant::now()` | Any `time_point<system_clock, D>` with an integer `D`. Throws `errc::range` if `D` cannot hold the instant (nanoseconds: 1677–2262; seconds: everything). |
| `std::chrono::sys_time<D>` (C++20) | `t.to_sys_time<D>()` | `instant::from_sys_time(st)` | Same thing under its C++20 name; `sys_days` works. |
| `std::time_t` | `t.to_time_t()` (floored) | `instant::from_time_t(s)` | POSIX seconds. |
| `std::timespec` | `t.to_timespec()` (exact) | `instant::from_timespec(ts)` | |
| `std::int64_t` Unix nanoseconds | `t.unix_ns()` → `optional` | `instant::from_unix_ns(ns)` | `nullopt` outside 1677–2262. |
| decimal string of Unix nanoseconds | `t.unix_ns_string()` | `instant::from_unix_ns_string(s)` | Any instant in range. |
| `<chrono>` durations | `a - b` → `nanoseconds` | `t + d`, `t - d` | `emt::days`, `weeks`, `millidays`, `microdays`; `emt::format_duration` writes `62.5md`, `emt::parse_duration` reads it (up to ±292 years). |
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
tests/run_all.sh          # C++17 and C++20, -Wall -Wextra -Werror, ASan + UBSan, then three consumer builds
```

See [STATUS.md](STATUS.md) for exactly what has been tested.
