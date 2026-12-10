# Pre-release review: C++ library (`libs/cpp`), intended v0.1

**Verdict: READY AFTER FIXES** — the calendar, parsing and formatting core is correct and very well tested; one silent-wrong-answer bug in duration arithmetic and stale release metadata must be fixed before tagging.

Reviewer: independent, no prior involvement. Date: 2026-12-10. Read-only review; built and ran in a temp copy.

## What was verified

- `tests/run_all.sh` in a scratch copy (g++ 13.3, CMake 3.28): C++17 and C++20 suites pass under ASan+UBSan with `-Werror`; install + `find_package`, FetchContent (local dir) and `add_subdirectory` consumers all build and run.
- The suite loads the full `vectors/vectors.json` at run time and asserts the row count of every table (`instants` 6576, `parse_ok` 29, `parse_bad` 41, `parse_url_ok` 3, `time_ok` 9, `time_bad` 17, `years` 863, `plus_years` 9, `durations` 9, `roundtrip` 407, `duration_ok` 17, `duration_bad` 20, `duration_roundtrip` 200, `spoken` 1000). Output: 6576/6576 instants field-for-field, 0 skipped; 16/17 `duration_ok` with 1 explicitly skipped (does not fit int64 ns, checked to be `errc::range`); ~7.6 M checks, 0 failures. STATUS.md's numbers match.
- Hand review of `emt.hpp` against `reference/emt_ref.py`: floor division/modulo (incl. `INT64_MIN`), `civil_year`/`days_from_civil`, `year_start`, weekday, truncating `append_frac`, negative-MJD ten's-complement formatting, earliest-instant rule (`frac_to_ns` = ceil(start) if < start+width else floor; `frac_to_ns_negative` correctly mirrored for negative day counts), duration parse overflow guards, `unix_ns()`/`unix_ns_string()`/`from_unix_ns_string()` at both range ends, `operator-(instant, instant)` overflow handling. All agree with the reference. Range ends round-trip (`max().stamp(18)`, `min().mjd(18)`, ns strings) — probed.
- Naming: no bare `year` anywhere in the public API (`week_year`, `week_year_day`). No floats; floating-point `Duration`s rejected by `static_assert`.
- SPEC §4: `is_stamp` provided and tested on the three required strings; URL helper emits `%40`; restricted form present; §4.5 enforced at compile time.
- README C++20 example compiled and produced exactly the documented output (`2026@346.534 534emt mjd61384.53400`).
- Licence files `LICENSE-MIT` / `LICENSE-APACHE` present and identical to the repo root's.

## Blockers

### B1. `instant + emt::days(n)` / `weeks` silently overflows and returns a wrong instant
`include/emt/emt.hpp:671-690`. `operator+`/`operator-` take `std::chrono::nanoseconds`; any coarser duration converts implicitly, and that conversion multiplies in int64 *before* the function runs. Beyond ~106 751 days (292 years) it is signed overflow (UB) and in practice wraps:

```
t = parse("2026@346.534");  t + emt::days(200000)   ->  1989@352.551   (should be ~2574)
                            t - emt::weeks(100000)  ->  1864@022.481
UBSan: chrono.h:225: signed integer overflow: 200000 * 86400000000000
```

This contradicts the README ("`t + d` … `emt::days`, `weeks`" and "Out-of-range arithmetic throws `emt::error` with `errc::range`; it never wraps") and the header comment at line 669. The instant's own range is ±10^9 years, so `t + emt::days(200000)` is a perfectly valid request.
**Fix:** replace the `nanoseconds` overloads with a template that splits off whole days in the caller's own unit, which only divides:

```cpp
template <class Rep, class Period>
friend constexpr instant operator+(const instant& i, std::chrono::duration<Rep, Period> d) {
    static_assert(!std::chrono::treat_as_floating_point_v<Rep>, "SPEC 4.5");
    const auto whole = std::chrono::floor<days>(d);                        // divides: safe
    const auto rest  = std::chrono::floor<std::chrono::nanoseconds>(d - whole);  // < 1 day
    return i.plus_days(whole.count()) + rest;                              // existing ns path
}
```
(and the mirror for `operator-`, `+=`, `-=`, handling `Rep` min without negation). Add tests with `emt::days(200000)`, `emt::weeks(±10^6)` and `std::chrono::hours` near int64-ns limits. `format_duration(std::chrono::nanoseconds)` has the same implicit-conversion trap; at minimum document it, better give it the same template signature and throw `errc::range`.

### B2. STATUS.md says there is no licence
`STATUS.md:45-48`: "The owner has not chosen a licence. There is no LICENSE file … treat it as all rights reserved." Both licence files now exist (commit da6d34c). A published package whose own status page says "all rights reserved" is a legal ambiguity for every downstream packager.
**Fix:** replace the section with "Licensed under MIT OR Apache-2.0 (see LICENSE-MIT, LICENSE-APACHE)", add the same line to README.md (it has no licence section), and put `// SPDX-License-Identifier: MIT OR Apache-2.0` at the top of every header in `include/emt/` (single-header users copy only `emt.hpp`, per the README's own first install instruction, and so currently receive no licence notice at all).

### B3. README install snippet is a placeholder
`README.md:18`: `FetchContent_Declare(emt GIT_REPOSITORY <repository URL> GIT_TAG <tag> SOURCE_SUBDIR libs/cpp)`. **Fix:** fill in the real public URL and `v0.1.0`-style tag at release time, and run that exact snippet once against the published tag (STATUS.md:39 admits it is untested).

## Should-fix

### S1. MSVC: `__cplusplus` gating disables C++20 features and breaks `chrono_calendar.hpp`
`emt.hpp:35, 540, 1070`; `chrono_calendar.hpp:16`. MSVC reports `__cplusplus == 199711L` unless `/Zc:__cplusplus` is passed. Result on MSVC `/std:c++20`: `from_sys_time`/`to_sys_time` and `std::formatter<emt::instant>` silently vanish, and `#include <emt/chrono_calendar.hpp>` hits `#error "needs C++20"`. **Fix:** define once
```cpp
#if defined(_MSVC_LANG) && _MSVC_LANG > __cplusplus
#define EMT_CPLUSPLUS _MSVC_LANG
#else
#define EMT_CPLUSPLUS __cplusplus
#endif
```
and use it everywhere (or gate on feature macros `__cpp_lib_chrono >= 201907L`, `__cpp_lib_format`). Optionally also `target_compile_options(emt INTERFACE $<$<CXX_COMPILER_ID:MSVC>:/Zc:__cplusplus>)`.

### S2. `instant::min()` / `max()` break under `<windows.h>`
`emt.hpp:417-420`. STATUS.md:33 already notes it; for a vcpkg/Conan release, a header that fails to compile after `#include <windows.h>` is a frequent bug report. **Fix:** declare as `static constexpr instant (min)() noexcept` / `(max)()` (callers' `instant::min()` then works whenever `NOMINMAX` is defined, and `(instant::min)()` always works); document it in the README.

### S3. Package version compatibility is wrong for 0.x
`CMakeLists.txt:129-130`: `COMPATIBILITY SameMajorVersion` makes `find_package(emt 0.1)` accept 0.2, 0.9, …, which under 0.x semver may break API. **Fix:** `SameMinorVersion` until 1.0.

### S4. Default top-level build is hostile to packagers
`CMakeLists.txt:21-30, 33-65, 135-137`. When built as the top-level project (which is how vcpkg and Conan build it), tests and tools default ON, tests need `../../vectors/vectors.json` outside the package directory, `EMT_SANITIZE` defaults ON, and every target is compiled with `-Werror` — any new compiler warning in a future GCC/Clang breaks the package build. The CLI is also installed as a binary named `emt` into `bin/`, which a header-only port normally does not want. **Fix:** make `-Werror`/`/WX` opt-in (`EMT_WERROR`, default OFF, ON in `run_all.sh`), default `EMT_SANITIZE` OFF, and either default `EMT_BUILD_TOOLS` OFF or do not install the tool unless `EMT_INSTALL_TOOLS` is set. Make the test target skip with a clear message if `EMT_VECTORS` does not exist.

### S5. Adapter test target hard-codes GCC flags
`CMakeLists.txt:78`: `target_compile_options(... -Wall -Wextra -Werror)` unconditionally; with `EMT_BUILD_ADAPTER_TESTS=ON` on MSVC these are invalid options. **Fix:** reuse `${emt_warnings}` (minus `-Wconversion`) under the same compiler-ID branch.

### S6. Licence files are not installed
`CMakeLists.txt:122-140`. `cmake --install` ships headers and config but no licence text. **Fix:** `install(FILES LICENSE-MIT LICENSE-APACHE DESTINATION ${CMAKE_INSTALL_DATADIR}/doc/emt)` (vcpkg ports will additionally install `copyright`; Conan's `package()` should `copy` both).

### S7. `to_time_t()` silently truncates on 32-bit `time_t`
`emt.hpp:528-538`. `noexcept` + `static_cast<std::time_t>` wraps for post-2038 instants on platforms with 32-bit `time_t` (STATUS says untested). **Fix:** if `sizeof(std::time_t) < 8`, range-check and throw `errc::range` (drop `noexcept`), or `static_assert(sizeof(std::time_t) >= 8)` and document.

## Nits

- `emt.hpp:58` `emt::days` vs `std::chrono::days`: identical type on libstdc++, but on libc++ and MSVC (`std::chrono::days::rep` is `int`) they are distinct, so `using namespace std::chrono; using namespace emt;` makes `days` ambiguous. Consider documenting, or naming them `emt::days_t`/keeping as-is but noting it.
- `emt.hpp:510-512` `to_time_point` finer-than-second path rejects `sec >= hi-1 || sec <= lo+1`, so a few representable seconds at each end throw; for an unsigned `Rep` (lo = 0) even the epoch itself throws (probed: `from_unix_day(0).to_time_point<duration<uint64_t, std::milli>>()` path). Tighten to exact bounds, or reject unsigned reps with a `static_assert`.
- `emt.hpp:540-552, 1070` C++20-only members inside `class instant` mean the class definition differs between C++17 and C++20 TUs of one program (formally an ODR violation; harmless in practice). Moving `from_sys_time`/`to_sys_time` to free functions avoids it.
- `emt.hpp:1066` `0x9e3779b97f4a7c15ULL` narrows to 32-bit `size_t` (warning C4244 at `/W4 /WX` on 32-bit MSVC). Use `static_cast<std::size_t>(0x9e3779b97f4a7c15ULL)`.
- `emt.hpp:434` `from_time_point` with a period finer than ~10^-14 s (e.g. femtoseconds) fails to compile because `floor<days>` needs a ratio that overflows `intmax_t`. Edge case; a `static_assert` with a clear message would help.
- `emt.hpp:41-43` version macros are hand-maintained separately from `project(VERSION 0.1.0)`; add a test asserting they agree (or generate one from the other). Consider an `EMT_VERSION` string.
- `README.md` example uses `std::cout` without showing `#include <iostream>` (the consumer test has it); trivial.
- No CHANGELOG; useful for a tagged 0.1.
- `STATUS.md` header line says "No other compiler … has been tried" — keep it accurate after S1/S2 (ideally add a clang + MSVC CI job before tagging, since the header has never seen either).

## Not issues (checked and fine)

Floor semantics everywhere a negative can arrive; `-0000`, leading-zero years/day counts, `2025@364`, trailing `.`, `MJD`/`MJD ` prefixes, `µd` input / `ud` output, `-0d` (matches reference); `noexcept` on all `try_*` parsers with internal range checks before the throwing constructor; `constexpr` parsing verified by `static_assert`s; qualified `std::hash`/`std::formatter` specialisations are valid C++17/20; header includes everything it uses; all non-template functions are `inline` or `constexpr` (no ODR multiple-definition risk); adapter headers' range constants (`-12687428`/`11248737`, `-208188`/`2932896`) verified against the reference's `days_from_civil`.
