# emt.zig — Earth Metric Time for Zig

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. `src/emt.zig` is a
single file that depends on nothing — not even `std` — allocates nothing and does no I/O; it converts
POSIX time to and from EMT, formats and strictly parses every written form of the
[specification](../../SPEC.md) (draft 7), writes dates and durations out in English ("the 11th
Thursday of Q4 2026", "2 centi") and computes quarterly recurrences.

## Install

Copy `src/emt.zig` into your project (it carries its own SPDX licence line), or use the package.
Tested with Zig 0.17.1 only; `src/emt.zig` uses no `std` and should outlive the build script.

**Not yet published.** Once the 0.1.0 release exists, this will be the command:

```sh
zig fetch --save https://github.com/wrodenbusch/metric-time/releases/download/zig-v0.1.0/emt-zig-0.1.0.tar.gz
```

The package is a release tarball of this directory (`tools/release-tarball.sh` builds it), because
`zig fetch` cannot take a subdirectory of the repository.

```zig
// build.zig
const emt = b.dependency("emt", .{ .target = target });
exe.root_module.addImport("emt", emt.module("emt"));
```

## Example

```zig
const std = @import("std");
const emt = @import("emt");

const t = try emt.parse("2026@346.534");            // strict: error.Syntax or error.Range
var buf: emt.Buffer = undefined;                    // every form fits in an emt.Buffer
const stamp = try t.stamp(&buf, 3);                 // "2026@346.534"
const f = t.fields();                               // f.week_year == 2026, f.day == 346, f.weekday == 3
const later = try t.addNs(250 * 86_400_000_000);    // 250 millidays on: 2026@346.784
std.debug.print("{f}\n", .{later});                 // "2026@346.78400" (default 5 digits)
```

Weeks, weekdays and quarters as people say them — counted from 1 (SPEC §3a):

```zig
var w: emt.Buffer = undefined;
_ = t.words(&w, .display);       // "Thursday · week 50 · Q4"
_ = t.words(&w, .quarter);       // "the 11th Thursday of Q4 2026"   (.season: "... of Fall 2026")
_ = t.words(&w, .year);          // "the 50th Thursday of 2026"      (.week: "Thursday of week 50, 2026")
const l = t.labels();            // l.iso_week == 50, l.quarter_number.? == 4, l.week_of_quarter.? == 11
const d = try emt.parseWords("the 1st Thursday of Spring 2026");   // .{ .week_year = 2026, .day = 94 }
const next = try emt.nextQuarterly(t, 3, 1);   // the next "third Monday of the quarter": 2027@014
_ = t.words(&w, .moon);          // "moon 13, day 11, 2026" — optional four-week moons; l.moon.? == 13
```

Durations in days and their decimal parts — deci (`dd`, 2 h 24 min), centi (`cd`, 14 min 24 s),
milli (`md`, 86.4 s), micro (`ud`, 86.4 ms) — with the lengths as integer constants
`emt.units.day`, `.deciday`, `.centiday`, `.milliday`, `.microday` (nanoseconds, `i64`):

```zig
const ns = try emt.parseDuration("2cd");                            // 2 * emt.units.centiday
_ = try emt.formatDuration(&w, ns, .cd, 0);                         // "2cd"
_ = try emt.durationWords(&w, 30 * 60 * std.time.ns_per_s, null, .short, 0);  // "2 centi" (auto unit)
_ = try emt.durationWords(&w, ns, .cd, .formal, 0);                 // "2 centidays"
_ = try emt.parseDurationWords("1 deciday");                        // emt.units.deciday
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no field
called `year` — use `fields().week_year`, and convert to and from other calendars through the instant
(`fromUnixSeconds`, `toUnixSeconds`), never by copying the year number.

In `fields()` days, weeks, weekdays (0 = Monday) and quarters count from 0, for arithmetic. Anything
you *show* should use `labels()` or `words()`: ISO week 1–53, weekday 1 = Monday, Q1–Q4, week of the
quarter 1–13, and optionally moon 1–13 with day of the moon 1–28. The leap week (days 364–370) has no
quarter and no moon: `quarter_number` and `moon` are `null` and it is written "leap Thursday 2026".

## Adapters

Zig's standard library has no calendar date-time type to adapt to, so the adapters are the integer
forms every clock API produces.

| Value | From EMT | To EMT | Notes |
|---|---|---|---|
| POSIX seconds + nanoseconds (a `timespec`, `clock_gettime`) | `t.toUnixSeconds()` → `.seconds`, `.nanoseconds` | `Instant.fromUnixSeconds(sec, nsec)` | exact; seconds are floored before 1970 |
| `i128` Unix nanoseconds | `t.unix_ns` | `Instant.fromUnixNs(ns)` | the representation itself |
| Unix day + nanoseconds of the day | `t.unixDay()`, `t.nsOfDay()` | `Instant.fromUnixDay(day, ns)` | |
| text | `t.stamp`, `t.date`, `t.restricted`, `t.url`, `t.short`, `t.time`, `t.clock`, `t.mjd`, `t.spoken`, `t.render(&buf, form, precision)` | `emt.parse`, `emt.parseUrl`, `emt.parseTime` | into a caller's `emt.Buffer`; fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly |
| `std.fmt` | `"{f}"` prints the stamp with `emt.default_precision` (5) digits | — | through `Instant.format(writer)` |
| dates in words | `t.words(&buf, style)`, `emt.words(&buf, week_year, day, style)`, `t.labels()` | `emt.parseWords` → `.week_year`, `.day` | styles `.day`, `.quarter`, `.season`, `.year`, `.week`, `.display`; strict; "Autumn" read as "Fall" |
| recurrences | `emt.nthWeekdayOfQuarter(wy, q, n, iso_weekday)`, `emt.nthWeekdayOfYear(wy, n, iso_weekday)` → day; `emt.nextQuarterly(t, n, iso_weekday)` → `Instant` | — | `n` negative counts from the end; weekday 1 = Monday |
| durations | `emt.formatDuration(&buf, ns, .md, 1)` → `"62.5md"`, `a.diffNs(b)` | `emt.parseDuration("62.5md")` → `i128` | units `.d`, `.dd`, `.cd`, `.md`, `.ud` (`µd` is read too); `emt.units.*` constants |
| durations in words | `emt.durationWords(&buf, ns, unit_or_null, .short / .formal, precision)` → `"2 centi"`, `"2 centidays"` | `emt.parseDurationWords` → `i128` | singular only for exactly 1 / -1; null unit = largest unit holding one whole |
| ordering | `a.order(b)` → `emt.Order` (`.lt`, `.eq`, `.gt`, the tags of `std.math.Order`) | — | or compare `unix_ns` directly |

There is no `now()` in the library because reading a clock is I/O; the command-line tool shows the
two lines it takes with `clock_gettime`.

## Representation

`Instant` is one `i128` of nanoseconds since the Unix epoch, exact over week-years −999,999,999 to
999,999,999 (`i64` nanoseconds would only reach from 1677 to 2262). Errors are small error sets:
parsers return `emt.ParseError` (`Syntax`, `Range`), constructors `emt.RangeError`, formatting
`emt.PrecisionError`, `plusYears` `emt.PlusYearsError`; `emt.Error` is their union. Nothing panics on
bad input. Build an `Instant` with the constructors (`fromUnixNs`, …), which check the range; an
`Instant` written directly as `.{ .unix_ns = x }` with `x` out of range does not trap either — every
method reads it as `Instant.min` or `Instant.max`. There is no floating point. Zig itself refuses `/` on signed integers, so every division of a
possibly negative value is visibly `@divFloor` or `@mod`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and `std.Uri.parse("http://2026@046.534/")` reads it as
a user and a host. Check `emt.isStamp(s)` before classifying text as an address, host or mention,
never auto-link a stamp, and in URLs use `t.url(&buf, 3)` (`2026%40346.534`) in the path or query —
never directly after `//`. Where `@` is forbidden use `t.restricted(&buf, 3)` (`2026emt346.534`) and
nothing else.

## Tests

`zig build test` reads the shared vectors from `../../vectors/vectors.json`, so it runs inside a
checkout of the repository. In a fetched copy of the package, point `EMT_VECTORS` at a copy of
`vectors/vectors.json`.

See [STATUS.md](STATUS.md) for exactly what has been tested.

## Licence

Dual-licensed under the MIT licence or the Apache License 2.0, at your option
([LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE)). Both files ship inside the package.
