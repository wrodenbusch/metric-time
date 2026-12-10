# Living on Earth Metric Time, per operating system

Earth Metric Time (EMT) writes an instant as `2026@346.534`: week-year, day number from 0, and
the fraction of the day since 00:00 UTC. This directory is what puts it into an operating
system: a command-line tool, scheduling, prompts, panel clocks, and a way to set the system
clock from a stamp.

One thing holds on every system: **installing any of this changes nothing about how the machine
keeps time.** The kernel, the file system, logs, the network time service and every other
program go on working in UTC and local time. EMT is a second way to read and write the same
instants. The single exception is the explicit "set the clock" command, which needs
administrator rights and which you can always preview with a dry run.

And one warning: the number before the `@` is the **week-year** (the ISO week-numbering year).
It is not always the Gregorian year: 1 January 2027 is `2026@368`.

| | Linux | Windows | macOS |
|---|---|---|---|
| State | **tested** on Ubuntu 24.04 | module logic tested on Linux; **nothing has run on Windows** | **untested**; C sources tested with clang and musl on Linux |
| Tool | `emt` | PowerShell module `EarthMetricTime` | `emt` (same sources) |
| Details | [`linux/`](linux), [`cli/`](cli) | [`windows/`](windows) | [`macos/`](macos) |

Each directory has a `STATUS.md` that says exactly what was compiled, run and never executed.

## Linux

**Install.** `make -C os/linux && sudo make -C os/linux install`, or `make -C os/linux deb` and
`sudo dpkg -i os/linux/build/emt_0.1.0_amd64.deb`.

**Day to day.**

| You want | Do |
|---|---|
| the time | `emt`, `emt watch`, `emt cal` |
| to convert | `emt -d '2026-12-25 09:00' --local` and `emt -I --local -d 2026@359.625` |
| the stamp in your prompt | `source /usr/local/share/emt/shell/emt.bash; emt_prompt_install` (or `emt.zsh`, `emt.fish`) |
| a panel clock | waybar/polybar/i3/tmux snippets in `os/linux/statusbar`; GNOME extension and Plasma applet in `os/linux/desktop` (both untested) |
| jobs on the decimal clock | `emt timer every day at 250emt -- /path/to/job`, `emt cron ...`, `emt at 750emt -- cmd` |
| logs and listings in stamps | `journalctl -o short-iso | emt filter`, `els` |
| other programs to print stamps | `emtrun program` (the `LD_PRELOAD` shim; read `os/linux/preload/README.md` first) |
| the system clock set from a stamp | `sudo emt --set 534emt --dry-run`, then without `--dry-run` after `sudo timedatectl set-ntp false` |

**What changes.** Only what you switch on: your prompt, your bar, the timers you create.

**What does not.** `date`, `ls -l`, the desktop's own clock (unless you choose "replace" in the
GNOME extension), file timestamps, logs, cron's and systemd's own notion of time.

**Undo.** `sudo make -C os/linux uninstall` or `sudo dpkg -r emt`; `emt_prompt_uninstall` and
remove the `source` line; remove bar snippets; `systemctl --user disable --now NAME.timer` and
delete its two files; `gnome-extensions disable emt-clock@earthmetrictime.com`; after setting
the clock, `sudo timedatectl set-ntp true` brings real time back.

## Windows

**Nothing here has run on Windows.** The module's logic passes the project's vectors in
PowerShell 7 on Linux, and the tray app compiles for Windows; see `os/windows/STATUS.md`.

**Install.** Copy `os/windows/EarthMetricTime` into a folder on `$env:PSModulePath` and
`Import-Module EarthMetricTime`. The tray clock is built with the .NET 8 SDK
(`dotnet publish os/windows/EmtTray -c Release`).

**Day to day.**

| You want | Do |
|---|---|
| the time | `Get-EmtDate` |
| to convert | `ConvertTo-EmtStamp (Get-Date)`, `ConvertFrom-EmtStamp '2026@346.534'` |
| the stamp in your prompt | `Enable-EmtPrompt` (`Disable-EmtPrompt` undoes it) |
| a clock next to the Windows clock | the `EmtTray` system-tray app |
| jobs on the decimal clock | `New-EmtScheduledTaskTrigger 250emt` gives a Task Scheduler trigger for every day at 250emt |
| the system clock set from a stamp | `Set-EmtDate '2026@346.534' -WhatIf`, then without `-WhatIf` in an elevated PowerShell; or "Set clock…" in the tray app, which asks for elevation |

**What changes / does not.** As on Linux: nothing unless you switch it on. The taskbar clock,
Explorer's dates and Event Viewer stay as they are. Windows Time (`w32time`) will correct a
clock you set by hand at its next sync.

**Undo.** `Remove-Module EarthMetricTime` and delete the folder; quit the tray app and remove it
from Startup; delete the scheduled tasks you created; `w32tm /resync` restores the clock.

## macOS

**Untested**; see `os/macos/STATUS.md` for build commands and what to expect.

**Install.** `make -C os/cli && sudo make -C os/cli install` (the same `emt` as on Linux), or
the Homebrew formula draft in `os/macos/homebrew`.

**Day to day.**

| You want | Do |
|---|---|
| the time, conversion, calendar | `emt`, `emt -d ...`, `emt cal`, exactly as on Linux |
| the stamp in your prompt | `source os/linux/shell/emt.zsh; emt_prompt_install` |
| a menu-bar clock | the xbar/SwiftBar plugin `os/macos/xbar/emt.30s.sh` (a native app is being written separately) |
| jobs on the decimal clock | the launchd agent in `os/macos/launchd`, built on `emt at --wait` |
| the system clock set from a stamp | `sudo emt --set 534emt --dry-run`, then for real after `sudo systemsetup -setusingnetworktime off` |

**What does not exist on macOS.** systemd timers (`emt timer`), the `LD_PRELOAD` shim, and the
`els` helper (BSD `ls`).

**Undo.** `sudo make -C os/cli uninstall`; delete the plugin file; `launchctl bootout` the
agent and delete its plist; `sudo systemsetup -setusingnetworktime on`.

## About setting the clock

It is the one operation here that affects other programs. On all three systems:

- it needs administrator rights, and fails cleanly without them;
- a dry run (`--dry-run`, `-WhatIf`) prints exactly what would be set;
- the network time service will undo it unless you turn that off first, and turning it back
  on is the undo;
- stepping a running machine's clock backwards can confuse builds, databases, certificate
  checks and scheduled jobs.

In the making of this code the clock-setting paths were exercised only as dry runs and as
unprivileged calls that must fail. No clock has ever actually been set by it.
