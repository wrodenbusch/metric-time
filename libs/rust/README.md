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

Minimum Rust version 1.63 for the library itself (see STATUS.md). (Not yet published to crates.io; until it is, use `path = "…/libs/rust"`.)
The `emt` command-line tool: `cargo install --path libs/rust --features cli`.

## Example

```rust
use earthmetrictime::{Duration, Emt};

let t: Emt = "2026@346.534".parse()?;                 // strict; the earliest instant in the interval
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
| `sqlx` (PostgreSQL, SQLite) | `sqlx-postgres`, `sqlx-sqlite` | `Type`/`Encode`/`Decode` on `Emt`: a native timestamp | same | PostgreSQL keeps microseconds (floored); SQLite text keeps nanoseconds. `db::UnixNanos` is an exact `BIGINT`. |
| `diesel` (PostgreSQL) | `diesel-postgres` | `ToSql`/`FromSql` for `Timestamptz` and `Timestamp` | same | microseconds (floored); `db::UnixNanos` for `BigInt`. Needs libpq. |
| `serde` | `serde` | stamp string, 18 digits | strict parse | exact round trip |
| `Display` / `FromStr` | — | `{}`, `{:.3}`, `{:.0}` | `"…".parse()` | |
| `Duration` text | — | `d.format(Unit::Millidays, 1)` → `62.5md` | `Duration::parse("62.5md")` | `i128` nanoseconds |

Every conversion goes through the instant; time zones and offsets are irrelevant.

**Exactness.** A stamp names an interval, and parsing returns the earliest nanosecond inside it. With
14 or more fraction digits that is the original instant, so the 18-digit `serde` form round-trips
exactly; shorter stamps (`t.stamp(3)`) are readings and parse to the start of the millidays they name.
`#[serde(with = "earthmetrictime::serde::unix_nanos")]` is available for consumers that want the
nanosecond count as a plain decimal string instead.

A WebAssembly build of this crate with a JavaScript wrapper is in [`wasm/`](wasm/).

## Representation: `i128` nanoseconds

`Emt` wraps an `i128` count of nanoseconds since the Unix epoch. `i64` nanoseconds reach only from
1677 to 2262, while stamps are defined for any year (the shared test vectors span −5000 to 20000);
`i128` is in `core`, is what the `time` and `jiff` crates exchange, and keeps ordering and arithmetic
exact with no special cases. The supported range is week-years −999,999,999 to 999,999,999. `+` and `-`
panic on overflow like `std::time::Instant`; `checked_add` and friends return `Option`. There is no
floating point and no `unsafe`.

## Spoken form

`spoken(534)` / `t.spoken()` gives the English reading, "five thirty-four E M T" (SPEC §3).

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host` and e-mail validators accept it. Check
`earthmetrictime::is_stamp(s)` before classifying text as an address, host or mention, never auto-link
a stamp, and in URLs use `t.url(3)` (`2026%40346.534`) in the path or query — never directly after
`//`. Where `@` is forbidden use `t.restricted(3)` (`2026emt346.534`) and nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
