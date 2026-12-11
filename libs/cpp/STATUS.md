# Status — C++ library (`libs/cpp`)

The C++ library implements specification draft 7 and passes every section of the shared vectors,
including the draft-7 units of duration, durations in words and moons, under C++17 and C++20 with
g++ 13.3 on Linux x86-64 (about 9.5 million checks per standard, 0 failures) and under g++ 14.2 on
32-bit Debian i386; 598,006 cross-checked answers are identical to the reference. Clang, MSVC, libc++ and the Microsoft
STL have never compiled it. It is not yet published: there is no release tag and no vcpkg or Conan port.

Main runs: Linux x86-64, g++ 13.3.0 (libstdc++), CMake 3.28.3. Extra runs in containers:
g++ 14.2 on `debian:stable-slim` (adapter libraries) and on `i386/debian:stable-slim` (32-bit
`time_t` and `size_t`).

## Verified

| What | How | Result |
|---|---|---|
| Warnings | `tests/run_all.sh` builds every target with `-Wall -Wextra -Wpedantic -Wshadow -Wconversion -Wsign-conversion` and `EMT_WERROR=ON` | clean under `-std=c++17` and `-std=c++20`, on x86-64 and on i386 |
| Sanitizers | tests built with `-fsanitize=address,undefined -fno-sanitize-recover=undefined` (`EMT_SANITIZE=ON`) | no reports. UBSan has found four real overflows over the library's life, all fixed and covered by tests: `floor_mod` near `INT64_MIN`, `to_time_point<days>`, `from_time_point` at `INT64_MIN` nanoseconds, and `instant + emt::days(n)` beyond 292 years (see below). |
| Shared vectors, read at run time from `../../vectors/vectors.json` (spec_version `1.0-draft7`, asserted equal to `EMT_SPEC_VERSION`) by `tests/json_min.hpp`; no copy is committed | `tests/run_all.sh` → `ctest` | **6576 of 6576 instants pass field-for-field, 0 skipped**, under both standards. All 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 26 `duration_bad`, 200 `duration_roundtrip` and 1000 `spoken` rows pass. **26 of 27 `duration_ok` pass (including `1dd`, `2cd`) and 1 is skipped** (123456789.123456789d does not fit `std::chrono::nanoseconds`; checked to be `errc::range`). C++17: 9,497,819 checks; C++20: 9,510,993; 0 failures. |
| Draft 6 (SPEC §3a) | same run | **All 377 `words` rows**: the six labels and all six styles written exactly, and every style but `display` read back to the same day. **All 17 `words_bad` rejected.** **All 60 `recur_quarter`, 25 `recur_year` and 60 `next_quarterly` rows.** Also every day of week-years 2025, 2026, −1, 0, 12345 and both range ends round-trips through all five readable styles, and about 50 further malformed strings are rejected with the right error kind. |
| Draft 7 (SPEC §3b, moons in §3a) | same run | **All 5 `units`** (names, symbols, nanoseconds of `emt::DAY` … `emt::MICRODAY` and the `emt::units` table). **All 52 `duration_units` rows**: formatting in `dd` at 0/3/13 and `cd` at 0/2/12 digits, and reading each back (312 cells). **All 50 `duration_words` rows** (700 cells: auto, every unit, both styles, several precisions), each also read back to a value that writes the same text. **All 19 `duration_words_ok`, all 24 `duration_words_bad` rejected.** **All 377 `moons` rows** (labels, `moon` style, read back) and **all 14 `moons_bad` rejected**; every day of seven week-years round-trips through the `moon` style. The 128-bit property test now formats and parses `dd` and `cd` too. |
| Exact duration arithmetic (review B1) | same run | `instant ± d` and `format_duration(d)` for any integer `<chrono>` duration. 16 duration types (nanoseconds to Gregorian years, sub-nanosecond, 16/32/64-bit and unsigned counts) × 20,000 random counts, in both directions, agree with exact 128-bit arithmetic, including every out-of-range case throwing `errc::range`. `t + emt::days(200000)` is `2574@188.534` (it wrapped to `1989@352.551` before). |
| 32-bit platform | main test file on `i386/debian:stable-slim`, g++ 14.2, `-Werror -Wconversion`, UBSan | passes under C++17 (342,329 checks) and C++20 (355,503). 4241 vector instants fit the 32-bit `time_t`; the other 2335 are checked to throw `errc::range` from `to_time_t`/`to_timespec`. The 128-bit property tests are skipped there (no `__int128`). |
| Independent calendar check (C++20) | same run | week-year, ISO week and weekday of all 6576 instants agree with libstdc++'s `std::format("{:%G %V %u}")`. |
| Properties | same run | 200,000 random instants × random precision 0–18: stamp, MJD, time, clock and duration output equal the reference formulas in `unsigned __int128` (test code only; the header does not use it). |
| Compile-time evaluation | `static_assert`s in the test file | parsing, fields, labels, moons, `parse_words`, `parse_duration_words`, the unit constants, recurrences, arithmetic and `plus_years` work in constant expressions. |
| Adapters in `emt.hpp` | same run | `system_clock::time_point` (ns, ms, s, 16-bit days, unsigned and 32-bit millisecond reps, exact to the last nanosecond at both ends of int64), `time_t`, `timespec`, `std::ostream`, `std::hash`; under C++20 `sys_time`, `sys_days` and the `std::formatter` (11 format strings, 6 rejected specifications). |
| CMake package | `tests/run_all.sh` | install to a scratch prefix (headers, CMake config, both licence files in `share/doc/emt`, no tool binary), then a downstream project builds and runs the README examples (including `2cd`, "2 centi" and the moon label) through `find_package(emt CONFIG)`, `FetchContent` (local source directory) and `add_subdirectory`. A plain configure with the vectors absent skips the tests with a warning. |
| Optional adapter headers (last run at draft 6; draft 7 did not touch them) | `tests/run_adapters.sh` in a throwaway `debian:stable-slim` container: g++ 14.2, Debian's `libhowardhinnant-date-dev` 3.0.3, `libabsl-dev` 20240722, `libboost-date-time-dev` 1.83, `qt6-base-dev` 6.8.2; `-Werror`, UBSan | All five pass. **C++20 `<chrono>` calendar**: 6576 of 6576 vector instants both ways, agreeing with `std::format("{:%G %V %u}")`. **Howard Hinnant's `date`**: 6576 of 6576, agreeing with its `iso_week`. **Abseil**: 6576 of 6576 exact to the nanosecond; 6214 rows (years 1–9999) also agree with `absl::FormatTime("%G %V %u")`. **Boost.DateTime**: 6079 of 6576; **497 skipped** (outside Boost's years 1400–9999, checked to throw). **Qt**: 6576 of 6576 to the millisecond; `QDate::weekNumber` agrees on all ISO weeks and on the ISO year for the 6401 rows with week-year ≥ 1. |
| Command-line tool | built by CMake; `emt fields` also prints the 1-based labels, moon and display line; `emt words` (styles include `moon`) / `emt readwords`; batch `duration` accepts `dd` and `cd` | `python3 tests/crosscheck.py --n 300000 --seed 12 --native cpp:1:…` (every batch request, including `yearinfo`, `fromfields` and `native`, which the tool did not answer before): **598,006 of 598,006 answers identical to `reference/emt_ref.py`**; 30,000 of 30,000 stamps the tool formats parse back identically. |

Timing (`tools/bench.cpp`, `-O2`, shared machine, indicative only, measured before draft 6):
`fields` 12 ns, `stamp(5)` 60 ns, `try_parse` 35 ns.

## Not verified

- **Clang, MSVC, libc++ and the Microsoft STL have never compiled this header.** The MSVC-specific code
  (`_MSVC_LANG` detection, `/Zc:__cplusplus`, `/W4` flags, parenthesised `(min)`/`(max)` for
  `<windows.h>`) is written from the documentation and untested.
- No coverage-guided fuzzing: libFuzzer needs clang, which is not installed. The mutation-based
  cross-check under ASan/UBSan is the substitute.
- `FetchContent` was tested with a local source directory only. The README's
  `GIT_REPOSITORY https://github.com/wrodenbusch/metric-time.git … SOURCE_SUBDIR libs/cpp` snippet
  cannot be tested until a release tag exists; its tag name `cpp-v0.1.0` is a placeholder.
- Adapter headers: only the Debian package versions listed above; Qt 5, Boost built with nanosecond
  `ptime`, and other Abseil releases are untried. Two library quirks met while testing, neither in this
  code: `absl::FormatTime("%G")` does not zero-pad years below 1000, and
  `QDateTime::toSecsSinceEpoch()` truncates toward zero before 1970.
- C++23 and later language modes were not tested.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; beyond that parsing (including `parse_words`)
  fails with `errc::range`.
- Formatting precision is limited to 0–18 fraction digits (the reference accepts any number).
- Durations beyond 2^62 days are `errc::range` in arithmetic and `format_duration`.

## Licence

Licensed under MIT OR Apache-2.0 (see `LICENSE-MIT`, `LICENSE-APACHE`). Every header in
`include/emt/` starts with `// SPDX-License-Identifier: MIT OR Apache-2.0`, and `cmake --install`
installs both licence texts.
