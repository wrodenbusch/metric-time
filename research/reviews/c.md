# Pre-release review: libs/c (libemt 0.1.0)

**Verdict: READY AFTER FIXES.** The core is correct. No disagreement with the reference was found, and the
memory handling is sound. Release blockers are packaging and licensing text, not arithmetic.

Reviewer: independent, read-only. Reviewed on 2026-12-10 against `SPEC.md` draft 5,
`reference/emt_ref.py` and `vectors/vectors.json` (`1.0-draft5`). Everything was built in a temp copy
(`/tmp/emtrev`) with gcc 13.3.

## What I ran

- `make check` (with `FUZZ_ITERS=500000`) exited 0. The vectors gave 831 111 checks and 0 failures, at
  `-O2` and again under ASan+UBSan with `-fno-sanitize-recover=all`. `test_api` passed 223/223 static,
  shared, and under the sanitizers. The fuzzer ran 500 000 inputs with 0 failures.
- **The full vectors are loaded.** Every section of `vectors.json` was counted independently: instants
  6576, parse_ok 29, parse_bad 41, parse_url_ok 3, time_ok 9, time_bad 17, years 863, plus_years 9,
  durations 9, roundtrip 407, duration_ok 17, duration_bad 20, duration_roundtrip 200, spoken 1000. Each
  count matches the test's output exactly. The 1279 instants outside int64 ns are skipped only for the
  int64 API, and the skip is printed. They are still tested through `emt_wide_t`.
- The differential fuzz against the Python reference made 200 000 comparisons with 0 disagreements.
- I hand-probed the parsers against the reference on these inputs: `MJD61384.534`, `MJD 61384.534`,
  `mjd-0`, `mjd-0.000`, `mjd-0.5`, `-0d`, `-0.0d`, `534 EMT`, `2026@346.`, `0.d`, `00d`, the year
  limits ±999999999 and `1000000000@000`. C agrees with the reference on all of them, apart from the
  documented `EMT_ERANGE` beyond the range.
- I wrote my own ASan+UBSan fuzz of `emt_format_template_wide`: 300 000 random templates × random buffer
  sizes from 0 to 63 (including NULL/0) × random wide instants, plus `emt_format_duration` on random
  int64, unit and precision. There were no reports, and the returned length always equalled `strlen`.
- Longest outputs at precision 18 on extreme wide instants: stamp 33, URL/restricted/MJD 35, ISO 36,
  duration (INT64_MIN, `ud`) 34. `EMT_BUFSIZE` 48 is sufficient.
- The README example compiles and runs with `-std=c11`, with `gnu11` and as C++11. **With `-std=c99` it
  warns** (see S3).
- CMake: configure, build, install, then a consumer project calling `find_package(emt)` (see B2/S1).

## Correctness: no defects found

- Floor division is done everywhere through `floordiv`/`floormod`, including at INT64_MIN
  (`emt_wide_from_unix_ns`, `to_sec_nsec`). Weekday follows `(unix_day+3) mod 7`. The week-year comes
  from the Thursday of the instant's week, as the spec requires.
- Truncation: `frac_digits` is exact long division and never rounds. MJD negative values use a
  ten's-complement digit string and agree with the reference's floor.
- The earliest-instant rule is implemented without 128-bit arithmetic (`frac_scale`/`earliest_magnitude`).
  I checked the bounds by hand: `lo*864 < 8.64e15`, `hi < 1e5` for `ud` at 18 digits. The negative MJD
  branch is also correct: the ceiling is inside the interval iff `rem < 864`.
- Overflow: `checked_add`/`checked_mul` are correct. `emt_wide_to_unix_ns` bounds (106751/−106752 days)
  are right. Duration parsing builds the magnitude unsigned and reaches INT64_MIN correctly.
- `week_year` naming is correct throughout. There is no bare `year` field or accessor; `greg_year`
  appears only in the Gregorian helpers.
- Buffers: every formatter goes through the bounded `writer`, writes `""` on error when `size > 0`, and
  never writes past `size`. NULL with size 0 is handled.

## Blockers (fix before tagging 0.1)

**B1. Stale "no licence" text contradicts the new licence.** `libs/c/STATUS.md:13` says: "Licence: none
chosen by the project owner. No LICENSE file; `emt.pc` has no licence field." `LICENSE-MIT` and
`LICENSE-APACHE` now exist, from commit da6d34c. Packagers read STATUS/README first.
*Fix:* replace that line with "Licence: MIT OR Apache-2.0 (LICENSE-MIT, LICENSE-APACHE)". Add a
Licence section to `README.md`, which currently has none.

**B2. The installed CMake package does not provide the target the README documents.** `README.md:14`
promises `emt::emt` and `emt::emt_static`. `CMakeLists.txt:35` creates `emt::emt` only as an in-tree
ALIAS. The exported targets are `emt::emt_shared` and `emt::emt_static`; I confirmed this in the
installed `emtConfig.cmake`. A consumer doing `find_package(emt REQUIRED)` and then
`target_link_libraries(x emt::emt)` fails at configure: "Target links to emt::emt but the target was not
found". *Fix:* `set_target_properties(emt_shared PROPERTIES EXPORT_NAME emt)`, or rename the targets so
the exported and alias names match.

## Should-fix

**S1. CMake package has no version file.** `CMakeLists.txt:50`: `find_package(emt 0.1)` fails with
"version: unknown". *Fix:* use `CMakePackageConfigHelpers` with
`write_basic_package_version_file(... COMPATIBILITY SameMinorVersion)` (0.x semantics), and install it
next to the config. It is also more conventional to install `emtTargets.cmake` plus a small
`emtConfig.cmake` that includes it.

**S2. Not vcpkg/Conan-ready: static and shared are always built with the same OUTPUT_NAME.**
`CMakeLists.txt:21-29`. On MSVC, the static `emt.lib` and the DLL's import library `emt.lib` both
install to `lib/` and overwrite each other. vcpkg and Conan expect one library type chosen by
`BUILD_SHARED_LIBS`. *Fix:* build a single `emt` target that honours `BUILD_SHARED_LIBS`. If both must be
kept, give the static library a distinct name on Windows (for example `emt_static.lib`).

**S3. `emt_adapters.h` is broken under strict `-std=c99`.** `include/emt_adapters.h:21-23`. With
`-std=c99 -pedantic` and glibc, `<time.h>` does not declare `struct timespec`. gcc then warns "struct
timespec declared inside parameter list will not be visible", which is an error under `-Werror`, and
calls with a real `struct timespec*` become incompatible-pointer errors. I reproduced this by compiling
the README example verbatim. The library's own sources and tests escape it only because they define
`_POSIX_C_SOURCE` first. *Fix:* add `struct timespec; struct timeval; struct tm;` forward declarations
before the prototypes. Alternatively, document that users must define `_POSIX_C_SOURCE 200809L` or
use C11.

**S4. Shipped builds use `-Werror`.** `Makefile:20` (`STRICT`, used for the library objects) and
`CMakeLists.txt:18,33` (applied to the library targets). Distro and package-manager builds with newer
compilers will fail on new warnings. *Fix:* keep `-Werror` for `make check` and CI only (for example an
`EMT_WERROR` option defaulting OFF), not for the library build.

**S5. Tests are on by default and depend on the monorepo layout.** `CMakeLists.txt:10` uses
`include(CTest)`, so `BUILD_TESTING` defaults to ON. That makes Python3 a REQUIRED dependency and
requires `../../vectors` and `../../reference` to exist. A source tarball of `libs/c` alone, or use
through FetchContent/`add_subdirectory` from a parent that has `BUILD_TESTING` on, needs Python and
fails to build the vectors target. *Fix:* add `option(EMT_BUILD_TESTS ... ${PROJECT_IS_TOP_LEVEL})`
(CMake ≥3.21, or compare `CMAKE_SOURCE_DIR` for 3.13), and skip the vectors test with a message when the
files are absent. Decide whether the release tarball bundles `vectors/` and `reference/`.

**S6. No SPDX headers anywhere.** None of `src/*.c`, `include/*.h`, `tests/*`, `Makefile`,
`CMakeLists.txt` or `emt.pc.in` carries one. *Fix:* add `/* SPDX-License-Identifier: MIT OR Apache-2.0 */`
to every source file (and `#` equivalents). Add `License: MIT OR Apache-2.0` to `emt.pc.in`, which
pkgconf supports. Install `LICENSE-*` from both build systems (`install(FILES LICENSE-MIT
LICENSE-APACHE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/emt)` and its Makefile equivalent).

**S7. Undefined behaviour in the public Gregorian helpers.** `include/emt.h:234-235`, `src/emt.c:155-180`.
`emt_unix_day_from_civil` and `emt_civil_from_unix_day` are exported with no range checks. UBSan
reproduction:
`emt_unix_day_from_civil(INT64_MAX/2,1,1)` gives "signed integer overflow: 11529215046068469 * 146097"
(emt.c:162), and `emt_civil_from_unix_day(INT64_MAX, …)` gives "9223372036854775807 + 719468"
(emt.c:167). `month` outside 1..12 silently gives garbage, and `month == INT_MIN` overflows `month + 9`.
The internal callers are safe; only direct callers are exposed. *Fix:* either make them return `int`
with `EMT_ERANGE`/`EMT_EINVAL` and validate (|year| ≤ about 1e15, 1 ≤ month ≤ 12, |unix_day| ≤ about
3e17), or document a precondition and clamp. Changing the signature is cheapest before 0.1.

**S8. Version and ABI policy.** `include/emt.h:40` has only `EMT_VERSION_STRING`. There are no numeric
`EMT_VERSION_MAJOR/MINOR/PATCH` (or `EMT_VERSION_NUMBER`) for `#if` checks, and no runtime
`emt_version()` to detect header/library mismatch. The version is hard-coded in three places
(`emt.h:40`, `Makefile:10`, `CMakeLists.txt:3`) with nothing checking that they agree. SONAME is
`libemt.so.0` (`Makefile:11`, `CMakeLists.txt:26`) for the whole 0.x series, so an ABI break in 0.2 would
load silently into 0.1 binaries. The public structs `emt_wide_t` and `emt_fields_t` are passed by value
and have no reserved space, so any field addition is an ABI break. *Fix:* add the numeric macros and
`const char *emt_version(void)`. Use SOVERSION `0.1` (Linux convention for unstable 0.x) or commit in
the README to keeping 0.x ABI-stable. Add a CI grep that the three version strings match.

**S9. README overclaims the `_wide` API.** `README.md:96` says "Every one of these has a `_wide` twin".
That is false: there is no `emt_format_stamp_wide`, `emt_add_weeks_wide`, `emt_diff_ns_wide`, or
NUL-terminated `emt_parse_url_wide`; only `emt_parse_url_wide_n` exists (`emt.h:195`). *Fix:* correct the
sentence. Consider adding `emt_parse_url_wide` before 0.1 for symmetry with `emt_parse_wide`.

**S10. `emt_wide_valid` accepts instants that every formatter rejects.** `src/emt.c:12,232`. Its limit
is |unix_day| ≤ 366e9, which is about week-year ±1.002e9, but the documented and enforced range is
±999 999 999. So `emt_wide_add_days` and `emt_wide_add_ns` can return `EMT_OK` with a value for which
`emt_format_wide`/`emt_fields_from_wide` return `EMT_ERANGE`. I reproduced this with unix_day 365.9e9:
valid=1, format=−2. *Fix:* set the limit to `year_start(-999999999)` .. `year_start(1000000000)-1`, or
have `emt_wide_valid` check the week-year.

**S11. The fuzzer covers parsers only, and is not libFuzzer-compatible.** `tests/fuzz_parse.c`.
Formatters and templates are exercised only by fixed cases in `test_api.c`. My ad-hoc template fuzz was
clean, but it is not in the tree. *Fix:* add an `LLVMFuzzerTestOneInput` entry point, behind
`#ifdef`, covering every parser and `emt_format_template` with fuzzed template and buffer size. That
makes OSS-Fuzz or ClusterFuzzLite trivial later.

## Nits

- `include/emt.h` header comment: "like snprintf". It is not like snprintf: on truncation it returns
  `EMT_ENOSPC` and writes `""`, rather than returning the needed length. Reword, or document "use
  `EMT_BUFSIZE`".
- `emt_wide_t` and `emt_fields_t` (`emt.h:64,70`) use the `_t` suffix, which POSIX reserves. A collision
  is unlikely given the prefix, but renaming is free now and costly later.
- `emt_format_template_wide` silently ignores a precision on directives that take none (`%5Y`, `%7D`
  give `2026`, `003`). Consider `EMT_EINVAL` for consistency with the strictness elsewhere.
- `emt_now` returns `EMT_ERANGE` when `clock_gettime` fails (`src/emt_adapters.c`). That is the wrong
  category; add an error code or document it.
- `emt.pc.in` writes an absolute `libdir`/`includedir` rather than `${prefix}/lib`, so it is not
  relocatable. That is minor and common.
- `STATUS.md` is internally inconsistent. It says 223 API checks at line 22, while the runner rows at
  lines 34-38 say "216 twice". Those runs were presumably made before tests were added. Re-run or
  annotate them.
- `make check` from a clean tree does not build `libemt.a` (only `make`/`all` does). This is harmless,
  but `check` could depend on `all`.
- The Makefile line `CC ?= cc` is a no-op because make predefines `CC`. Harmless.
