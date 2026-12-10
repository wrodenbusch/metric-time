# STATUS: libs/c (libemt 0.1.0)

Implements specification **draft 5** (`vectors.json` `spec_version` `1.0-draft5`).

Verified on Linux x86-64, gcc 13.3.0, glibc 2.39, on 2026-12-10, and on GitHub's hosted runners:
**macOS 26.7 on arm64 and macOS 15.7 on Intel** (Apple clang 21 and 17, the Darwin branch of the Makefile: `make check` with
the same counts as Linux, 0 failures, sanitizers and fuzzing included, `.dylib` built, installed
and linked against), **Windows Server 2025 with MSVC 19.52** (Visual Studio 2026, CMake, `ctest`
3/3) and **with MinGW-w64 gcc 15.2** (CMake, `ctest` 3/3), under MSYS2 gcc 16.2 (`make test`
counts as on Linux), and natively on **Linux arm64** (`ubuntu-24.04-arm`, `make check`, 0 failures). `make test` also ran in an alpine:3.20 container with gcc 13.2 and clang
17.0.6 on musl. **32-bit and big-endian targets are UNTESTED.**

Licence: none chosen by the project owner. No LICENSE file; `emt.pc` has no licence field.

## What was compiled and run

`make check` (exit 0). Everything is compiled with `-std=c99 -Wall -Wextra -Werror -pedantic`.

| Step | Result |
|---|---|
| `make test`: full `vectors/vectors.json`, `-O2` | 831 111 checks, 0 failures |
| `make test`: API edge cases (`tests/test_api.c`), static and again linked to `libemt.so` | 216 checks, 0 failures, twice |
| `make test-asan`: both of the above under ASan + UBSan (`-fno-sanitize-recover=all`) | same counts, 0 failures, no sanitizer reports |
| `make fuzz`: 3 000 000 generated inputs under ASan + UBSan, each in an exactly sized heap block | 0 failures (805 255 accepted as instants, 145 198 as times, 219 712 as durations; round-trip properties hold) |
| CMake: configure, build with `-DEMT_SANITIZE=ON`, `ctest` | 3/3 tests passed; `cmake --install` layout inspected |
| `make install DESTDIR=… PREFIX=/usr`, then `pkg-config --cflags --libs emt` | works |
| Headers parsed as C++11 (`g++ -pedantic -Werror -fsyntax-only`) | OK |

### On GitHub's hosted runners (`.github/workflows/os.yml`)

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
| `instants` | 6 576 of 6 576 | every field, all 14 written forms, and parse-back, through the extended-range type `emt_wide_t` |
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

In addition `make test` runs a **differential fuzz against `reference/emt_ref.py`**: 50 000
mutated or generated strings, each given to `parse`, `parse_url`, `parse_time` and
`parse_duration` in Python and to the C parsers (200 000 comparisons: 32 419 accepted with
identical results, 163 159 rejected by both, 4 422 valid but beyond the C range and reported as
`EMT_ERANGE`). 0 disagreements.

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
- `emt_format_template`, `emt_format_iso8601` and the checked arithmetic helpers are additions;
  they have no shared vectors and are covered only by `tests/test_api.c` and the fuzzer.

## Not done / not verified

- No 32-bit or big-endian build.
- MSVC builds warn (C4996, `strcpy`/`sscanf`/`fopen` in the tests only); `-Werror`-style
  flags are applied to gcc and clang only.
- No performance measurements.
- Weekday names in templates are English only.
