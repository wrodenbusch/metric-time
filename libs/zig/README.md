# emt.zig — Earth Metric Time for Zig

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. `src/emt.zig` is a
single file that depends on nothing — not even `std` — allocates nothing and does no I/O; it converts
POSIX time to and from EMT and formats and strictly parses every written form of the
[specification](../../SPEC.md).

## Install

Copy `src/emt.zig` into your project, or use the package (requires Zig 0.17.1 or later):

```sh
zig fetch --save <URL of this repository's libs/zig as a tarball>      # not published yet
```

```zig
// build.zig
const emt = b.dependency("emt", .{ .target = target });
exe.root_module.addImport("emt", emt.module("emt"));
```

## Example

```zig
const emt = @import("emt");

const t = try emt.parse("2026@346.534");            // strict: error.Syntax or error.Range
var buf: emt.Buffer = undefined;                    // every form fits in an emt.Buffer
const stamp = try t.stamp(&buf, 3);                 // "2026@346.534"
const f = t.fields();                               // f.week_year == 2026, f.day == 346, f.weekday == 3
const later = try t.addNs(250 * 86_400_000_000);    // 250 millidays on: 2026@346.784
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no field
called `year` — use `fields().week_year`, and convert to and from other calendars through the instant
(`fromUnixSeconds`, `toUnixSeconds`), never by copying the year number. Days, weeks, weekdays (0 =
Monday) and quarters all count from 0.

## Adapters

Zig's standard library has no calendar date-time type to adapt to, so the adapters are the integer
forms every clock API produces.

| Value | From EMT | To EMT | Notes |
|---|---|---|---|
| POSIX seconds + nanoseconds (a `timespec`, `clock_gettime`) | `t.toUnixSeconds()` → `.seconds`, `.nanoseconds` | `Instant.fromUnixSeconds(sec, nsec)` | exact; seconds are floored before 1970 |
| `i128` Unix nanoseconds | `t.unix_ns` | `Instant.fromUnixNs(ns)` | the representation itself |
| Unix day + nanoseconds of the day | `t.unixDay()`, `t.nsOfDay()` | `Instant.fromUnixDay(day, ns)` | |
| text | `t.stamp`, `t.date`, `t.restricted`, `t.url`, `t.short`, `t.time`, `t.clock`, `t.mjd`, `t.spoken`, `t.format(&buf, form, precision)` | `emt.parse`, `emt.parseUrl`, `emt.parseTime` | into a caller's `emt.Buffer`; fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly |
| durations | `emt.formatDuration(&buf, ns, .md, 1)` → `"62.5md"`, `a.diffNs(b)` | `emt.parseDuration("62.5md")` → `i128` | |
| ordering | `a.order(b)` → `.lt`, `.eq`, `.gt` | — | or compare `unix_ns` directly |

There is no `now()` in the library because reading a clock is I/O; the command-line tool shows the
two lines it takes with `clock_gettime`.

## Representation

`Instant` is one `i128` of nanoseconds since the Unix epoch, exact over week-years −999,999,999 to
999,999,999 (`i64` nanoseconds would only reach from 1677 to 2262). Errors are an error set
(`error.Syntax`, `error.Range`, `error.Precision`, `error.NoSuchDay`); nothing panics on bad input.
There is no floating point. Zig itself refuses `/` on signed integers, so every division of a
possibly negative value is visibly `@divFloor` or `@mod`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and `std.Uri.parse("http://2026@046.534/")` reads it as
a user and a host. Check `emt.isStamp(s)` before classifying text as an address, host or mention,
never auto-link a stamp, and in URLs use `t.url(&buf, 3)` (`2026%40346.534`) in the path or query —
never directly after `//`. Where `@` is forbidden use `t.restricted(&buf, 3)` (`2026emt346.534`) and
nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
