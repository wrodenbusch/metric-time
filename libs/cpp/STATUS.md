# Status — C++ library (`libs/cpp`)

Everything below was run on Linux x86-64 with g++ 13.3.0 (libstdc++) and CMake 3.28.3. No other
compiler, standard library or platform has been tried.

## Verified

| What | How | Result |
|---|---|---|
| Warnings | every target built with `-Wall -Wextra -Werror -Wpedantic -Wshadow -Wconversion -Wsign-conversion` | clean under `-std=c++17` and `-std=c++20` |
| Sanitizers | tests built with `-fsanitize=address,undefined -fno-sanitize-recover=undefined` | no reports. (UBSan found two real overflows during development — in `floor_mod` near `INT64_MIN` and in `to_time_point<days>` — both fixed and now covered by tests.) |
| Shared vectors, read at run time from `../../vectors/vectors.json` by a small JSON reader in `tests/json_min.hpp` (no converted copy is committed) | `tests/run_all.sh` → `ctest` | **6576 of 6576 instants pass field-for-field, 0 skipped**, under both C++17 and C++20. All 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations` and 407 `roundtrip` rows (SPEC draft 2: parsing returns the earliest nanosecond in the named interval) pass. Draft 3 duration parsing: **16 of 17 `duration_ok` pass and 1 is skipped** (123456789.123456789d does not fit `std::chrono::nanoseconds`; it is checked to be `errc::range`); all 20 `duration_bad` are rejected. About 7.6 million individual checks per standard, 0 failures. Draft 4 spoken form (`emt::spoken(534)` / `t.spoken()`): all 1000 `spoken` rows pass. Draft 5 duration rule (parsing returns the smallest magnitude inside the named interval, so format(parse(s)) == s and 14 digits of a day are exact): all 200 `duration_roundtrip` rows pass; a final combined cross-check of all ten implementations gave 164,048 answers each identical to the reference. |
| Independent calendar check (C++20 only) | same run | week-year, ISO week and weekday of all 6576 instants agree with libstdc++'s own `std::format("{:%G %V %u}")`. |
| Properties | same run | 200,000 random instants × random precision 0–18: stamp, MJD, time, clock and duration output equal the reference formulas evaluated in `unsigned __int128` (test code only; the header does not use it). |
| Compile-time evaluation | `static_assert`s in the test file | parsing, fields, arithmetic and `plus_years` are usable in constant expressions. |
| Adapters | same run | `system_clock::time_point` (ns, ms, s, 16-bit days), `time_t`, `timespec`, `std::ostream`, `std::hash`; under C++20 `sys_time`, `sys_days` and the `std::formatter` (11 format strings, 6 rejected specifications). |
| CMake package | `tests/run_all.sh` | install to a scratch prefix, then a downstream project builds and runs through `find_package(emt CONFIG)`, through `FetchContent` (local source directory) and through `add_subdirectory`. |
| Optional adapter headers | `tests/run_adapters.sh` in a container built from `debian:stable-slim` with g++ 14.2 and Debian's `libhowardhinnant-date-dev` 3.0.3, `libabsl-dev` 20240722, `libboost-date-time-dev` 1.83 and `qt6-base-dev` 6.8.2; `-Wall -Wextra -Werror`, UBSan | All five test programs pass. **C++20 `<chrono>` calendar**: 6576 of 6576 vector instants convert both ways and agree with `std::format("{:%G %V %u}")`. **Howard Hinnant's `date`**: 6576 of 6576, agreeing with its own `iso_week` calendar on every row. **Abseil**: 6576 of 6576 exact to the nanosecond; 6214 rows (years 1–9999) also agree with `absl::FormatTime("%G %V %u")`. **Boost.DateTime**: 6079 of 6576, agreeing with `week_number()` and the Thursday rule; **497 skipped** (outside Boost's years 1400–9999, checked to throw). **Qt**: 6576 of 6576 to the millisecond; `QDate::weekNumber` agrees on the ISO week for all rows and on the ISO year for the 6401 rows with week-year ≥ 1 (Qt has no year 0). |
| Command-line tool | built by CMake; run by hand and by the cross-check, also built with ASan+UBSan and cross-checked (231,688 answers, seed 5) | works |
| Cross-language | `python3 tests/crosscheck.py` (seeds 1 and 2, 300,000 cases each) | 493,199 + 493,487 answers identical to `reference/emt_ref.py`, including about 107,000 strings per run that must be rejected; stamps formatted by the Rust tool parse identically in C++, and C++'s in Go. |

Timing (`tools/bench.cpp`, `-O2`, shared machine, indicative only): `fields` 12 ns, `stamp(5)` 60 ns,
`try_parse` 35 ns.

## Not verified

- Adapter headers: only the Debian package versions listed above; Qt 5, Boost built with nanosecond `ptime`, Abseil LTS releases other than 20240722 and MSVC/Clang are untried. Two library quirks met while testing, neither in this code: `absl::FormatTime("%G")` does not zero-pad years below 1000, and `QDateTime::toSecsSinceEpoch()` truncates toward zero before 1970 (the tests compare milliseconds instead).

- **Clang, MSVC, libc++ and the Microsoft STL have never compiled this header.** It avoids `__int128`
  and compiler builtins on purpose, and the CMake file has an MSVC warning set, but that is untested.
  `instant::min()` / `max()` will collide with the `min`/`max` macros of `<windows.h>` unless
  `NOMINMAX` is defined.
- No coverage-guided fuzzing: libFuzzer needs clang, which is not installed. The mutation-based
  cross-check under ASan/UBSan is the substitute.
- `FetchContent` was tested with a local source directory, not with a Git URL (the repository has no
  public remote), so the `GIT_REPOSITORY … SOURCE_SUBDIR libs/cpp` snippet in the README is untested.
- 32-bit platforms and platforms where `time_t` is 32 bits were not tested.
- C++23 and later language modes were not tested.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; beyond that parsing fails with `errc::range`.
- Formatting precision is limited to 0–18 fraction digits (the reference accepts any number).

## Licence

The owner has not chosen a licence. There is no LICENSE file and the header carries no licence
notice; treat it as all rights reserved until one is added.
