# libemt_preload.so — unmodified programs, printing Earth Metric Time

An `LD_PRELOAD` shim for Linux/glibc. It interposes the C library's time *formatting*
functions so that a program which was never told about Earth Metric Time prints stamps:

    $ python3 -c 'import time; print(time.strftime("%Y-%m-%d %H:%M:%S"))'
    2026-12-10 06:48:57
    $ EMT_PRELOAD=1 LD_PRELOAD=/usr/local/lib/libemt_preload.so \
          python3 -c 'import time; print(time.strftime("%Y-%m-%d %H:%M:%S"))'
    2026@346.53399

It changes text only. `time()`, `clock_gettime()`, timers, file times and the system clock
are untouched; the program still knows exactly what time it is.

## Build, test, install

    make            # build/libemt_preload.so
    make test       # core under ASan/UBSan, then real programs under the shim
    make install PREFIX=/usr/local      # $(PREFIX)/lib/libemt_preload.so

## Using it

Per command, or per shell session, never wider (see "Never system-wide" below):

    EMT_PRELOAD=1 LD_PRELOAD=/usr/local/lib/libemt_preload.so some-program

    emtrun() { EMT_PRELOAD=1 LD_PRELOAD=/usr/local/lib/libemt_preload.so "$@"; }

| Variable | Meaning |
|---|---|
| `EMT_PRELOAD=1` | switch the `strftime` hook on. Without it the preloaded library is a pass-through. |
| `EMT_PRELOAD_PRECISION=N` | force N fraction digits (0–9) instead of 5 with seconds / 3 without |
| `EMT_PRELOAD_SKIP=a:b:c` | program names never to rewrite. Default `date:ls:dir:vdir:du:stat:pr` |
| `EMT_PRELOAD_ZONE=1` | switch the `tm_zone` hook on (below). Independent of `EMT_PRELOAD`. |

## What the strftime hook does

It interposes `strftime`, `strftime_l`, `wcsftime`, `wcsftime_l`, `ctime`, `ctime_r`,
`asctime` and `asctime_r`. In a format string, everything from the first to the last
date/time conversion is replaced by one Earth Metric Time form; the text around it is kept.

| Format | Becomes | Rule |
|---|---|---|
| `%Y-%m-%d %H:%M:%S` | `2026@346.53399` | complete date and time, with seconds: 5 digits |
| `[%d/%b/%Y:%H:%M %z]` | `[2026@346.533]` | without seconds: 3 digits (millidays) |
| `%Y-%m-%d`, `%x` | `2026@346` | a date only |
| `%H:%M`, `%H:%M:%S` | `533emt`, `533.99emt` | a time only |
| `%a`, `%B %Y`, `%H`, `%s`, `%Z` | unchanged | a lone component is not a date or a time |
| `ctime()`, `asctime()` | `Thu 2026@346.53399      \n` | padded to the classic 24 characters + newline |

Fractions are truncated, as everywhere in EMT. `struct tm` has no sub-second field, so the
digits past the second are those of the whole second.

## Verified on real programs

`make test` runs these unmodified programs under the shim and compares their output with
what the `emt` tool computes for the same instant (49 assertions, all passing; see
`../STATUS.md`):

- a plain C program: `strftime` on `localtime`, `gmtime` and hand-built `struct tm`, in
  US Central and in a half-hour zone; `wcsftime`; `ctime`, `ctime_r`, `asctime`; exact
  buffer-size behaviour; programs that chop `ctime()` at fixed offsets
- Python: `time.strftime`, `datetime.strftime`, and the default `logging` timestamps
- Perl `POSIX::strftime` (in web-server log format)
- bash `printf '%(...)T'`
- gawk `strftime()`
- `git log --date=format:...`
- tmux format strings

## What it cannot reach, and why

This is a hook into one library's formatting functions. A program that does not call them
is not affected, and there are many:

- **Statically linked programs** (busybox as shipped by most distributions, many Go and
  Rust binaries). `LD_PRELOAD` is an instruction to the dynamic linker; a static binary has
  none. Tested: static `busybox date` is unchanged.
- **Go programs** (docker, kubectl, gh, most cloud tools). Go has its own runtime and its
  own `time.Format`; it never calls libc's `strftime`, statically linked or not.
- **Programs that format time themselves.** Tested and asserted unchanged: Python's
  `time.ctime`, Perl's `scalar localtime`, git's built-in date styles (`--date=iso`),
  C++ `std::put_time` (libstdc++ asks for one field at a time). Also Java, Node.js,
  Rust's `chrono`, PHP's `date()`, systemd's journal, SQLite, PostgreSQL.
- **GNU coreutils** (`date`, `ls`, `stat`, `du`, `pr`). They carry their own copy of
  `strftime` (gnulib) and call libc only for single locale names. Rewriting those pieces
  would give `Thu Dec 10 533.99emt CST 2026`, so these programs are skipped by default.
  For them use the `tm_zone` hook below, `emt` itself instead of `date`, or
  `ls -l --time-style=+%FT%T%z | emt filter`.
- **setuid/setgid programs** (`sudo`, `su`, `passwd`). The dynamic linker ignores
  `LD_PRELOAD` for them, on purpose.
- **Anything that receives time as data**: timestamps in files, databases, network
  protocols, `syslog()` (glibc formats that header internally, past the hook).
- **musl** (Alpine) and other non-glibc systems: untested; the `tm_gmtoff`/`tm_zone`
  fields the shim relies on exist there, the internal `__strftime_l` alias does not matter.

And two things it gets wrong by construction:

- A `struct tm` filled in by hand has no zone information. The shim then reads it as
  *local* time (right for a naive "now", which is the usual case). A program that builds a
  `struct tm` for some *other* zone by hand will be off by that zone's offset. Python's
  timezone-aware `datetime.strftime` in a zone other than the system's is such a case.
- A date-only format gives the EMT date of that instant, which is the UTC date. Near local
  midnight this is not the local calendar date the program had in mind. That is EMT being
  EMT, but a program that names files by local date will see the name change at 00:00 UTC.

## The tm_zone hook: `ls -l` and `date`

For programs that format time themselves but accept a format string, there is a second,
odder hook. With `EMT_PRELOAD_ZONE=1`, `localtime`, `localtime_r`, `gmtime` and `gmtime_r`
return a correct `struct tm` whose *time-zone abbreviation* is the stamp of that instant.
Ask the program to print `%Z`:

    $ EMT_PRELOAD_ZONE=1 LD_PRELOAD=.../libemt_preload.so ls -l --time-style=+%Z
    -rw-rw-r-- 1 user user 0 2026@346.533 notes.txt
    $ EMT_PRELOAD_ZONE=1 LD_PRELOAD=.../libemt_preload.so date +%Z
    2026@346.533

Tested with GNU `ls` (41 files, each with its own correct stamp) and GNU `date`. Limits:
the stamp is to the second (it starts from a `time_t`); the strings live in a per-thread
ring of 256 slots, so a program that keeps a `struct tm` across more than 256 later
conversions would see a newer stamp in the old one; and any program that prints the zone
for its own purposes (`date` with no arguments, mail headers, logs with `%Z`) now prints a
stamp where a zone name belongs. Use it for the one command you want it for.

## Never system-wide

Do not put this in `/etc/ld.so.preload`, in `/etc/environment`, in a systemd
`DefaultEnvironment=`, or in a login profile with `EMT_PRELOAD=1` exported. Text that
programs print for people is also text that other programs parse:

- **Log rotation and backups name files with `strftime`.** `logrotate`'s `dateext`,
  `backup-%F.tar`, cron jobs with `$(date +%F)`: the names change shape, sort differently,
  and retention rules that match the old pattern stop matching and stop deleting.
- **Parsers of other programs' output break.** A script that reads `%Y-%m-%d` back with
  `strptime`, a monitoring agent that parses log timestamps, `make`-style tools comparing
  dates in text.
- **Protocol and file formats carry formatted dates.** HTTP `Date:`/`Last-Modified:`,
  e-mail `Date:` headers, certificate and package tooling, anything writing RFC 3339 into
  JSON or a database through `strftime`. A stamp there is a protocol violation.
- **A stamp looks like an e-mail address** (`2026@346.534`). Log scrubbers redact it,
  linkifiers link it, and some tools will treat it as `user@host` (SPEC §4).
- **It is partial.** Half of a system would print stamps and the other half would not
  (see the list above), which is worse than either.
- **Preloading into every process is a security and stability risk in itself**; a bug here
  would be a bug in every program on the machine.

The supported way to live on EMT is additive: the `emt` tool, the prompt and status-bar
pieces, `emt filter` for reading logs, and this shim for the individual programs you choose.

## Undo

Unset the two variables, or close the shell. Nothing is written anywhere; there is no
state to clean up. `make uninstall` removes the library.
