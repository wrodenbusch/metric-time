# STATUS: os/linux

Verified on Linux x86-64 (Ubuntu 24.04, gcc 13.3.0, glibc 2.39, systemd 255, bash 5.2,
tmux 3.4, node 22, GNU coreutils 9.4) on 2026-12-10. zsh 5.9 and fish 3.7.0 pieces were run in an
`ubuntu:24.04` container. **The GNOME Shell extension and the KDE Plasma applet are UNTESTED**:
neither desktop exists on the build machine and neither has ever loaded this code.

Licence: none chosen by the project owner. No LICENSE file. The Plasma `metadata.json` needs a
licence field and says `LicenseRef-Proprietary`; the `.deb` has no copyright file and its
description says no licence has been chosen.

Nothing here has ever set a system clock (see `../cli/STATUS.md`).

## `make test` (exit 0)

| Suite | Result |
|---|---|
| `libs/c` `make check` | see `../../libs/c/STATUS.md` |
| `../cli` `make test` | 497 passed; see `../cli/STATUS.md` |
| `preload` `make test` | core: 400 082 checks under ASan + UBSan, 0 failures; real programs: **49 passed, 0 failed, 0 skipped** |
| `tests/run-tests.sh` | **59 passed, 0 failed, 1 skipped** (zsh absent on the host; covered in the container) |

`make deb-test` (ubuntu:24.04 container): **29 checks, all passed**. `make cron-test`: 3 container runs, 9 checks, all passed. `make deb-arm64`: built, not run.

## By piece

| Piece | Status | Evidence |
|---|---|---|
| `emt` | verified | `../cli/STATUS.md` |
| `emt timer` / `emt at` with systemd | verified | `systemd-analyze calendar` on every generated line; `systemd-analyze verify` on the units; a real job scheduled with `systemd-run --user` and seen to fire. A timer unit has **not** been enabled and left to fire on its schedule. |
| `emt cron` | verified under two real cron daemons, in containers | `make cron-test`: generated lines installed as a crontab inside an ubuntu:24.04 container and left to fire. **Ubuntu cron 3.0pl1-184, zone UTC:** a sub-minute daily job fired 3 ms after its instant, a week-year job guarded by `emt is` fired on the right day and not on the same weekday a week earlier, a `%` in the command survived (4/4). **cronie 1.7.1, zone Asia/Kolkata:** the same 4/4, so cronie honours `CRON_TZ=UTC`. **Ubuntu cron, zone Asia/Kolkata:** no job fired at the UTC time, i.e. that cron ignores `CRON_TZ`; this is asserted, and is why the help text says to run such machines in UTC or use `emt timer`. One firing each; no multi-day run. |
| LD_PRELOAD shim, strftime hook | verified on real programs | a C program (`strftime` local/UTC/hand-built `tm`, `wcsftime`, `ctime`, `ctime_r`, `asctime`, buffer limits, fixed-offset users), Python (`time.strftime`, `datetime.strftime`, `logging`), Perl `POSIX::strftime`, bash `printf %()T`, gawk `strftime()`, `git log --date=format:`, tmux formats. Expected values come from the `emt` tool. Also asserted **not** reached: GNU `date`, GNU `ls`, Python `time.ctime`, Perl `scalar localtime`, git's built-in date styles, C++ `std::put_time`, static busybox. |
| LD_PRELOAD shim, `tm_zone` hook | verified | GNU `ls -l --time-style=+%Z` on 41 files, GNU `date +%Z`, with and without `-u` |
| shim on musl, in threads, in long-running daemons | **not tested** | |
| `shell/emt.bash` | verified | pure-shell `emt_stamp` on all 5 359 vector instants from 1970 on, at 0, 3 and 5 digits; prompt install/uninstall; `els`; `emtrun`. The bash < 5 fallback path (no `EPOCHREALTIME`) was run once by hand, not in the suite. |
| `shell/emt.zsh` | verified in container | same 5 359 instants × 3 under zsh 5.9; prompt install/uninstall |
| `shell/emt.fish` | verified in container | parses; helpers and `els` run under fish 3.7.0 |
| completions | verified | bash on host and in container; zsh registers `_emt`; fish completes subcommands and forms |
| `emt-bar` | verified | output of every mode; waybar lines are valid JSON; ticks on the 0.864 s grid; exits when its reader leaves; i3status wrapper on recorded input in both formats |
| tmux status line | verified | a real tmux client on a pseudo-terminal drew the stamp via `statusbar/tmux.conf` |
| waybar, polybar, i3blocks, i3bar | **UNTESTED in the bars themselves** | none installed; `waybar.jsonc` parses as JSON once comments are stripped |
| GNOME Shell extension | **UNTESTED** | static only: `metadata.json` valid; schema compiles with `glib-compile-schemas --strict`; schema keys match the code; `extension.js`/`prefs.js`/`emt.js` parse as ES modules (`node --check`); imports from `./emt.js` exist. It was written from memory of the GNOME 45–48 extension API (ES modules, `Extension`/`ExtensionPreferences`, `Adw.SpinRow`), not against installed headers or current documentation. It uses the private `dateMenu._clockDisplay`, with a fallback. GNOME 49 and later are not listed in `shell-version`. |
| KDE Plasma applet | **UNTESTED** | static only: `metadata.json` valid; config XML well-formed and consistent with the QML; every `Emt.*` function the QML calls exists. **The QML itself was not parsed by any tool** (no `qmllint` here). Written from memory of the Plasma 6 `PlasmoidItem` API. |
| desktop JS core | verified | `desktop/js/emt-core.js` in node on all 6 576 vector instants (floored to the millisecond) and 863 years, 120 103 checks; both packaged copies are byte-identical to it (GNOME's plus an export line) |
| `make install` / `uninstall` | verified | into a `DESTDIR`: 16 expected files present, binary runs, uninstall leaves no file |
| `.deb` | verified | built with `dpkg-deb`; in an `ubuntu:24.04` container: `dpkg -i`, tool, man page, shim, completions, `dpkg -r` leaves nothing. Not lintian-clean and not a Debian source package. **arm64:** `make deb-arm64` cross-compiles the package in a container (gcc-aarch64-linux-gnu); the binaries are verified to be AArch64 ELF files needing at most GLIBC_2.38, and the package metadata is right, but it has **never been installed or run** (no arm64 machine or emulation here). To check it on an arm64 Debian/Ubuntu 24.04 machine: `sudo dpkg -i emt_0.1.0_arm64.deb && emt -d 2026-12-10T12:48:57.6Z` (expect `2026@346.534`), then `make -C os/cli test` from a checkout. |

## Commands to check the untested desktop pieces

GNOME (45–48), as a user in a GNOME session:

    cp -r desktop/gnome-shell/emt-clock@earthmetrictime.com ~/.local/share/gnome-shell/extensions/
    glib-compile-schemas ~/.local/share/gnome-shell/extensions/emt-clock@earthmetrictime.com/schemas
    # a nested shell avoids logging out (GNOME <= 48):
    dbus-run-session -- gnome-shell --nested --wayland
    gnome-extensions enable emt-clock@earthmetrictime.com
    journalctl -f -o cat /usr/bin/gnome-shell          # errors appear here
    gnome-extensions prefs emt-clock@earthmetrictime.com

Check: the stamp appears beside the clock and changes every 86.4 s; "Instead of the clock"
hides the clock text; disabling restores it.

KDE Plasma 6:

    qmllint desktop/plasma/com.earthmetrictime.clock/contents/ui/*.qml
    kpackagetool6 --type Plasma/Applet --install desktop/plasma/com.earthmetrictime.clock
    plasmoidviewer -a com.earthmetrictime.clock        # from plasma-sdk
    plasmawindowed com.earthmetrictime.clock

Bars: paste the snippet from `statusbar/` and look.

## Spec notes

- The shim and `emt filter` put stamps where programs expect dates. That is what they are for,
  but SPEC §4.3 (keep machine logs in ISO 8601) is the reason both are opt-in per command and
  why `preload/README.md` argues at length against enabling the shim widely.
