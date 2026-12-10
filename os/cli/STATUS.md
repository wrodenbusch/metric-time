# STATUS: os/cli (the `emt` tool, 0.1.0)

Implements specification **draft 5**.

Verified on Linux x86-64 (Ubuntu 24.04, gcc 13.3.0, glibc 2.39, systemd 255) on 2026-12-10, and
built and tested with a second C library and compiler in a container (below).
**macOS: UNTESTED** — see `../macos/STATUS.md`.

Licence: none chosen by the project owner; no LICENSE file.

## Compiled

`-std=c99 -Wall -Wextra -Werror -pedantic`, no warnings, with: gcc 13.3 / glibc; gcc 13.2 / musl
and clang 17.0.6 / musl (alpine:3.20 container). Also an ASan + UBSan build.

## Run: `make test`

`tests/run-tests.sh` against the normal binary: **506 passed, 0 failed, 0 skipped**; against the
ASan/UBSan binary with the slow tests off: 499 passed, 1 skipped, no sanitizer reports. In the
alpine container: 144 passed, 3 skipped, for each of gcc and clang (no systemd there, and the
suite refuses to try the real clock-setting path as root).

What those checks are:

| Area | How it is verified |
|---|---|
| Conversion, every output form | 411 rows sampled evenly from `vectors/vectors.json` `instants` (years −5000 to 20000) through the binary: fields, a 14-form template, ISO 8601 both ways against an independent Gregorian computation in the test, restricted and URL forms, Unix time. All `parse_ok`, `time_ok`; all `parse_bad`, `time_bad` rejected with exit 2. Draft-5 sections: every 4th `roundtrip` row (12/14/18-digit stamps and MJD in, exact nanoseconds out, and the same string back), all `duration_ok`/`duration_bad` through `emt add`, every 4th `duration_roundtrip` row through `emt add` and `emt diff`, all 1 000 `spoken` rows through `--say`. 9 011 checks. The full vector set is exercised by `libs/c`; this is a sample because each check is a process. |
| `--local` | US Central in winter and summer, India (+05:30), and that zoneless input is UTC without it |
| `--set --dry-run` | prints the exact `timespec`, the stamp, ISO; a time alone keeps the date; refuses before 1970 and beyond the clock's range |
| `--set` for real | **only** as an unprivileged process, **only** with the target `now`: asserts exit 1, "Operation not permitted", "Nothing was changed". Skipped automatically when run as root or with any capability. The successful path has **never been executed**. |
| `cal` | 2026 shows days 000–370 exactly once each with the leap week apart; 2027 shows 000–363; Gregorian Mondays; highlighting |
| `timer` | every generated `OnCalendar=` line is fed to `systemd-analyze calendar`; the instants systemd says it will fire at are converted back with `emt` and must satisfy the schedule (daily, sub-second, weekly, day of week-year incl. a leap-week day, day of quarter, periodic). Unit files pass `systemd-analyze verify`. |
| `at` | `--wait` measured (waits 1.728 s for `+0.02md`); `--grace`; a passed time alone means tomorrow; `--systemd` really scheduled through `systemd-run --user` and the job observed to fire |
| `cron` | line shapes, `%` escaping, weekday mapping, sub-minute and week-year guards. Run under real cron daemons in containers (`make -C ../linux cron-test`): see `../linux/STATUS.md` |
| `watch` | ticks on the 0.864 s grid; exits at once when its reader goes away |
| `filter`, `is`, `diff`, `add`, `explain`, `--say` | fixed inputs and outputs; `ls -l` through the filter |
| SPEC §4 | stamps accepted as instants, e-mail addresses and `user@host` rejected, filter leaves both alone |
| man page | renders with `man --warnings` without output |
| completions | bash: loaded and called. zsh 5.9 and fish 3.7: loaded and queried in the ubuntu:24.04 container (`make -C ../linux deb-test`) |

## Not verified

- **The clock has never actually been set by this program**, by design of the test rules.
  The `clock_settime` success path, its messages, and the `settimeofday` variant
  (`-DEMT_USE_SETTIMEOFDAY`, compiled only) are unexecuted.
- `emt at --atd`: at(1) is not installed here; the job text is only printed and inspected.
- `emt cron` under crons other than the two tested (Ubuntu's cron 3.0pl1 and cronie 1.7.1), e.g. busybox crond, fcron, macOS cron.
- Anything on macOS or the BSDs.

## Known limits

- Scheduling, `--set` and `unix-ns` need the instant to fit 64-bit nanoseconds (1677–2262).
  Printing and converting work for week-years ±999 999 999.
- `emt timer` for a day of the week-year other than day 0 (and days 0–6 generally only by
  accident) lists explicit dates for `--years` years; the unit says so and must be regenerated.
- English weekday names only.
