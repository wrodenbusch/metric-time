# earthmetrictime — Earth Metric Time for Rust

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This crate converts
between Unix time (and `SystemTime`, `chrono`, `time`, `jiff`) and EMT, formats and strictly parses
every written form of the [specification](../../SPEC.md), and is `#![no_std]` without allocation at its core.

## Install

```toml
[dependencies]
earthmetrictime = { version = "0.1", features = ["serde", "chrono"] }   # features are optional
```

(Not yet published to crates.io; until it is, use `path = "…/libs/rust"`.)
The `emt` command-line tool: `cargo install --path libs/rust --features cli`.

## Example

```rust
use earthmetrictime::{Duration, Emt};

let t: Emt = "2026@346.534".parse()?;                 // strict; the start of the interval it names
assert_eq!(t.to_string(), "2026@346.53400");          // 5 fraction digits by default
assert_eq!(format!("{t:.3} {}", t.time_of_day(3)), "2026@346.534 534emt");
assert_eq!((t.week_year(), t.day(), t.weekday()), (2026, 346, 3));
assert_eq!((t + Duration::from_millidays(250)).stamp(3).as_str(), "2026@346.784");
# Ok::<(), earthmetrictime::Error>(())
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this crate — use `week_year()`, and convert to and from other calendars through the instant,
never by copying the year number. Days, weeks, weekdays (`0` = Monday) and quarters all count from 0.

## Adapters

| Type | Feature | From EMT | To EMT | Range |
|---|---|---|---|---|
| `i128` Unix nanoseconds | — | `t.unix_nanos()` | `Emt::from_unix_nanos(ns)?` | everything |
| `i64` Unix nanoseconds | — | `t.unix_nanos_i64()` → `Option` | `Emt::from_unix_nanos_i64(ns)` | 1677–2262 |
| `core::time::Duration` | — | `core::time::Duration::try_from(d)?` | `Duration::from(d)` | non-negative |
| `std::time::SystemTime` | `std` (default) | `SystemTime::try_from(t)?` | `Emt::try_from(st)?`, `Emt::now()` | platform |
| `chrono::DateTime<Tz>` | `chrono` | `DateTime::<Utc>::try_from(t)?` | `Emt::from(dt)` | about ±262,000 years |
| `time::OffsetDateTime` | `time` | `OffsetDateTime::try_from(t)?` (UTC) | `Emt::from(odt)` | years ±9999 |
| `jiff::Timestamp` | `jiff` | `Timestamp::try_from(t)?` | `Emt::from(ts)` | years −9999…9999 |
| `serde` | `serde` | stamp string, 18 digits | strict parse | see below |
| `Display` / `FromStr` | — | `{}`, `{:.3}`, `{:.0}` | `"…".parse()` | |

Every conversion goes through the instant; time zones and offsets are irrelevant.

**A stamp is a reading, not a lossless encoding.** A day is not a power-of-ten number of nanoseconds,
fractions are truncated when written and floored when read, so an `Emt` serialized as a stamp can come
back one nanosecond early (even for whole seconds). Where exactness matters use
`#[serde(with = "earthmetrictime::serde::unix_nanos")]`, which writes the nanosecond count as a decimal
string, and carry the stamp alongside.

## Representation: `i128` nanoseconds

`Emt` wraps an `i128` count of nanoseconds since the Unix epoch. `i64` nanoseconds reach only from
1677 to 2262, while stamps are defined for any year (the shared test vectors span −5000 to 20000);
`i128` is in `core`, is what the `time` and `jiff` crates exchange, and keeps ordering and arithmetic
exact with no special cases. The supported range is week-years −999,999,999 to 999,999,999. `+` and `-`
panic on overflow like `std::time::Instant`; `checked_add` and friends return `Option`. There is no
floating point and no `unsafe`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host` and e-mail validators accept it. Check
`earthmetrictime::is_stamp(s)` before classifying text as an address, host or mention, never auto-link
a stamp, and in URLs use `t.url(3)` (`2026%40346.534`) in the path or query — never directly after
`//`. Where `@` is forbidden use `t.restricted(3)` (`2026emt346.534`) and nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
