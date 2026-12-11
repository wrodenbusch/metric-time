# emt — Earth Metric Time on the command line

`emt` is to Earth Metric Time what `date` is to the Gregorian calendar: it prints the present
instant as `2026@346.534`, converts either way between stamps and ISO 8601, schedules jobs on the
decimal clock, and can set the system clock from a stamp. One portable C99 program on
[`libemt`](../../libs/c), for Linux, macOS and other POSIX systems.

## Install

    make                                  # build/emt
    make test                             # 538 checks, no privileges needed, never sets the clock
    sudo make install PREFIX=/usr/local   # emt, emt(1), bash/zsh/fish completions

On Linux, `make -C ../linux install` installs this together with the shell, status-bar and
desktop pieces; `make -C ../linux deb` builds a `.deb`.

## Five lines

    $ emt                               # 2026@346.534
    $ emt -d 2026-12-25T09:00-06:00     # 2026@361.625     ISO 8601 in, stamp out
    $ emt -I -d 2026@361.625            # 2026-12-25T15:00:00Z
    $ emt at 750emt -- notify-send "three quarters of the day"
    $ sudo emt --set 534emt --dry-run   # shows exactly what would be set; changes nothing

Then `emt cal`, `emt watch`, `emt explain 2027-01-01`, `emt --words`, `emt next third Monday of the quarter`, `emt timer every day at 250emt`,
`emt add 2026@346.534 62.5md`, `emt --say` ("five thirty-four E M T"),
`journalctl -o short-iso | emt filter`. Everything is in `emt --help` and `man emt`.

## The year is the week-year

The number before the `@` is the ISO week-numbering year, **not** the Gregorian year: they differ
on a few days around most New Years. `emt -d 2027-01-01` prints `2026@368.000`. Templates call it
`%Y` for brevity; `--form fields` and `--form json` name it `week_year`. Day numbers count from 0
(days elapsed).

## Weeks and quarters count from 1; dates in words

Weeks, weekdays and quarters are labels and are shown counted from 1, as ISO 8601 numbers weeks:
`emt cal` numbers weeks 1–53 and heads the quarters Q1–Q4, and `emt -f words-display` prints
`Thursday · week 50 · Q4`. The 0-based `week`, `weekday` and `quarter` fields stay in
`--form fields`/`json` (next to `iso_week`, `iso_weekday`, `quarter_number`, `week_of_quarter`) for
arithmetic.

    $ emt --words                              # the 11th Thursday of Q4 2026
    $ emt -f words-season                      # the 11th Thursday of Fall 2026   (also -year, -week, -day)
    $ emt -d "the 1st Thursday of Spring 2026" # 2026@094.000   dates in words are read back, strictly
    $ emt next third Monday of the quarter     # 2027@014  the 3rd Monday of Q1 2027
    $ emt is quarter-number=4 week-of-quarter=13 && echo "last week of the year"

Optional four-week moons (draft 7) are a month-sized label: `emt -f words-moon` prints
`moon 13, day 11, 2026`, `moon` and `day_of_moon` appear in `fields`/`json`, `emt is moon=1
day-of-moon=1` is the first of each moon, and moon dates are read back like the other forms.

## Durations: d, dd, cd, md, ud, and in words

    $ emt add now 2cd                          # two centidays (28 min 48 s) from now
    $ emt add now "2 centi" "1 deciday"        # durations in words, one quoted argument each
    $ emt diff -u cd 2026@346 2026@346.021     # 2.100cd
    $ emt diff -w 2026@346 2026@346.021        # 2 centi      (--formal: 2 centidays)

`emt next` understands exactly "[every] ORDINAL WEEKDAY of the quarter", with ordinals first …
thirteenth, 1st … 13th or last, and the weekday capitalised; nothing freer.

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
