# Earth Metric Time on macOS

Built and run on macOS 26 (Apple silicon) and macOS 15 (Intel), on GitHub's hosted runners: the tool and library pass
their suites, `sudo emt --set` set the clock, the launchd agent fired on time and the formula
installed. See [`STATUS.md`](STATUS.md) for exactly what ran and what has not. (A native menu-bar app
is being written separately; this directory is the command line, scheduling and a menu-bar
plugin.)

## Install

The tool is the same C program as on Linux, built from the same sources:

    xcode-select --install                 # a C compiler and make, if not there yet
    make -C os/cli                         # builds os/cli/build/emt
    make -C os/cli test
    sudo make -C os/cli install PREFIX=/usr/local
    sudo make -C libs/c install PREFIX=/usr/local      # optional: libemt for your own C code

If clang reports a warning that gcc did not, the strict flags turn it into an error; build with
`make -C os/cli STRICT="-std=c99 -Wall -Wextra"` and please report it. A Homebrew formula draft
is in [`homebrew/emt.rb`](homebrew/emt.rb).

Undo: `sudo make -C os/cli uninstall PREFIX=/usr/local` (and the same for `libs/c`).

## What works the same

`emt`, `emt -d`, `-I`, `--local`, templates, `cal`, `watch`, `explain`, `diff`, `is`, `filter`,
`at --wait`, and `cron` are plain POSIX C. `man emt` and the zsh completion install with the
tool. The zsh prompt helper is the Linux one: `source os/linux/shell/emt.zsh` then
`emt_prompt_install` (macOS's default shell is zsh).

## What is different on macOS

- **No systemd.** `emt timer` writes systemd units, which are of no use here, and `emt at`
  without `--wait` looks for `systemd-run` and then `at(1)`. Use launchd with `emt at --wait`:
  see [`launchd/`](launchd). launchd's own `StartCalendarInterval` is in local time with no UTC
  option, so it drifts against EMT across daylight-saving changes; the example agent avoids it.
- **BSD `ls` has no `--time-style`**, so the `els` helper does not work. The equivalent is
  `ls -l -D '%FT%T%z' | emt filter` (the `-D` option exists on recent macOS).
- **bash is 3.2.** `emt.bash` then takes whole seconds from `date +%s`; use the zsh helper.
- **No preload shim.** The `LD_PRELOAD` library in `os/linux/preload` is glibc-specific. The
  macOS counterpart would be `DYLD_INSERT_LIBRARIES` with interposing, which System Integrity
  Protection strips for every system binary. Not attempted.

## Setting the clock

    sudo emt --set 534emt --dry-run
    sudo systemsetup -setusingnetworktime off      # or timed puts it straight back
    sudo emt --set 2026@346.534

Undo: `sudo systemsetup -setusingnetworktime on`.

- `emt` calls `clock_settime(CLOCK_REALTIME, ...)`, which macOS has had since 10.12. For
  anything older, build with `-DEMT_USE_SETTIMEOFDAY` (`make -C os/cli CFLAGS="-O2 -DEMT_USE_SETTIMEOFDAY"`):
  `settimeofday` takes microseconds, so the last three digits of a nanosecond are dropped.
- It needs root. Without it the call fails with `EPERM` and nothing changes.
- With "Set time and date automatically" on, `timed` will set the clock back within moments.
  On Linux `emt` can ask the kernel whether the clock is synchronised and warns only then;
  macOS has no equivalent call that this tool uses, so there it prints the reminder every time.
- The step is immediate. There is no slewing option.

## Scheduling: launchd

[`launchd/org.earthmetrictime.example-daily.plist`](launchd/org.earthmetrictime.example-daily.plist)
runs a job every day at 250emt by keeping `emt at --wait 250emt -- job` alive: it sleeps until
the next 250emt, runs the job, exits, and launchd starts the next wait. Install and removal
commands are in the file's header.

## Menu bar: xbar / SwiftBar

[`xbar/emt.30s.sh`](xbar/emt.30s.sh) shows the stamp in the menu bar and the fields in its
menu. It is a single POSIX `sh` script with no dependencies (not even `emt`). Copy it to the
plugin folder and `chmod +x` it:

    cp os/macos/xbar/emt.30s.sh "$HOME/Library/Application Support/xbar/plugins/"

Undo: delete the file.

## Remember

The year in a stamp is the week-year, not always the Gregorian year (1 January 2027 is
`2026@368`). A stamp looks like `user@host`: do not pass one bare to `ssh` or `scp`.
