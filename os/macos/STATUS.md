# STATUS: os/macos

**Draft 6 (2026-12-10):** the xbar menu now shows "Thursday · week 50 · Q4" and
"the 11th Thursday of Q4 2026" instead of the 0-based week and quarter; its pure-sh words were
checked against all 375 `words` rows from 1970 on under dash, bash, `bash --posix` and busybox sh,
0 failures. The draft-6 code then passed both macOS jobs on GitHub's runners (run 48656227409:
macOS 26.7 arm64 and 15.7 Intel; libemt 879 655 checks, `emt` 188 passed with 3 skips, the real
clock set, launchd, xbar and Homebrew steps all passed). The counts in the next paragraph are of
the draft-5 code.

**Ran on macOS** (GitHub's hosted runners on 2026-12-10: macOS 26.7.2 on Apple silicon with
Apple clang 21, and macOS 15.7.9 on Intel with Apple clang 17). The C library and `emt` built
with no diagnostics and passed their suites (libemt 831 111 checks, `emt` 147 passed with 3 BSD/systemd skips), **`sudo emt --set`
really set the system clock** from a stamp, read back with `emt` and `date -u` and restored, the
launchd agent fired its job within 0.2 s after the EMT instant (never early), the xbar plugin's output agrees with
`emt`, and the Homebrew formula installed, tested and uninstalled from a local tap. Never
done: the plugin inside xbar or SwiftBar, behaviour across sleep, and macOS before 15.

Licence: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE` in this directory); the Homebrew
formula says `license any_of: ["MIT", "Apache-2.0"]`. Its `url` and `sha256` remain placeholders
until a release is tagged (owner step).

## Checked on Linux (2026-12-10)

`tests/run-tests.sh` (host) and `tests/portability-in-container.sh` (alpine:3.20):

| What | Result |
|---|---|
| `libs/c` and `os/cli` built with **clang 17.0.6** and with gcc 13.2, both on **musl**, `-std=c99 -Wall -Wextra -Werror -pedantic` | no warnings; `libs/c` vectors 831 111 checks, 0 failures per compiler; `os/cli` suite 144 passed, 3 skipped per compiler |
| `-DEMT_USE_SETTIMEOFDAY` variant | compiles with both; `--dry-run` works (the `settimeofday` call itself later ran on the CI Macs, below) |
| xbar/SwiftBar plugin arithmetic | 5 359 vector instants (1970 on) under dash, bash, `bash --posix`, busybox sh and zsh in sh emulation: 0 failures each |
| plugin output | title line, two separators, `--stamp`, `--words` (and in the leap week) |
| plugin words (draft 6) | display line and quarter form for 375 `words` rows (1970 on), same shells, 0 failures |
| launchd plist | parses with Python `plistlib`; arguments as intended |
| Homebrew formula | `ruby -c` syntax only (Ruby 3.3 in the container) |

This is evidence that the C is portable POSIX and not tied to glibc or gcc. It is **not** a
macOS build: Darwin's headers, libc, `getopt_long`, `poll` on pipes, and time-zone database were
not involved. clang did find one diagnostic gcc had not (since fixed), so expect that a real
macOS build may find another.

## Ran on macOS (GitHub-hosted runner, workflow `.github/workflows/os.yml`, job "macOS")

Machines: `macos-26-arm64` image 20261130.0538: macOS 26.7.2 (25G332), arm64, Apple clang 21.0.0
(Xcode 26.6), GNU make 3.81, Python 3.15, `/bin/bash` 3.2.57, zsh 5.9, Homebrew 7.0; and
`macos-15` (Intel) image 20260824.0482: macOS 15.7.9, x86_64, Apple clang 17.0.0. Network time
was already off on both images. The workflow follows the numbered script below; the numbers
are from the arm64 Mac unless an Intel figure is given, and both passed every step:

| Step | Result |
|---|---|
| 2. libemt, Darwin branch of `libs/c/Makefile` | no compiler diagnostics with `-Werror -pedantic`; 831 111 checks, `test_api` 216 static and 216 through `libemt.0.dylib` (the `install_name_tool -change ... @loader_path` line works), the same under ASan + UBSan, `fuzz_parse` 3 000 000 inputs, 0 failures |
| 3. `emt` with Apple clang | builds clean; all seven exact outputs match (including `TZ=America/Chicago ... -l -I` = `2026-12-10T06:48:57-06:00`) |
| 4. its test suite | **147 passed, 0 failed, 3 skipped**: "this ls has no --time-style (BSD ls)", "systemd-analyze not installed", "no systemd user session", as predicted; the unprivileged `--set` section ran |
| 5. static tests with the real `/bin/sh` | plugin stamp for 5 359 instants: 0 failures each under dash, bash, `bash --posix`, zsh (busybox absent); `plutil -lint` OK; the plugin's title equals `emt -p 3` (after the SIGPIPE fix to the check, both Macs) |
| 6. install/uninstall in a scratch prefix | files as listed; man page renders; uninstall leaves nothing. **Found and fixed:** the installed dylib kept the install name of the earlier build (`/usr/local/lib/...`), so a program linked against `/tmp/emt-prefix/lib` failed with "Library not loaded"; `make install` now resets the install name, and after the fix the program prints `2026@346.534` (seen on both Macs) |
| 7. **real clock set** (`../ci/clock-set.sh`), both Macs | unprivileged `emt --set` fails with EPERM, changes nothing; `--dry-run` changes nothing; `sudo emt --set <stamp 3 md ahead>` stepped the clock +258.56 s (against the monotonic clock), `emt` read the target back 90 ms after, `date -u` agreed; held 5 s; `sudo emt -s <time alone>` kept the date; restored from the monotonic clock to within 93 ms. Intel: +258.79 s, read back 41 ms after, restored within 121 ms. A later arm64 run (image 20261207.0551) set and read back the same way but restored 206 ms short, past the script's 200 ms bound: the restore target was computed before `sudo` started; the script now restores with a relative `emt --set=-<offset>d`, which emt computes at the moment it sets the clock. With that, run 48608219329 passed on both Macs: restore within 54 ms (arm64) and 7 ms (Intel) of true time. `sntp -sS time.apple.com` timed out on the runner (no NTP egress), so the restore above is what put the time back |
| 7. again, `-DEMT_USE_SETTIMEOFDAY` variant | the same real clock set passed on both Macs: read back 80 ms (arm64) and 44 ms (Intel) after the target, restored within 11 and 6 ms. Found: its dry run printed `clock_settime(...)` instead of the `settimeofday` call it makes; fixed |
| 8. launchd (`ci/launchd.sh`) | `plutil -lint` OK; `launchctl bootstrap gui/501` works; the job ran exactly once, **59 ms after** its EMT instant (Intel: 195 ms) (never early); KeepAlive started the next day's wait; `bootout` removes it. Right after bootstrap `launchctl print` can say `state = xpcproxy` for a moment before `running` |
| 9. Homebrew (`ci/brew.sh`) | from a local tap with a tarball of the checkout: `brew install --build-from-source` (20 files), the brewed `emt` works, `brew test` (CLI checks and a C program linked against the brewed libemt) passes, `brew style` no offenses, `brew uninstall` clean. `brew audit --strict` complains as expected (no licence, placeholder `url`) |
| 10. zsh prompt helper | `emt_stamp` equals `emt -p 3`; `emt_prompt_install` sets the prompt; bash 3.2 helper too |

## Never executed

- How long a step survives with "Set time and date automatically" ON (the runner had it off,
  and its `sntp` cannot reach a server).
- The plugin inside xbar or SwiftBar (only its output was checked).
- launchd behaviour across sleep and wake.
- macOS versions before 15.
- The formula's real `url`, `sha256` and `head`: still placeholders, there is no release tarball.
- `ls -l -D ... | emt filter` with BSD `ls`.

## To build and test on a Mac

This is the script for whoever gets a Mac. It was followed, automated, on GitHub's macOS 26
arm64 runner (results above); a step that does not behave as written on your Mac is a finding. Run everything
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

    make -C libs/c && make -C libs/c check; echo "exit $?"
    ls -l libs/c/build/libemt.a libs/c/build/libemt.0.1.dylib libs/c/build/emt.pc

(`make check` alone builds only what the tests need, not `libemt.a` or `emt.pc`.)
If `make check` stops at `test_shared` with "Library not loaded", report the message, then run
the rest with `make -C libs/c test-asan fuzz`.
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

**4. The tool's test suite.** Expected on macOS (seen on macOS 26): the last line reads
`emt CLI tests: 147 passed, 0 failed, 3 skipped`, and the three `SKIP` lines are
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
    # (to take only the first line, capture the output first: piped straight into head, the
    #  plugin's later echo lines die with "Broken pipe", which a pipefail shell reports)
    [ "$(sh os/macos/xbar/emt.30s.sh --stamp 1796906937)" = 2026@346.533 ] && echo plugin-ok

**6. Install and uninstall into a scratch prefix** (no sudo).

    make -C os/cli install PREFIX=/tmp/emt-prefix && make -C libs/c install PREFIX=/tmp/emt-prefix
    find /tmp/emt-prefix -type f | sort          # bin/emt, share/man/man1/emt.1, 3 completions, 2 headers, libemt.a, libemt.0.1.dylib, emt.pc
    otool -D /tmp/emt-prefix/lib/libemt.0.1.dylib  # its install name: /tmp/emt-prefix/lib/libemt.0.1.dylib
    MANPATH=/tmp/emt-prefix/share/man man emt | head -5
    make -C os/cli uninstall PREFIX=/tmp/emt-prefix && make -C libs/c uninstall PREFIX=/tmp/emt-prefix
    find /tmp/emt-prefix -type f                  # nothing

**7. Setting the clock.** First without privilege, which must change nothing:

    os/cli/build/emt --set now --dry-run          # ends: emt: dry run: nothing was changed
    os/cli/build/emt --set now; echo "exit $?"    # "cannot set the system clock: Operation not permitted", exit 1

Then, only on a machine where a wrong clock for a minute is acceptable (this ran on the CI Mac).
Note the time on another device first.

    sudo systemsetup -getusingnetworktime                       # note the answer
    sudo systemsetup -setusingnetworktime off
    os/cli/build/emt -p 5; date -u
    sudo os/cli/build/emt --set +1md                            # steps the clock forward 86.4 s; prints the new stamp
    os/cli/build/emt -p 5; date -u                              # both about 86 s ahead of the other device
    sudo os/cli/build/emt --set=-1md                            # steps it back (note the = before a minus sign)
    sudo sntp -sS time.apple.com                                # force a sync (timed out on the CI Mac)
    sudo systemsetup -setusingnetworktime on                    # restore, if it was on before
    os/cli/build/emt -p 5; date -u                              # agrees with the other device again

Also try `sudo os/cli/build/emt --set +1md` with network time left ON and report how long the
step survives (this documents the interaction with `timed`). Restore as above.

**8. launchd.** Edit the two paths in the plist (the `emt` binary: use the absolute path of
`os/cli/build/emt` or an installed one; keep `/usr/bin/logger`), and change `250emt` to a time
about 2 millidays ahead (`os/cli/build/emt -d +2md -f time`). Then:

    cp os/macos/launchd/com.earthmetrictime.example-daily.plist ~/Library/LaunchAgents/
    launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.earthmetrictime.example-daily.plist
    launchctl print gui/$(id -u)/com.earthmetrictime.example-daily | grep -E 'state|pid'      # state = running (xpcproxy for a moment right after bootstrap)
    # after the chosen time has passed:
    log show --last 10m --predicate 'process == "logger"' | grep emt        # the message, once
    launchctl print gui/$(id -u)/com.earthmetrictime.example-daily | grep -E 'state|runs'     # running again, runs = 2
    launchctl bootout gui/$(id -u)/com.earthmetrictime.example-daily
    rm ~/Library/LaunchAgents/com.earthmetrictime.example-daily.plist

Report the difference between the chosen time and the timestamp of the log line.

**9. Optional: menu bar and Homebrew.** Install SwiftBar or xbar, copy `os/macos/xbar/emt.30s.sh`
into its plugin folder, `chmod +x` it; the stamp should appear in the menu bar and "Copy stamp"
should put it on the clipboard (`pbpaste`). For the formula, `os/macos/ci/brew.sh` does what
worked on the CI Mac: a local tap (`brew tap-new --no-git`) holding the formula with `url`
pointed at a `git archive` tarball of the checkout and its `sha256`, then
`brew install --build-from-source`, `brew test`, `brew audit --strict` (complains about the
missing licence and the placeholder homepage/url), `brew uninstall`. The `--HEAD ./emt.rb` route in the formula's
header comment was not tried.

**10. zsh prompt helper.**

    zsh -fc 'source os/linux/shell/emt.zsh; a=$(emt_stamp 3); b=$(os/cli/build/emt -p 3); echo $a $b'    # the same stamp twice

**Report back:** the versions from the prerequisites; exit status and last lines of steps 2
and 4; every FAIL/SKIP line; every compiler diagnostic; for step 7 whether the step happened,
its measured size, and what `timed` did; for step 8 the firing delay; anything in this file or
in README.md that was wrong.
