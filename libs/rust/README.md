# earthmetrictime — Earth Metric Time for Rust

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This crate converts
between Unix time (and `SystemTime`, `chrono`, `time`, `jiff`) and EMT, formats and strictly parses
every written form of the [specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md), and is `#![no_std]` without allocation at its core.

## Install

```toml
[dependencies]
earthmetrictime = { version = "0.1", features = ["serde", "chrono"] }   # features are optional
```

The `emt` command-line tool: `cargo install earthmetrictime --features cli`.

**Not yet published to crates.io.** The two commands above are the ones that will work once it is;
until then depend on a checkout of the [repository](https://github.com/wrodenbusch/metric-time)
with `path = "…/libs/rust"`, or `cargo install --path libs/rust --features cli`.

Minimum Rust version 1.63 for the library as a dependency, with default features or none. The
serde, chrono, time, jiff and database features, and building this repository itself, need a
current toolchain ([STATUS.md](https://github.com/wrodenbusch/metric-time/blob/main/libs/rust/STATUS.md)).

## Example

```rust
use earthmetrictime::{Duration, Emt, WordStyle};

fn main() -> Result<(), earthmetrictime::Error> {
    let t: Emt = "2026@346.534".parse()?;             // strict; the earliest instant in the interval
    assert_eq!(t.to_string(), "2026@346.53400");      // 5 fraction digits by default
    assert_eq!(format!("{t:.3} {}", t.time_of_day(3)), "2026@346.534 534emt");
    assert_eq!((t.week_year(), t.day()), (2026, 346));
    assert_eq!(t.words(WordStyle::Display), "Thursday · week 50 · Q4");
    assert_eq!((t + Duration::from_millidays(250)).stamp(3).as_str(), "2026@346.784");
    Ok(())
}
```

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this crate — use `week_year()`, and convert to and from other calendars through the instant,
never by copying the year number.

## Weeks and quarters count from 1 on screen, from 0 in arithmetic

The day number is a measurement and counts from 0. The `week()`, `weekday()` (`0` = Monday) and
`quarter()` accessors also count from 0, for arithmetic. For display use `t.labels()`: `iso_week`
(1–53, the ISO week number), `iso_weekday` (1 = Monday), `quarter_number` (1–4) and `week_of_quarter`
(1–13); the last two are `None` in the leap week (days 364–370), which belongs to no quarter.
`2026@346` is shown as `Thursday · week 50 · Q4`.

The optional four-week **moons** are labels too: `moon` (1–13) and `day_of_moon` (1–28), `None` in the
leap week. Every moon begins on a Monday.

```rust
use earthmetrictime::{parse_words, Emt, WordStyle};

fn main() -> Result<(), earthmetrictime::Error> {
    let t: Emt = "2026@346".parse()?;
    let l = t.labels();
    assert_eq!((l.moon, l.day_of_moon), (Some(13), Some(11)));
    assert_eq!(t.words(WordStyle::Moon), "moon 13, day 11, 2026");
    assert_eq!(parse_words("moon 13, day 11, 2026")?, (2026, 346));
    Ok(())
}
```

## Dates in words and recurrences

| `WordStyle` | `t.words(style)` for `2026@346` |
|---|---|
| `Day` | 2026 day 346 |
| `Quarter` | the 11th Thursday of Q4 2026 (leap week: leap Thursday 2026) |
| `Season` | the 11th Thursday of Fall 2026 (casual use only) |
| `Year` | the 50th Thursday of 2026 |
| `Week` | Thursday of week 50, 2026 |
| `Moon` | moon 13, day 11, 2026 (leap week: leap Thursday 2026) |
| `Display` | Thursday · week 50 · Q4 |

`parse_words(s)` reads every form but `Display` back to `(week_year, day)`, strictly: exact casing
and spacing, the correct ordinal suffix, a canonical year; "Autumn" is accepted for "Fall".
`nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday)` and `nth_weekday_of_year` give day
numbers (`n` negative counts from the end: −1 is the last), and `t.next_quarterly(n, iso_weekday)` is
the start of the next such day after `t` — "every third Monday of the quarter" is days 014, 105, 196
and 287 in every year. English only in this version.

## Durations: deci, centi, milli, micro

A day divides into 10 deci (`dd`, 2 h 24 min), 100 centi (`cd`, 14 min 24 s), 1000 milli (`md`, 86.4 s)
and a million micro (`ud`, 86.4 ms); read a clock digit by digit, `.534` is 5 deci, 3 centi, 4 milli.
The units are the constants `DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY` and `MICRODAY` (integer
nanoseconds, `u64`), the same as `Duration::DAY` … `Duration::MICRODAY`, and the `Unit` enum.

```rust
use earthmetrictime::{Duration, DurationStyle, Unit};

fn main() -> Result<(), earthmetrictime::Error> {
    let d = Duration::parse("2cd")?;                       // 2 centidays = 28 min 48 s
    assert_eq!(d, Duration::CENTIDAY * 2);
    assert_eq!(d.format(Unit::Millidays, 0)?, "20md");
    let half_hour = Duration::from_nanos(1_800_000_000_000);
    assert_eq!(half_hour.words(None, DurationStyle::Short, 0)?, "2 centi");      // auto unit
    assert_eq!(half_hour.words(None, DurationStyle::Formal, 0)?, "2 centidays");
    assert_eq!(Duration::parse_words("1 deciday")?, Duration::DECIDAY);
    Ok(())
}
```

`Duration::words` writes the number exactly as `format` would (truncated, `precision` decimals) and
uses the singular only for exactly `1` or `-1`; `Duration::parse_words` reads both styles back strictly.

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
| `sqlx` 0.9 (PostgreSQL, SQLite) | `sqlx09-postgres`, `sqlx09-sqlite` (enable a sqlx runtime yourself) | `Type`/`Encode`/`Decode` on `Emt`: a native timestamp | same | PostgreSQL keeps microseconds (floored); SQLite text keeps nanoseconds. `db::UnixNanos` is an exact `BIGINT`. |
| `diesel` 2 (PostgreSQL) | `diesel-postgres` | `ToSql`/`FromSql` for `Timestamptz` and `Timestamp` | same | microseconds (floored); `db::UnixNanos` for `BigInt`. Needs libpq. |
| `serde` | `serde` | stamp string, 18 digits | strict parse | exact round trip |
| `Display` / `FromStr` | — | `{}`, `{:.3}`, `{:.0}` | `"…".parse()` | |
| `Duration` text | — | `d.format(Unit::Centidays, 2)` → `6.25cd`, `d.words(None, DurationStyle::Short, 0)` → `6 centi` | `Duration::parse("6.25cd")`, `Duration::parse_words("6 centi")` | `i128` nanoseconds |

Every conversion goes through the instant; time zones and offsets are irrelevant.

**Exactness.** A stamp names an interval, and parsing returns the earliest nanosecond inside it. With
14 or more fraction digits that is the original instant, so the 18-digit `serde` form round-trips
exactly; shorter stamps (`t.stamp(3)`) are readings and parse to the start of the millidays they name.
`#[serde(with = "earthmetrictime::serde::unix_nanos")]` is available for consumers that want the
nanosecond count as a plain decimal string instead.

A WebAssembly build of this crate with a JavaScript wrapper is in
[`libs/rust/wasm/`](https://github.com/wrodenbusch/metric-time/tree/main/libs/rust/wasm) in the repository.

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

See [STATUS.md](https://github.com/wrodenbusch/metric-time/blob/main/libs/rust/STATUS.md) for exactly what has been tested.

## Licence

MIT OR Apache-2.0, at your option (`LICENSE-MIT`, `LICENSE-APACHE`).
