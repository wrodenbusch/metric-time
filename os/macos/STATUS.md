# STATUS: os/macos

**UNTESTED. No part of this has been compiled or run on macOS.** There was no Mac. What follows
separates what was checked on Linux from what has never executed anywhere.

Licence: none chosen by the project owner. The Homebrew formula has no `license` line and says
why; Homebrew core would not accept it as is.

## Checked on Linux (2026-12-10)

`tests/run-tests.sh` (host) and `tests/portability-in-container.sh` (alpine:3.20):

| What | Result |
|---|---|
| `libs/c` and `os/cli` built with **clang 17.0.6** and with gcc 13.2, both on **musl**, `-std=c99 -Wall -Wextra -Werror -pedantic` | no warnings; `libs/c` vectors 831 111 checks, 0 failures per compiler; `os/cli` suite 144 passed, 3 skipped per compiler |
| `-DEMT_USE_SETTIMEOFDAY` variant | compiles with both; `--dry-run` works; the `settimeofday` call itself never executed |
| xbar/SwiftBar plugin arithmetic | 5 359 vector instants (1970 on) under dash, bash, `bash --posix`, busybox sh and zsh in sh emulation: 0 failures each |
| plugin output | title line, two separators, `--stamp` |
| launchd plist | parses with Python `plistlib`; arguments as intended |
| Homebrew formula | `ruby -c` syntax only (Ruby 3.3 in the container) |

This is evidence that the C is portable POSIX and not tied to glibc or gcc. It is **not** a
macOS build: Darwin's headers, libc, `getopt_long`, `poll` on pipes, and time-zone database were
not involved. clang did find one diagnostic gcc had not (since fixed), so expect that a real
macOS build may find another.

## Never executed

- Compiling anything with Apple clang against the macOS SDK; the `uname -s` = `Darwin` branch
  of `libs/c/Makefile` (`.dylib`, `-install_name`).
- `emt --set` on macOS, with either system call; the interaction with `timed`.
- The plugin inside xbar or SwiftBar; macOS's `/bin/sh` (bash 3.2 in POSIX mode) and BSD `date`.
- launchd loading the agent; behaviour across sleep and wake.
- `brew install`, `brew audit`, `brew test`. The formula's `url`, `sha256` and `head` are
  placeholders: there is no release tarball and no public repository.
- `ls -l -D ... | emt filter` with BSD `ls`.

## To build and test on a Mac

This is the script for whoever (or whichever agent) gets a Mac. It has itself never been
followed: a step that does not behave as written is a finding, not your mistake. Run everything
as a normal user in Terminal unless a step says `sudo`. Nothing before step 7 can change the
clock.

**Prerequisites.** macOS 12 or later (10.12 is the minimum for `clock_settime`; older needs
`-DEMT_USE_SETTIMEOFDAY`, see README). Xcode Command Line Tools (`xcode-select --install`),
which provide Apple clang, GNU make 3.81, git, and `/usr/bin/python3`. Check:

    cc --version && make --version | head -1 && python3 --version && bash --version | head -1

Nothing else is required. Homebrew is only needed for step 9. Record the output of the line
above and of `sw_vers` and `uname -m` in the report.

**1. Get the code.**

    git clone <repository URL> emt && cd emt && git log --oneline | head -1

**2. The C library.** Expected: three result lines ending `0 failures`
(`831111 checks`, `test_api: 216 checks` twice), then the same again under ASan/UBSan, then
`fuzz_parse: 3000000 inputs, ... 0 failures`; exit status 0.

    make -C libs/c check; echo "exit $?"
    ls -l libs/c/build/libemt.a libs/c/build/libemt.0.dylib libs/c/build/emt.pc

If `make check` stops at `test_shared` with "Library not loaded", that is the
`install_name_tool` line in `libs/c/Makefile` (Darwin branch, never executed): report the
message, then run the rest with `make -C libs/c test-asan fuzz`.
If the compiler stops on a warning (`-Werror`), copy the diagnostic into the report and continue
with `make -C libs/c check STRICT="-std=c99 -Wall -Wextra"`.

**3. The tool.**

    make -C os/cli; echo "exit $?"
    os/cli/build/emt --version          # emt 0.1.0 (libemt 0.1.0, specification 1.0-draft5)
    os/cli/build/emt                    # a stamp, e.g. 2026@346.534
    os/cli/build/emt -d 2026-12-10T12:48:57.6Z        # exactly: 2026@346.534
    os/cli/build/emt -I -d 2026@346.534               # exactly: 2026-12-10T12:48:57Z
    os/cli/build/emt -d 2027-01-01 -f date            # exactly: 2026@368
    os/cli/build/emt -d 534emt --say                  # exactly: five thirty-four E M T
    os/cli/build/emt add 2026@346.534 62.5md          # exactly: 2026@346.596
    TZ=America/Chicago os/cli/build/emt -l -I -d 2026@346.534   # exactly: 2026-12-10T06:48:57-06:00
    os/cli/build/emt cal | head -8
    os/cli/build/emt explain

**4. The tool's test suite.** It was written on Linux and made tolerant of BSD tools where
that was foreseeable. Expected on macOS (a prediction, not a measurement): the last line reads
`emt CLI tests: N passed, 0 failed, 3 skipped` with N near 145, and the three `SKIP` lines are
"this ls has no --time-style", "systemd-analyze not installed" and "no systemd user session".
The section "set (real path must fail cleanly without privilege)" must RUN, not skip, when you
are not root: it calls `emt --set now` and requires exit 1 and "Operation not permitted".

    EMT=build/emt os/cli/tests/run-tests.sh 2>&1 | tee /tmp/emt-cli-test.txt | tail -5
    grep -E '^(FAIL|SKIP)' /tmp/emt-cli-test.txt

Report every `FAIL` line verbatim. Candidates: `touch -d` with an ISO string, `--local` zone
names, the timing bounds of `at --wait` and `watch` on a loaded machine.

**5. Static tests of this directory**, now with the real `/bin/sh`. Expected: one
"plugin stamp for 5359 instants (1970 on), 0 failures" line per shell found, then five `ok`
lines, then `macos static tests: all passed` (`ruby` exists on macOS, so the formula's syntax is
checked too).

    sh os/macos/tests/run-tests.sh
    plutil -lint os/macos/launchd/com.earthmetrictime.example-daily.plist     # ...: OK
    sh os/macos/xbar/emt.30s.sh                    # first line: a stamp, then "| font=Menlo size=13"
    [ "$(sh os/macos/xbar/emt.30s.sh --stamp 1796906937)" = 2026@346.533 ] && echo plugin-ok

**6. Install and uninstall into a scratch prefix** (no sudo).

    make -C os/cli install PREFIX=/tmp/emt-prefix && make -C libs/c install PREFIX=/tmp/emt-prefix
    find /tmp/emt-prefix -type f | sort          # bin/emt, share/man/man1/emt.1, 3 completions, 2 headers, libemt.a, libemt.0.dylib, emt.pc
    MANPATH=/tmp/emt-prefix/share/man man emt | head -5
    make -C os/cli uninstall PREFIX=/tmp/emt-prefix && make -C libs/c uninstall PREFIX=/tmp/emt-prefix
    find /tmp/emt-prefix -type f                  # nothing

**7. Setting the clock.** First without privilege, which must change nothing:

    os/cli/build/emt --set now --dry-run          # ends: emt: dry run: nothing was changed
    os/cli/build/emt --set now; echo "exit $?"    # "cannot set the system clock: Operation not permitted", exit 1

Then, only on a machine where a wrong clock for a minute is acceptable, the path that has never
run anywhere. Note the time on another device first.

    sudo systemsetup -getusingnetworktime                       # note the answer
    sudo systemsetup -setusingnetworktime off
    os/cli/build/emt -p 5; date -u
    sudo os/cli/build/emt --set +1md                            # steps the clock forward 86.4 s; prints the new stamp
    os/cli/build/emt -p 5; date -u                              # both about 86 s ahead of the other device
    sudo os/cli/build/emt --set=-1md                            # steps it back (note the = before a minus sign)
    sudo systemsetup -setusingnetworktime on                    # restore; then, to force a sync:
    sudo sntp -sS time.apple.com
    os/cli/build/emt -p 5; date -u                              # agrees with the other device again

Also try `sudo os/cli/build/emt --set +1md` with network time left ON and report how long the
step survives (this documents the interaction with `timed`). Restore as above.

**8. launchd.** Edit the two paths in the plist (the `emt` binary: use the absolute path of
`os/cli/build/emt` or an installed one; keep `/usr/bin/logger`), and change `250emt` to a time
about 2 millidays ahead (`os/cli/build/emt -d +2md -f time`). Then:

    cp os/macos/launchd/com.earthmetrictime.example-daily.plist ~/Library/LaunchAgents/
    launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.earthmetrictime.example-daily.plist
    launchctl print gui/$(id -u)/com.earthmetrictime.example-daily | grep -E 'state|pid'      # state = running
    # after the chosen time has passed:
    log show --last 10m --predicate 'process == "logger"' | grep emt        # the message, once
    launchctl print gui/$(id -u)/com.earthmetrictime.example-daily | grep -E 'state|runs'     # running again, runs = 2
    launchctl bootout gui/$(id -u)/com.earthmetrictime.example-daily
    rm ~/Library/LaunchAgents/com.earthmetrictime.example-daily.plist

Report the difference between the chosen time and the timestamp of the log line.

**9. Optional: menu bar and Homebrew.** Install SwiftBar or xbar, copy `os/macos/xbar/emt.30s.sh`
into its plugin folder, `chmod +x` it; the stamp should appear in the menu bar and "Copy stamp"
should put it on the clipboard (`pbpaste`). For the formula, `head` in
`os/macos/homebrew/emt.rb` must first point at a reachable git URL of this repository; then
`brew install --build-from-source --HEAD ./os/macos/homebrew/emt.rb && brew test emt && brew audit --strict emt`
(the audit is expected to complain about the missing licence and the placeholder `url`).

**10. zsh prompt helper.**

    zsh -fc 'source os/linux/shell/emt.zsh; a=$(emt_stamp 3); b=$(os/cli/build/emt -p 3); echo $a $b'    # the same stamp twice

**Report back:** the versions from the prerequisites; exit status and last lines of steps 2
and 4; every FAIL/SKIP line; every compiler diagnostic; for step 7 whether the step happened,
its measured size, and what `timed` did; for step 8 the firing delay; anything in this file or
in README.md that was wrong.
