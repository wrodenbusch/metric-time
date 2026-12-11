# STATUS: os/linux

**Draft 6 (2026-12-10):** the desktop JS core and its GNOME and
Plasma copies gained the 1-based labels and dates in words (tested against all 377 `words` and 17
`words_bad` rows, 152 927 checks in all); the Plasma popup, the waybar tooltip and `emt cal`/`explain`
now show "Thursday · week 50 · Q4"; `tests/run-tests.sh` passed 59, 0 failed, 2 skipped. On GitHub's
runners (run 48656227409) the draft-6 code passed the `ubuntu-24.04` job (`linux tests` 60 passed,
JS core 152 927 checks, the real clock set), the arm64 job, the headless GNOME Shell job (the
label shows and ticks, no JS error) and the Plasma 6 job (applet loads, `qmllint` clean); the
details in the next paragraph are from the draft-5 runs.

Verified on Linux x86-64 (Ubuntu 24.04, gcc 13.3.0, glibc 2.39, systemd 255) both on the
development machine and on GitHub's hosted `ubuntu-24.04` runner (image 20261129.29, kernel
7.0.0-aws), where everything below also ran, plus what the development machine could not do:
**the system clock was really set from a stamp** with `sudo emt --set`, read back with `emt` and
`date -u`, and restored (see "On GitHub's runners"). **The GNOME Shell extension loaded and ran
in a real GNOME Shell 46** (headless, ubuntu-24.04) and **the Plasma applet loaded in Plasma 6.6**
(`plasmoidviewer`, Fedora 42 container); neither has been seen on a physical screen by a person.
The arm64 `.deb` was installed and run on GitHub's `ubuntu-24.04-arm` runner, clock set included.
The waybar/polybar/i3 snippets remain untested in the bars themselves.

Licence: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE` in this directory). The Plasma
`metadata.json` says `MIT OR Apache-2.0`; the `.deb` carries `usr/share/doc/emt/copyright` in the
machine-readable Debian format and its description names the licence.

Nothing has set the development machine's clock; the real clock set ran only on throw-away CI
virtual machines (`../ci/clock-set.sh`, which refuses to run anywhere else).

## `make test` (exit 0)

| Suite | Result |
|---|---|
| `libs/c` `make check` | see `../../libs/c/STATUS.md` |
| `../cli` `make test` | 538 passed (draft 6); see `../cli/STATUS.md` |
| `preload` `make test` | core: 400 082 checks under ASan + UBSan, 0 failures; real programs: **49 passed, 0 failed, 0 skipped** |
| `tests/run-tests.sh` | **59 passed, 0 failed, 2 skipped** (draft 6: zsh absent on the host, covered in the container; the preload shim not built in that run, so `emtrun` was skipped) |

`make deb-test` (ubuntu:24.04 container): **29 checks, all passed**. `make cron-test`: 3 container runs, 9 checks, all passed. `make deb-arm64`: built, not run.

## By piece

| Piece | Status | Evidence |
|---|---|---|
| `emt` | verified | `../cli/STATUS.md` |
| `emt timer` / `emt at` with systemd | verified | `systemd-analyze calendar` on every generated line; `systemd-analyze verify` on the units; a real job scheduled with `systemd-run --user` and seen to fire. A timer unit has **not** been enabled and left to fire on its schedule. |
| `emt cron` | verified under two real cron daemons, in containers | `make cron-test`: generated lines installed as a crontab inside an ubuntu:24.04 container and left to fire. **Ubuntu cron 3.0pl1-184, zone UTC:** a sub-minute daily job fired 3 ms after its instant, a week-year job guarded by `emt is` fired on the right day and not on the same weekday a week earlier, a `%` in the command survived (4/4). **cronie 1.7.1, zone Asia/Kolkata:** the same 4/4, so cronie honours `CRON_TZ=UTC`. **Ubuntu cron, zone Asia/Kolkata:** no job fired at the UTC time, i.e. that cron ignores `CRON_TZ`; this is asserted, and is why the help text says to run such machines in UTC or use `emt timer`. One firing each; no multi-day run. |
| LD_PRELOAD shim, strftime hook | verified on real programs | a C program (`strftime` local/UTC/hand-built `tm`, `wcsftime`, `ctime`, `ctime_r`, `asctime`, buffer limits, fixed-offset users), Python (`time.strftime`, `datetime.strftime`, `logging`), Perl `POSIX::strftime`, bash `printf %()T`, gawk `strftime()`, `git log --date=format:`, tmux formats. Expected values come from the `emt` tool. Also asserted **not** reached: GNU `date`, GNU `ls`, Python `time.ctime`, Perl `scalar localtime`, git's built-in date styles, C++ `std::put_time`, static busybox. |
| LD_PRELOAD shim, `tm_zone` hook | verified | GNU `ls -l --time-style=+%Z` on 41 files, GNU `date +%Z`, with and without `-u` |
| shim on musl, in threads, in long-running daemons | **not tested** (arm64 glibc: tested, see the `.deb` row) | |
| `shell/emt.bash` | verified | pure-shell `emt_stamp` on all 5 359 vector instants from 1970 on, at 0, 3 and 5 digits; prompt install/uninstall; `els`; `emtrun`. The bash < 5 fallback path (no `EPOCHREALTIME`) was run once by hand, not in the suite. |
| `shell/emt.zsh` | verified in container | same 5 359 instants × 3 under zsh 5.9; prompt install/uninstall |
| `shell/emt.fish` | verified in container | parses; helpers and `els` run under fish 3.7.0 |
| completions | verified | bash on host and in container; zsh registers `_emt`; fish completes subcommands and forms |
| `emt-bar` | verified | output of every mode; waybar lines are valid JSON; ticks on the 0.864 s grid; exits when its reader leaves; i3status wrapper on recorded input in both formats |
| tmux status line | verified | a real tmux client on a pseudo-terminal drew the stamp via `statusbar/tmux.conf` |
| waybar, polybar, i3blocks, i3bar | **UNTESTED in the bars themselves** | none installed; `waybar.jsonc` parses as JSON once comments are stripped |
| GNOME Shell extension | **ran in GNOME Shell 46.0** (headless, ubuntu-24.04 runner) | `ci/gnome.sh`: schema compiles; `gnome-shell --headless` started; the extension reached state ACTIVE; in augment mode a label in the panel's clock box showed the present stamp and ticked; replace mode hid the stock clock text; a settings change altered the reading live; disable restored the clock and removed the label; re-enable worked; no JS error from the extension in the shell log (12/12). Not seen on a real display by a person; the preferences window (`prefs.js`, `Adw.SpinRow`) was not opened; GNOME 47-49 not tried. It uses the private `dateMenu._clockDisplay`, with a fallback. |
| KDE Plasma applet | **loaded in Plasma 6.6.4** (Qt 6.10.2, Fedora 42 container on the ubuntu-24.04 runner) | `ci/plasma.sh`: `qmllint` on all three QML files: no errors (warnings: unqualified access to `root`/`cfg_form`, one unused import); `kpackagetool6` installs, lists and removes it; `plasmoidviewer -a org.earthmetrictime.clock` (offscreen) kept running with the applet for 20 s and logged no QML error naming the applet's files. Not placed on a real panel; the configuration page and the clock's visual output were not inspected. |
| desktop JS core | verified | `desktop/js/emt-core.js` in node on all 6 576 vector instants (floored to the millisecond, including the 1-based labels), 863 years, all 377 `words` rows (labels, six styles, read back, Autumn) and all 17 `words_bad`, 152 927 checks; both packaged copies are byte-identical to it (GNOME's plus an export line) |
| `make install` / `uninstall` | verified | into a `DESTDIR`: 16 expected files present, binary runs, uninstall leaves no file |
| `.deb` | verified | built with `dpkg-deb`; in an `ubuntu:24.04` container: `dpkg -i`, tool, man page, shim, completions, `dpkg -r` leaves nothing. Not lintian-clean and not a Debian source package. **arm64:** `make deb-arm64` cross-compiles the package in a container (gcc-aarch64-linux-gnu). On GitHub's `ubuntu-24.04-arm` runner (image 20261129.199) that cross-built package was **installed and run**: `dpkg -i`, the binary is AArch64 ELF and gives `2026@346.534`, the `emt` test suite against the packaged binary passed 497 of 497, the packaged preload shim rewrote Python's `strftime`, the real clock set passed with it (+258.96 s, read back 2 ms after, restored within 0 ms), and `dpkg -r` removes it. A native arm64 build passed `libs/c` `make check` (831 111 checks, 0 failures), the `emt` suite, and the preload shim's suites (400 082 core checks; real programs 49 passed, 0 failed). |

## On GitHub's runners (workflow `.github/workflows/os.yml`, job "Linux (ubuntu-24.04)")

Image `ubuntu-24.04` 20261129.29: Ubuntu 24.04.5, kernel 7.0.0-1018-aws, gcc 13.3.0, glibc 2.39,
systemd 255.4, bash 5.2.21, zsh 5.9, fish 3.7.0, tmux 3.4, chrony as the time service. Every
suite in the table above ran there with the same counts (libemt 831 111 + 216 + 216, `emt` 497,
preload 400 082 + 49, `tests/run-tests.sh` 59 with 0 skipped). In addition:

| What | Result |
|---|---|
| `.deb` | built, `dpkg -i` on the runner itself, tool and man page found, `dpkg -r` removes it |
| `emt cron` lines in the runner's own crontab | Ubuntu cron 3.0pl1-184ubuntu2, zone UTC: daily sub-minute job fired 2 ms after its instant, the `emt is`-guarded week-year job 1 ms after, the other-day job did not fire, `%` survived (4/4) |
| `emt timer` units as **system** units | `systemd-analyze verify` passes; a daily timer and a day-of-week-year timer fired 10 and 13 ms after the instant; the timer for another day did not fire (`ci/timer.sh`) |
| **real clock set** (`../ci/clock-set.sh`) | chrony stopped and `timedatectl set-ntp false`; unprivileged `emt --set` fails with EPERM and changes nothing; `--dry-run` changes nothing; `sudo emt --set <stamp 3 md ahead>` stepped the clock by +259.02 s (measured against the monotonic clock), `emt` read the target back 1 ms after, `date -u` agreed; the step held for 5 s; `sudo emt -s <time alone>` kept the date and stepped again; restored from the monotonic clock to within 17 ms (1 ms since the restore became a relative `emt --set=-<offset>d`); chrony restarted |
| settimeofday variant (`-DEMT_USE_SETTIMEOFDAY`) | the same real clock set passed with it (read back 2 ms after the target, restored within 3 ms). Its dry run had wrongly printed `clock_settime(...)`; it now prints the `settimeofday` call it will make |
| arm64 | see the `.deb` row above |
| GNOME Shell extension, Plasma applet | see the table above |

## Commands to check the desktop pieces on a real desktop

GNOME (45–48; 46 is what CI loaded), as a user in a GNOME session:

    cp -r desktop/gnome-shell/emt-clock@earthmetrictime.org ~/.local/share/gnome-shell/extensions/
    glib-compile-schemas ~/.local/share/gnome-shell/extensions/emt-clock@earthmetrictime.org/schemas
    # a nested shell avoids logging out (GNOME <= 48):
    dbus-run-session -- gnome-shell --nested --wayland
    gnome-extensions enable emt-clock@earthmetrictime.org
    journalctl -f -o cat /usr/bin/gnome-shell          # errors appear here
    gnome-extensions prefs emt-clock@earthmetrictime.org

Check: the stamp appears beside the clock and changes every 86.4 s; "Instead of the clock"
hides the clock text; disabling restores it.

KDE Plasma 6:

    qmllint desktop/plasma/org.earthmetrictime.clock/contents/ui/*.qml
    kpackagetool6 --type Plasma/Applet --install desktop/plasma/org.earthmetrictime.clock
    plasmoidviewer -a org.earthmetrictime.clock        # from plasma-sdk
    plasmawindowed org.earthmetrictime.clock

Bars: paste the snippet from `statusbar/` and look.

## Spec notes

- The shim and `emt filter` put stamps where programs expect dates. That is what they are for,
  but SPEC §4.3 (keep machine logs in ISO 8601) is the reason both are opt-in per command and
  why `preload/README.md` argues at length against enabling the shim widely.
