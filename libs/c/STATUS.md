# STATUS: libs/c (libemt 0.1.0)

Implements specification **draft 6** (`vectors.json` `spec_version` `1.0-draft6`), including the
1-based week and quarter labels, dates in words (written and strictly read) and recurrences.
`make check` passes on Linux x86-64 (gcc 13.3.0, glibc 2.39, 2026-12-10): every section of the
shared vectors, 879 655 checks with 0 failures, under ASan + UBSan as well, plus 333 API checks
and 6 000 000 fuzz inputs. The draft-6 code also passed on GitHub's hosted runners on the same day
(workflow `os`, run 48656227409): Linux x86-64 (`make check`, CMake + `ctest` 4/4) and arm64 (`make check`),
macOS 26.7 arm64 and macOS 15.7 Intel (`make check`, the same counts, `libemt.0.1.dylib` installed
and linked against), and Windows Server 2025 with MSVC 19.52 and MinGW gcc (CMake, `ctest` 4/4)
and MSYS2 gcc (`make` test targets, the same counts). **32-bit and big-endian targets are UNTESTED.**

Licence: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`; SPDX headers in every source file;
both texts are installed to `share/licenses/emt/`; `emt.pc` has a `License:` field). Not yet
published to any package manager.

## What was compiled and run

`make check` (exit 0). The tests are compiled with `-std=c99 -Wall -Wextra -Werror -pedantic`;
the library itself with the same flags minus `-Werror` (so a packager's newer compiler cannot
fail the build on a new warning; it compiles without any warning on gcc 13.3).

| Step | Result |
|---|---|
| `make check-version`: the version in `emt.h`, `Makefile` and `CMakeLists.txt` agree, SOVERSION is its major.minor | 0.1.0 everywhere, SOVERSION 0.1 |
| `make test`: full `vectors/vectors.json`, `-O2` | 879 655 checks, 0 failures |
| `make test`: API edge cases (`tests/test_api.c`), static and again linked to `libemt.so` | 333 checks, 0 failures, twice |
| `make test-asan`: both of the above under ASan + UBSan (`-fno-sanitize-recover=all`) | same counts, 0 failures, no sanitizer reports |
| `make fuzz`, parsers (`fuzz_parse`): 3 000 000 generated inputs under ASan + UBSan, each in an exactly sized heap block | 0 failures (805 255 accepted as instants, 145 198 as times, 219 712 as durations; round-trip properties hold) |
| `make fuzz`, formatters (`fuzz_target`): 3 000 000 inputs under ASan + UBSan: every parser including `emt_parse_words`, fuzzed templates with buffer sizes 0..63, `emt_format`, words, durations; canary bytes after the buffer | 0 failures |
| The same `fuzz_target.c` as a **libFuzzer** target (`-DEMT_LIBFUZZER`), clang 18.1.3 in an `ubuntu:24.04` container, `-fsanitize=fuzzer,address,undefined`, `-runs=2000000` | 2 000 000 runs, no crash |
| CMake, static and shared (`-DBUILD_SHARED_LIBS=ON`), `-DEMT_WERROR=ON`: build, `ctest`, `cmake --install` | 4/4 tests each; installs `libemt.a` or `libemt.so.0.1.0` (SONAME `libemt.so.0.1`), headers, `emtConfig.cmake`, `emtConfigVersion.cmake`, `emtTargets.cmake`, `emt.pc`, both licences |
| A consumer project: `find_package(emt 0.1 REQUIRED)` + `target_link_libraries(app emt::emt)` against each install | configures, links, runs; `find_package(emt 0.2)` is refused ("version: 0.1.0") |
| `libs/c` copied alone (no `vectors/`, no `reference/`): configure, build, `ctest` | vector test skipped with a warning; api and fuzz tests 3/3 |
| `add_subdirectory` from a parent project with `include(CTest)` | no tests built, no Python needed; `emt::emt` links |
| `make install DESTDIR=… PREFIX=/usr`, then `make uninstall` | `emt.pc` uses `${prefix}/lib`; licences under `share/licenses/emt`; uninstall leaves no files |
| The README example verbatim, with `-std=c99 -pedantic -Werror` (no `_POSIX_C_SOURCE`), `c11`, `gnu11`, and as C++11 | compiles and runs in all four (with `-std=c99` it used to warn about `struct timespec`) |

### On GitHub's hosted runners (`.github/workflows/os.yml`)

Rows below are from the draft-5 code (831 111 vector checks, 216 API checks at the time). The
draft-6 code passed the same jobs on 2026-12-10 in run 48656227409 (images ubuntu-24.04
20261129.29, ubuntu-24.04-arm 20261129.199, macos-26-arm64, macos-15, windows-2025-vs2026
20261207.335): 879 655 vector checks and 333 API checks with 0 failures wherever `make` ran,
both fuzzers at 3 000 000 inputs each, and `ctest` 4/4 under CMake (Linux, MSVC, MinGW).

| Runner image | Toolchain | What ran | Result |
|---|---|---|---|
| `ubuntu-24.04` 20261129.29 | gcc 13.3.0 | `make check`; CMake with `-DEMT_SANITIZE=ON` and `ctest` | as above, 0 failures; 3/3 |
| `ubuntu-24.04-arm` 20261129.199 (aarch64) | gcc 13.3.0 | `make && make check` | 831 111 checks, 216 twice, sanitizers, fuzz 3 000 000: 0 failures |
| `macos-26-arm64` 20261130.0538 (macOS 26.7.2) and `macos-15` Intel 20260824.0482 (macOS 15.7.9) | Apple clang 21.0.0 and 17.0.0, GNU make 3.81 | `make && make check` (Darwin branch: `libemt.0.dylib` with `-install_name`, `install_name_tool` for `test_shared`); `make install PREFIX=/tmp/...`, then a program compiled against the installed header and dylib | 831 111 checks, 216 twice, the same under ASan + UBSan, fuzz 3 000 000, 0 failures, no compiler diagnostics |
| `windows-2025-vs2026` 20261129.326 | MSVC 19.52.37029 (Visual Studio 18 2026), CMake | `emt.dll` + `emt.lib` + tests; `ctest -C Release` | 3/3 (vectors, api, fuzz 1 000 000) |
| same | MinGW-w64 gcc 15.2.0, CMake, MinGW Makefiles | `libemt.dll`, `libemt.a`, tests; `ctest` | 3/3 |
| same | MSYS2 gcc 16.2.0 | `make` test targets | 831 111 checks and 216, 0 failures |

Found on the Mac and fixed: `make install` with a different `PREFIX` from the earlier build
installed a dylib whose install name still pointed at `/usr/local/lib`, so programs linked
against it failed to load; `install` now resets the install name, and `emt.pc` is always
regenerated.

### The vectors, by section

The JSON is flattened to text by `tests/vectors_to_txt.py` at test time (into `build/`, never
committed) and read whole; no subset is copied into the tests.

| Section | Rows | How |
|---|---|---|
| `instants` | 6 576 of 6 576 | every field (and the 1-based labels derived from them, against `emt_labels`), all 14 written forms, and parse-back, through the extended-range type `emt_wide_t` |
| `instants`, int64 nanosecond API and POSIX adapters | 5 297 | **1 279 rows are outside int64 nanoseconds (before 1677 or after 2262) and are skipped for this API only**; for those rows the tests assert that the int64 functions return `EMT_ERANGE` |
| `parse_ok` | 29 | wide parser on all; int64 parser on the 24 that fit, `EMT_ERANGE` asserted on the 5 that do not |
| `parse_bad` | 41 | all rejected |
| `parse_url_ok` | 3 | |
| `time_ok` / `time_bad` | 9 / 17 | |
| `years` | 863 | start day, length, long-year flag |
| `plus_years` | 9 | clamp mode and reject mode |
| `durations` | 9 | 5 formats each |
| `roundtrip` | 407 | stamp and MJD at 12, 14 and 18 digits parse to `parsed12/14/18` through `emt_wide_t`, and format back to the same string; `time18`. The int64 parser is checked on the 330 rows inside int64 ns and must return `EMT_ERANGE` on the other 77 |
| `duration_ok` | 17 | 16 parse to the stated nanoseconds; **1 (`123456789.123456789d`) is beyond int64 nanoseconds** and is asserted to return `EMT_ERANGE` |
| `duration_bad` | 20 | all rejected |
| `duration_roundtrip` | 200 | all five strings format from `ns` and parse to `parsed_*`; d18, d14, md15, ud12 give `ns` back exactly |
| `spoken` | 1 000 | |
| `words` | 377 | the labels from `emt_labels`; all six styles from `emt_words` and again from an instant at the last nanosecond of the day (`emt_format_words_wide`); the five readable styles read back with `emt_parse_words` to the same day, and every "Fall" row again with "Autumn"; the display line is refused by the reader |
| `words_bad` | 17 | all rejected (`EMT_ESYNTAX` or `EMT_ENODAY`) |
| `recur_quarter` | 60 | `emt_nth_weekday_of_quarter` |
| `recur_year` | 25 | `emt_nth_weekday_of_year` |
| `next_quarterly` | 60 | `emt_next_quarterly_wide`, and `emt_next_quarterly` on int64 nanoseconds |

In addition `make test` runs a **differential fuzz against `reference/emt_ref.py`**: 50 000
mutated or generated strings, each given to `parse`, `parse_url`, `parse_time` and
`parse_duration` in Python and to the C parsers (200 000 comparisons: 32 419 accepted with
identical results, 163 159 rejected by both, 4 422 valid but beyond the C range and reported as
`EMT_ERANGE`). It also mutates 12 500 dates in words and compares `emt_parse_words` with the
reference's `parse_words` (626 accepted by both with the same week-year and day). 0 disagreements.

The earliest-instant rule (draft 2) is implemented without 128-bit arithmetic: the fraction is
split so that no product exceeds 64 bits, and the dropped remainder decides between the ceiling
and the floor of the interval start (`frac_scale` / `earliest_magnitude` in `src/emt.c`). Beyond
the vectors it is checked on all 5 297 int64 instants: `parse(format(t, p)) == t` for p = 14, 16,
18 (stamp and MJD) and `format(parse(format(t, p)), p) == format(t, p)` for p = 0..13.

The adapter checks compare `emt_to_tm_utc` with glibc's `gmtime_r` on all 5 297 int64 rows.

## Deliberate differences from the reference

- Bounded range (see README). The reference accepts any year; `libemt` returns `EMT_ERANGE`
  beyond week-year ±999 999 999 and, for the int64 API, outside 1677..2262.
- Precision arguments above 18 are rejected with `EMT_EINVAL` (the reference will print any
  number of digits; 18 is the most the parser accepts).
- A duration beyond int64 nanoseconds (about ±106 751 days) is `EMT_ERANGE`; the reference has
  no limit.
- `emt_parse_words` returns `EMT_ERANGE` for a week-year beyond ±999 999 999 (the reference
  reads any year). The leap-week "none" of `quarter_number`/`week_of_quarter` is 0 in C.
- `emt_format_template`, `emt_format_iso8601` and the checked arithmetic helpers are additions;
  they have no shared vectors and are covered only by `tests/test_api.c` and the fuzzers.
- `emt_unix_day_from_civil` and `emt_civil_from_unix_day` (proleptic Gregorian helpers) are
  checked: a month outside 1..12, a day the month lacks, or a year beyond ±10^15 is an error
  (they had signed overflow before).

## Not done / not verified

- No 32-bit or big-endian build.
- MSVC builds warn (C4996, `strcpy`/`sscanf`/`fopen` in the tests only); `-Werror`-style
  flags are applied to gcc and clang only.
- No performance measurements.
- Weekday names in templates and dates in words are English only (as the specification requires
  for this version).
- Owner steps not done: a release tag and tarball, a vcpkg port and a Conan recipe (both need the
  tarball's URL and hash), OSS-Fuzz/ClusterFuzzLite enrolment for `tests/fuzz_target.c`.
- `emt_wide_t`, `emt_fields_t` and `emt_labels_t` keep the `_t` suffix (reserved by POSIX; a
  collision is unlikely with the `emt_` prefix). The structs have no reserved space: during 0.x
  a minor release may change them, which is why the SONAME carries major.minor.
