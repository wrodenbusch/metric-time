# STATUS: os/cli (the `emt` tool, 0.1.0)

Implements specification **draft 7**: on top of draft 6 (1-based week and quarter labels, dates in
words, `emt next`), `emt add` accepts `dd`/`cd` and durations in words ("2 centi"), `emt diff`
writes `dd`/`cd` and words (`-w`, `--formal`), and moons appear in `-f words-moon`, `fields`/`json`,
`emt is moon=` and `explain`. Draft 7 was built and tested on the Linux development machine on
2026-12-11: 554 passed, 0 failed, and 547 passed with 1 skipped under ASan + UBSan, including
`vector_cli` (17 106 checks through the binary, now with the moons, moons_bad, duration_units,
duration_words, duration_words_ok and duration_words_bad sections). The draft-6 code passed
GitHub's runners on 2026-12-10 (run 48656227409: Ubuntu x86-64 and arm64 538 passed, macOS 26.7
arm64 and 15.7 Intel 188 passed with 3 skips each, MSYS2 on Windows 180 passed with 3 skips); the
draft-7 code has not been run there yet. The counts in the next paragraph are of the draft-5 code.

Verified on Linux x86-64 (Ubuntu 24.04, gcc 13.3.0, glibc 2.39, systemd 255) on 2026-12-10, and
built and tested with a second C library and compiler in a container (below).
Also built and tested on GitHub's hosted runners: **macOS 26.7 arm64** with Apple clang 21 and **macOS 15.7 Intel** with
Apple clang 17 (147 passed each, 0 failed, 3 skipped; see `../macos/STATUS.md`), Ubuntu 24.04 (497 passed), and
under MSYS2 on Windows Server 2025 (139 passed, 3 skipped). **On those throw-away machines only,
`sudo emt --set` really set the system clock** on Linux and macOS, read back with `emt` and
`date -u`, and restored (`../ci/clock-set.sh`).

Licence: none chosen by the project owner; no LICENSE file.

## Compiled

`-std=c99 -Wall -Wextra -Werror -pedantic`, no warnings, with: gcc 13.3 / glibc; gcc 13.2 / musl
and clang 17.0.6 / musl (alpine:3.20 container). Also an ASan + UBSan build.

## Run: `make test`

`tests/run-tests.sh` against the normal binary: **538 passed, 0 failed, 0 skipped** (2026-12-10,
draft 6); against the ASan/UBSan binary with the slow tests off: 531 passed, 1 skipped, no
sanitizer reports. In the
alpine container: 144 passed, 3 skipped, for each of gcc and clang (no systemd there, and the
suite refuses to try the real clock-setting path as root).

What those checks are:

| Area | How it is verified |
|---|---|
| Conversion, every output form | 411 rows sampled evenly from `vectors/vectors.json` `instants` (years −5000 to 20000) through the binary: fields, a 14-form template, ISO 8601 both ways against an independent Gregorian computation in the test, restricted and URL forms, Unix time. All `parse_ok`, `time_ok`; all `parse_bad`, `time_bad` rejected with exit 2. Draft-5 sections: every 4th `roundtrip` row (12/14/18-digit stamps and MJD in, exact nanoseconds out, and the same string back), all `duration_ok`/`duration_bad` through `emt add`, every 4th `duration_roundtrip` row through `emt add` and `emt diff`, all 1 000 `spoken` rows through `--say`. Draft-6 sections: every `words` row (the five label fields
through `-f fields`, all six `-f words-*` styles and `+%P`, and each written form read back with
`-d` to the same date), all `words_bad` rejected with exit 2, all `next_quarterly` rows through
`emt next`. 15 498 checks. The full vector set is exercised by `libs/c`; this is a sample because each check is a process. |
| `--local` | US Central in winter and summer, India (+05:30), and that zoneless input is UTC without it |
| `--set --dry-run` | prints the exact `timespec`, the stamp, ISO; a time alone keeps the date; refuses before 1970 and beyond the clock's range |
| `--set` for real | **only** as an unprivileged process, **only** with the target `now`: asserts exit 1, "Operation not permitted", "Nothing was changed". Skipped automatically when run as root or with any capability. On the development machine the successful path is never executed; it ran on the CI runners (row below). |
| `--set` for real, privileged (CI runners only) | `sudo emt --set <stamp>` and `sudo emt -s <time alone>` on Ubuntu 24.04 (chrony stopped), macOS 26.7 arm64 and macOS 15.7 Intel: the clock stepped by the expected +259 s (measured against the monotonic clock), `emt` read the target back within 1 ms (Linux) and 41-90 ms (macOS), `date -u` agreed, the step held 5 s, the restore landed within 17 ms (Linux) and 93-121 ms (macOS) of true time. |
| `cal` | 2026 shows days 000–370 exactly once each with the leap week apart; 2027 shows 000–363; Gregorian Mondays; highlighting |
| `timer` | every generated `OnCalendar=` line is fed to `systemd-analyze calendar`; the instants systemd says it will fire at are converted back with `emt` and must satisfy the schedule (daily, sub-second, weekly, day of week-year incl. a leap-week day, day of quarter, periodic). Unit files pass `systemd-analyze verify`. |
| `at` | `--wait` measured (waits 1.728 s for `+0.02md`); `--grace`; a passed time alone means tomorrow; `--systemd` really scheduled through `systemd-run --user` and the job observed to fire |
| `cron` | line shapes, `%` escaping, weekday mapping, sub-minute and week-year guards. Run under real cron daemons in containers (`make -C ../linux cron-test`): see `../linux/STATUS.md` |
| `watch` | ticks on the 0.864 s grid; exits at once when its reader goes away |
| `filter`, `is`, `diff`, `add`, `explain`, `--say` | fixed inputs and outputs; `ls -l` through the filter |
| draft 6 | `cal` labels (weeks from 1, Q1–Q4, "Today is … Thursday · week 50 · Q4"), `explain` shows the labels and all written forms, `--words`, `-f words-*`, Autumn read as Fall, words with `+DURATION`, a leap-week day in a short year rejected, `%V %i %q %k %P`, json labels (`null` in the leap week), `is iso-week= iso-weekday= quarter-number= week-of-quarter=`, `emt next` (unquoted, `-n`, `last`, strictly after) and its rejections (wrong suffix, 14th, lower-case weekday, "of the year") |
| SPEC §4 | stamps accepted as instants, e-mail addresses and `user@host` rejected, filter leaves both alone |
| man page | renders with `man --warnings` without output |
| completions | bash: loaded and called. zsh 5.9 and fish 3.7: loaded and queried in the ubuntu:24.04 container (`make -C ../linux deb-test`) |

## Not verified

- The clock has been set by this program only on throw-away CI virtual machines (above). The
  `settimeofday` variant also ran there (Linux and both Macs).
- `emt at --atd`: at(1) is not installed here; the job text is only printed and inspected.
- `emt cron` under crons other than the two tested (Ubuntu's cron 3.0pl1 and cronie 1.7.1), e.g. busybox crond, fcron, macOS cron.
- The BSDs; macOS's own cron; `emt at --wait` across sleep on a laptop.

## Known limits

- Scheduling, `--set` and `unix-ns` need the instant to fit 64-bit nanoseconds (1677–2262).
  Printing and converting work for week-years ±999 999 999.
- `emt timer` for a day of the week-year other than day 0 (and days 0–6 generally only by
  accident) lists explicit dates for `--years` years; the unit says so and must be regenerated.
- English weekday names only.
