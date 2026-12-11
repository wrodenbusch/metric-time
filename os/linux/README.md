# Earth Metric Time on Linux

Everything needed to live on the decimal clock on a Linux machine, from one `make install`:

| Piece | What it gives you | Where |
|---|---|---|
| `emt` | print, convert, schedule, set the clock; man page; bash/zsh/fish completions | [`../cli`](../cli) |
| Schedulers | systemd timers and crontab lines from "every day at 250emt"; `emt at` | `emt timer`, `emt cron`, [`systemd/`](systemd) |
| Shell | the stamp in your prompt (pure bash/zsh arithmetic), `els`, `emtrun` | [`shell/`](shell) |
| Status bars | waybar, polybar, i3blocks, i3status, tmux | [`statusbar/`](statusbar) |
| Desktops | GNOME Shell extension, KDE Plasma applet (loaded in GNOME Shell 46 and Plasma 6.6 on CI, not yet used on a real desktop) | [`desktop/`](desktop) |
| LD_PRELOAD shim | unmodified programs print stamps | [`preload/`](preload) |
| Packaging | `make install`/`uninstall` with `PREFIX`/`DESTDIR`; a `.deb` | this directory |

## Install

    make                      # builds ../cli/build/emt and preload/build/libemt_preload.so
    make test                 # everything that can be tested here; needs no privileges
    sudo make install         # PREFIX=/usr/local by default
    # or
    make deb && sudo dpkg -i build/emt_0.1.0_amd64.deb
    make deb-arm64            # cross-built in a container; installed and run on an arm64 CI runner

Build needs a C99 compiler and make; the tests also need python3, bash and (for the desktop
JavaScript) node. Nothing in the build or the tests ever sets the system clock.

Undo: `sudo make uninstall` (same `PREFIX`), or `sudo dpkg -r emt`. Both were checked to leave
nothing behind.

## 1. The tool

    emt                                   2026@346.534
    emt -p 5                              2026@346.53412
    emt cal                               the week-year as 4 quarters of 13 weeks
    emt explain 2027-01-01                why that is 2026@368
    emt -d '2026-12-25 09:00' --local     your wall clock in, EMT out
    emt -I --local -d 2026@359.625        and back

`man emt` has the rest. The year in a stamp is the **week-year** (ISO week-numbering year), not
always the Gregorian year.

## 2. Setting the system clock in EMT

    sudo emt --set 534emt --dry-run       # look first: prints the exact timespec and the step
    sudo timedatectl set-ntp false        # or the time service puts it straight back
    sudo emt --set 2026@346.534
    sudo hwclock --systohc                # only if it should survive a reboot

Undo: `sudo timedatectl set-ntp true`. Setting the clock needs root (`CAP_SYS_TIME`); without it
`emt` says so and changes nothing. Note that `timedatectl set-time` refuses to run while NTP
is active; `emt --set` does not refuse, it warns, because the kernel will accept the step and
the time service will then undo it.

## 3. Scheduling on the decimal clock

    emt timer -N backup -o ~/.config/systemd/user every day at 125emt -- /usr/bin/my-backup
    systemctl --user daemon-reload && systemctl --user enable --now backup.timer

    emt cron day 0 of every quarter -- /usr/local/bin/quarterly-report >> mycrontab
    emt at 750emt -- notify-send "three quarters of the day"

Schedules: `every day at T`, `every week on day N at T`, `every 100md`,
`day N of every week-year at T`, `day N of every quarter at T`. They become `OnCalendar=`
expressions in UTC, which is exact and immune to time zones and daylight saving. For cron:
cronie honours the `CRON_TZ=UTC` line that `emt cron` writes; the cron of Debian and Ubuntu
ignores it, so there either keep the machine in UTC or prefer `emt timer`. See
[`systemd/README.md`](systemd/README.md). Undo: disable the timer and delete the two unit files;
remove the crontab lines.

## 4. Prompt and shell

    # ~/.bashrc
    source /usr/local/share/emt/shell/emt.bash
    emt_prompt_install                    # "@346.534 user@host:~$"; emt_prompt_uninstall undoes it

    # ~/.zshrc
    source /usr/local/share/emt/shell/emt.zsh
    emt_prompt_install                    # the stamp in RPROMPT

    # fish
    cp /usr/local/share/emt/shell/emt.fish ~/.config/fish/conf.d/

`emt_stamp` is computed in shell integer arithmetic, so the prompt starts no process. `els` is
`ls -l` with file times as stamps; `emtrun CMD` runs one command under the preload shim.

## 5. Status bars

`emt-bar` is one long-running process per bar that prints a line exactly when the shown digit
changes (every 86.4 s at three digits), so nothing polls. Snippets to paste are in
[`statusbar/`](statusbar): `waybar.jsonc`, `polybar.ini`, `i3blocks.conf`, `i3status.md`,
`tmux.conf`. Remove the snippet to undo.

## 6. Desktop clocks (loaded on CI, not yet used on a real desktop)

    # GNOME 45-48, for your user
    cp -r desktop/gnome-shell/emt-clock@earthmetrictime.org ~/.local/share/gnome-shell/extensions/
    glib-compile-schemas ~/.local/share/gnome-shell/extensions/emt-clock@earthmetrictime.org/schemas
    # log out and in (Wayland), then:
    gnome-extensions enable emt-clock@earthmetrictime.org

    # KDE Plasma 6
    kpackagetool6 --type Plasma/Applet --install desktop/plasma/org.earthmetrictime.clock
    # then add the "Earth Metric Time" widget to a panel

The GNOME extension puts the stamp beside the panel clock, or replaces the clock's text
(setting "Placement"). The Plasma applet is a panel widget to put next to, or instead of, the
Digital Clock. Undo: `gnome-extensions disable ...` and delete the directory;
`kpackagetool6 --type Plasma/Applet --remove org.earthmetrictime.clock`.

Neither has ever been loaded by its desktop: see `STATUS.md` for exactly what was checked.

## 7. Programs you cannot change: the preload shim

    emtrun python3 my_script.py           # its strftime output is now in stamps
    EMT_PRELOAD_ZONE=1 LD_PRELOAD=/usr/local/lib/libemt_preload.so ls -l --time-style=+%Z

Read [`preload/README.md`](preload/README.md) before using it: what it reaches, the long list of
what it cannot, and why it must never be enabled system-wide.

## What does not change

Installing all of this changes nothing about the machine's own notion of time. The kernel, file
timestamps, logs, cron, systemd, NTP and every other program keep working in UTC and local
time exactly as before; EMT is an additional way of reading and writing the same instants.
The only command that alters the system is `emt --set`, and only as root.

The year number in every piece here is the week-year, called `week_year`/`weekYear` in code.
