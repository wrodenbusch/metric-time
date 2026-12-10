# emt — Earth Metric Time on the command line

`emt` is to Earth Metric Time what `date` is to the Gregorian calendar: it prints the present
instant as `2026@346.534`, converts either way between stamps and ISO 8601, schedules jobs on the
decimal clock, and can set the system clock from a stamp. One portable C99 program on
[`libemt`](../../libs/c), for Linux, macOS and other POSIX systems.

## Install

    make                                  # build/emt
    make test                             # 497 checks, no privileges needed, never sets the clock
    sudo make install PREFIX=/usr/local   # emt, emt(1), bash/zsh/fish completions

On Linux, `make -C ../linux install` installs this together with the shell, status-bar and
desktop pieces; `make -C ../linux deb` builds a `.deb`.

## Five lines

    $ emt                               # 2026@346.534
    $ emt -d 2026-12-25T09:00-06:00     # 2026@361.625     ISO 8601 in, stamp out
    $ emt -I -d 2026@361.625            # 2026-12-25T15:00:00Z
    $ emt at 750emt -- notify-send "three quarters of the day"
    $ sudo emt --set 534emt --dry-run   # shows exactly what would be set; changes nothing

Then `emt cal`, `emt watch`, `emt explain 2027-01-01`, `emt timer every day at 250emt`,
`emt add 2026@346.534 62.5md`, `emt --say` ("five thirty-four E M T"),
`journalctl -o short-iso | emt filter`. Everything is in `emt --help` and `man emt`.

## The year is the week-year

The number before the `@` is the ISO week-numbering year, **not** the Gregorian year: they differ
on a few days around most New Years. `emt -d 2027-01-01` prints `2026@368.000`. Templates call it
`%Y` for brevity; `--form fields` and `--form json` name it `week_year`. Days, weeks, weekdays
(0 = Monday) and quarters count from 0.

## What goes in, what comes out

| Outside world | In (`-d`, `--set`, `at`, `explain`, `diff`) | Out |
|---|---|---|
| ISO 8601 / RFC 3339 | `2026-12-10T12:48:57.6Z`, `2026-12-10 06:48 -0600`, `2026-12-10`, `12:48` | `-I` / `--form iso` / `%I` |
| Unix time | `unix:1796906937.6` | `--form unix`, `--form unix-ns`, `%u` |
| Modified Julian Date | `mjd61384.534`, `MJD 61384.534` | `--form mjd`, `%J` |
| Local wall-clock time | `--local` with zoneless ISO input | `--local -I` (prints the UTC offset) |
| systemd | — | `emt timer` (`OnCalendar=` in UTC), `emt at --systemd` |
| cron, at(1) | — | `emt cron`, `emt at --atd` |
| any program's ISO timestamps | `emt filter` on a pipe | stamps |
| the system clock | read | `emt --set` (root) |

Zoneless ISO input is read as UTC unless you pass `--local`: EMT itself never takes a location
as input, and the tool does not guess. `date`'s `@seconds` is deliberately not accepted, because
`@346.534` is a short stamp, which the specification says must never be parsed.

## Stamps are readings

A stamp names an interval (`2026@346.534` is a whole milliday, 86.4 s). Reading one back gives
the earliest nanosecond inside it. With 14 or more fraction digits (`-p 14`) a stamp carries a
nanosecond instant exactly, both ways; with fewer it does not, by design.

## Setting the clock

`emt --set 2026@346.534` (or `-s 534emt` for today's time) calls `clock_settime(CLOCK_REALTIME)`.
It needs root; without it, it prints `cannot set the system clock: Operation not permitted`,
changes nothing and exits 1. `--dry-run` prints the stamp, the ISO time, the exact `timespec` and
the size of the step. If a time service is disciplining the clock (`timedatectl set-ntp false`
turns it off) it will pull the clock back, and `emt` warns when the kernel says so. The hardware
clock is not touched (`hwclock --systohc`). See `man emt`, SETTING THE CLOCK.

## Stamps are not e-mail addresses

`2026@346.534` has the shape of `user@host`. Do not hand one to `ssh`, `scp` or `rsync` as a bare
argument, use `--form url` inside URLs, and keep machine-read logs in ISO 8601 with the stamp as
an extra field (SPEC §4).

See [`STATUS.md`](STATUS.md) for what has been verified and how.
