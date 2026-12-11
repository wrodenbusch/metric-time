//! Earth Metric Time (<https://earthmetrictime.org>): one decimal clock and one calendar
//! for the whole Earth.
//!
//! ```text
//! 2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
//! 534emt          the time of day alone
//! ```
//!
//! ```
//! use earthmetrictime::Emt;
//!
//! let t: Emt = "2026@346.534".parse()?;
//! assert_eq!(t.to_string(), "2026@346.53400");        // 5 fraction digits by default
//! assert_eq!(format!("{t:.3}"), "2026@346.534");      // or any precision from 0 to 18
//! assert_eq!(t.time_of_day(3).as_str(), "534emt");
//! assert_eq!((t.week_year(), t.day(), t.weekday()), (2026, 346, 3)); // 3 = Thursday
//! # Ok::<(), earthmetrictime::Error>(())
//! ```
//!
//! # The year is the week-year
//!
//! The year of an EMT date is the ISO 8601 week-numbering year, **not** the Gregorian
//! year: 1 January 2027 is `2026@368`. That is why the accessor is [`Emt::week_year`]
//! and nothing in this crate is called plain `year`. Days, weeks, weekdays and quarters
//! count from 0 for arithmetic; for display, [`Emt::labels`] gives the ISO week (1–53),
//! the weekday (1 = Monday), the quarter (1–4) and the week of the quarter (1–13). Convert
//! to and from other calendars through the instant, never by copying the year number.
//!
//! # Dates in words and recurrences
//!
//! ```
//! use earthmetrictime::{nth_weekday_of_quarter, parse_words, Emt, WordStyle};
//!
//! let t: Emt = "2026@346.534".parse()?;
//! assert_eq!(t.words(WordStyle::Display), "Thursday · week 50 · Q4");
//! assert_eq!(t.words(WordStyle::Quarter), "the 11th Thursday of Q4 2026");
//! assert_eq!(parse_words("Thursday of week 50, 2026")?, (2026, 346));
//! assert_eq!(nth_weekday_of_quarter(2026, 4, -1, 5)?, 361);   // the last Friday of Q4
//! assert_eq!(t.words(WordStyle::Moon), "moon 13, day 11, 2026");
//! # Ok::<(), earthmetrictime::Error>(())
//! ```
//!
//! # Representation
//!
//! An [`Emt`] is an `i128` count of nanoseconds since the Unix epoch (POSIX time: every
//! day is exactly 86 400 s). `i128` rather than `i64` because `i64` nanoseconds only
//! reach from 1677 to 2262, while EMT stamps are defined for any year; `i128` is also the
//! interchange type of the `time` and `jiff` crates, is available in `core`, and makes
//! ordering and arithmetic trivially exact. The supported range is week-years
//! -999,999,999 to 999,999,999 ([`Emt::MIN`] to [`Emt::MAX`]).
//!
//! There is no floating point anywhere in the crate. Fractions are truncated, never
//! rounded, and every division is a floor division.
//!
//! # Features
//!
//! | feature | adds |
//! |---|---|
//! | `std` (default) | `SystemTime` conversions, [`Emt::now`], `std::error::Error` |
//! | `serde` | `Serialize`/`Deserialize` as a stamp string, plus [`serde::unix_nanos`] |
//! | `chrono` | conversions with `chrono::DateTime` |
//! | `time` | conversions with `time::OffsetDateTime` |
//! | `jiff` | conversions with `jiff::Timestamp` |
//! | `sqlx09-postgres`, `sqlx09-sqlite` | `sqlx` 0.9 `Type`/`Encode`/`Decode` (native timestamps) and [`db::UnixNanos`]; enable a sqlx runtime feature yourself |
//! | `diesel-postgres` | `diesel` `ToSql`/`FromSql` for `Timestamptz`/`Timestamp`, and [`db::UnixNanos`] for `BigInt` |
//! | `cli` | the `emt` binary |
//!
//! Without `std` the crate is `#![no_std]` and does not allocate.
//!
//! # Units of duration
//!
//! [`DAY`], [`DECIDAY`] (`dd`), [`CENTIDAY`] (`cd`), [`MILLIDAY`] (`md`) and [`MICRODAY`]
//! (`ud`) in nanoseconds; [`Duration`] parses and formats all five and writes them in words
//! ("2 centi", "2 centidays") with [`Duration::words`].
//!
//! # A stamp is not an e-mail address
//!
//! `2026@346.534` has the shape of an e-mail address and of `user@host`. Check
//! [`is_stamp`] before classifying text as an address, host or mention; never auto-link
//! a stamp; in a URL use [`Emt::url`] (`2026%40346.534`) in the path or query and never
//! put a stamp directly after `//`. Keep machine logs on ISO 8601 UTC and carry the
//! stamp as an additional field.
#![cfg_attr(not(feature = "std"), no_std)]
#![forbid(unsafe_code)]
#![warn(missing_docs)]

/// Compiles and runs the code blocks of README.md as doc-tests.
#[cfg(doctest)]
#[doc = include_str!("../README.md")]
struct ReadmeDoctests;

mod adapters;
#[cfg(any(
    feature = "sqlx09-postgres",
    feature = "sqlx09-sqlite",
    feature = "diesel-postgres"
))]
pub mod db;
mod duration;
mod format;
mod parse;
#[cfg(feature = "serde")]
pub mod serde;
mod words;

pub use duration::{Duration, DurationStyle, Unit};
pub use format::{spoken, Form, Formatted};
pub use parse::{is_stamp, parse_time_of_day};
pub use words::{
    labels, nth_weekday_of_quarter, nth_weekday_of_year, ordinal, parse_words, words, Labels,
    WordStyle, SEASON_NAMES, WEEKDAY_NAMES,
};

use core::fmt;

/// The version of the specification and shared test vectors this crate implements.
pub const SPEC_VERSION: &str = "1.0-draft7";

/// One day (`d`) in nanoseconds: 86 400 s. See also [`Duration::DAY`].
pub const DAY: u64 = NANOS_PER_DAY;
/// One deciday (`dd`) in nanoseconds: 2 h 24 min.
pub const DECIDAY: u64 = NANOS_PER_DAY / 10;
/// One centiday (`cd`) in nanoseconds: 14 min 24 s.
pub const CENTIDAY: u64 = NANOS_PER_DAY / 100;
/// One milliday (`md`) in nanoseconds: 86.4 s.
pub const MILLIDAY: u64 = NANOS_PER_DAY / 1_000;
/// One microday (`ud`) in nanoseconds: 86.4 ms.
pub const MICRODAY: u64 = NANOS_PER_DAY / 1_000_000;

/// The length of every EMT day in nanoseconds: exactly 86 400 SI seconds.
pub const NANOS_PER_DAY: u64 = 86_400_000_000_000;
/// The Modified Julian Date of 1970-01-01.
pub const MJD_UNIX_EPOCH: i64 = 40_587;
/// The largest number of fraction digits that can be formatted or parsed.
pub const MAX_PRECISION: u8 = 18;
/// The earliest supported week-year.
pub const MIN_WEEK_YEAR: i32 = -999_999_999;
/// The latest supported week-year.
pub const MAX_WEEK_YEAR: i32 = 999_999_999;

pub(crate) const NS: i64 = NANOS_PER_DAY as i64;
pub(crate) const NS128: i128 = NANOS_PER_DAY as i128;

/// Everything that can go wrong in this crate.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[non_exhaustive]
pub enum Error {
    /// The string is not a strictly valid Earth Metric Time string.
    Syntax,
    /// The value is well formed but outside the supported range, or names a day that
    /// does not exist in that week-year (for example `2025@364`).
    Range,
    /// The requested number of fraction digits is not allowed for the form.
    Precision,
    /// `plus_years` in [`Overflow::Error`] mode landed a leap-week day in a short year.
    NoSuchDay,
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Error::Syntax => "not an Earth Metric Time string",
            Error::Range => "Earth Metric Time value out of range",
            Error::Precision => "precision out of range",
            Error::NoSuchDay => "no such day in target week-year",
        })
    }
}

#[cfg(feature = "std")]
impl std::error::Error for Error {}

// ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------
//
// Rust's `/` and `%` truncate toward zero. Every division whose dividend can be negative
// uses `div_euclid`/`rem_euclid`, which equal floor division for a positive divisor.

const fn days_from_civil(y: i64, m: i64, d: i64) -> i64 {
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y - era * 400; // 0..=399
    let mm = if m > 2 { m - 3 } else { m + 9 };
    let doy = (153 * mm + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe - 719_468
}

const fn civil_year(unix_day: i64) -> i64 {
    let z = unix_day + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097; // 0..=146096
    let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    yoe + era * 400 + if mp >= 10 { 1 } else { 0 } // mp >= 10 is January or February
}

const fn weekday_of_unix_day(unix_day: i64) -> i64 {
    (unix_day + 3).rem_euclid(7) // 0 = Monday; 1970-01-01 was a Thursday
}

const fn year_start_raw(week_year: i64) -> i64 {
    let jan4 = days_from_civil(week_year, 1, 4);
    jan4 - weekday_of_unix_day(jan4)
}

pub(crate) const fn year_length_raw(week_year: i64) -> i64 {
    year_start_raw(week_year + 1) - year_start_raw(week_year)
}

pub(crate) const fn week_year_ok(y: i64) -> bool {
    y >= MIN_WEEK_YEAR as i64 && y <= MAX_WEEK_YEAR as i64
}

const MIN_UNIX_DAY: i64 = year_start_raw(MIN_WEEK_YEAR as i64);
const MAX_UNIX_DAY: i64 = year_start_raw(MAX_WEEK_YEAR as i64 + 1) - 1;

/// The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
/// containing 4 January of that Gregorian year.
pub const fn year_start(week_year: i32) -> Result<i64, Error> {
    if !week_year_ok(week_year as i64) {
        return Err(Error::Range);
    }
    Ok(year_start_raw(week_year as i64))
}

/// The number of days in a week-year: 364, or 371 in a long year.
pub const fn year_length(week_year: i32) -> Result<u16, Error> {
    if !week_year_ok(week_year as i64) {
        return Err(Error::Range);
    }
    Ok(year_length_raw(week_year as i64) as u16)
}

/// Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
/// Out-of-range week-years are reported as not long.
pub const fn is_long_year(week_year: i32) -> bool {
    week_year_ok(week_year as i64) && year_length_raw(week_year as i64) == 371
}

/// What `plus_years` does when a leap-week day (364–370) lands in a short year.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub enum Overflow {
    /// Move to day 363, the last day of the short year. The default.
    #[default]
    Clamp,
    /// Return [`Error::NoSuchDay`] instead.
    Error,
}

/// The same day number `n` week-years on: returns `(week_year, day, clamped)`.
///
/// ```
/// use earthmetrictime::{plus_years, Overflow, Error};
/// assert_eq!(plus_years(2026, 346, 1, Overflow::Clamp), Ok((2027, 346, false)));
/// assert_eq!(plus_years(2026, 370, 1, Overflow::Clamp), Ok((2027, 363, true)));
/// assert_eq!(plus_years(2026, 370, 1, Overflow::Error), Err(Error::NoSuchDay));
/// ```
pub const fn plus_years(
    week_year: i32,
    day: u16,
    n: i32,
    mode: Overflow,
) -> Result<(i32, u16, bool), Error> {
    if !week_year_ok(week_year as i64) || day as i64 >= year_length_raw(week_year as i64) {
        return Err(Error::Range);
    }
    let y = week_year as i64 + n as i64;
    if !week_year_ok(y) {
        return Err(Error::Range);
    }
    if day as i64 >= year_length_raw(y) {
        return match mode {
            Overflow::Clamp => Ok((y as i32, 363, true)),
            Overflow::Error => Err(Error::NoSuchDay),
        };
    }
    Ok((y as i32, day, false))
}

/// Every EMT field of an instant. Returned by [`Emt::fields`].
///
/// These are the 0-based fields used for arithmetic. For display, use
/// [`Fields::labels`]: weeks, weekdays and quarters counted from 1 (SPEC §3a).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[non_exhaustive]
pub struct Fields {
    /// The ISO 8601 week-numbering year. Not the Gregorian year.
    pub week_year: i32,
    /// Day of the week-year, counting from 0 (0–363, or 0–370 in a long year).
    pub day: u16,
    /// Nanoseconds since the day began at 00:00 UTC.
    pub ns_of_day: u64,
    /// 0 = Monday … 6 = Sunday.
    pub weekday: u8,
    /// Week of the week-year, counting from 0. The ISO week number is `week + 1`
    /// ([`Labels::iso_week`]).
    pub week: u8,
    /// The 91-day quarter, 0–3; 4 means the leap week, which belongs to no quarter.
    pub quarter: u8,
    /// Whether the instant falls in the leap week (days 364–370).
    pub leap_week: bool,
    /// Whether the week-year has 371 days.
    pub long_year: bool,
    /// The whole Modified Julian Date.
    pub mjd_day: i64,
}

/// An instant on the POSIX time scale with nanosecond resolution, read as Earth Metric
/// Time. `Default` is the Unix epoch, `1970@003`.
///
/// `Display` writes the stamp; the precision flag selects the number of fraction digits
/// (default 5, maximum 18, `{:.0}` for the date alone). `FromStr` is the strict parser
/// [`Emt::parse`].
#[derive(Clone, Copy, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
#[cfg_attr(
    feature = "diesel-postgres",
    derive(diesel::expression::AsExpression, diesel::deserialize::FromSqlRow)
)]
#[cfg_attr(feature = "diesel-postgres", diesel(sql_type = diesel::sql_types::Timestamptz))]
#[cfg_attr(feature = "diesel-postgres", diesel(sql_type = diesel::sql_types::Timestamp))]
pub struct Emt(i128);

impl Emt {
    /// The earliest representable instant: the start of week-year -999,999,999.
    pub const MIN: Emt = Emt(MIN_UNIX_DAY as i128 * NS128);
    /// The latest representable instant: the last nanosecond of week-year 999,999,999.
    pub const MAX: Emt = Emt((MAX_UNIX_DAY as i128 + 1) * NS128 - 1);
    /// 1970-01-01T00:00:00Z, which is `1970@003.000`.
    pub const UNIX_EPOCH: Emt = Emt(0);

    /// From nanoseconds since the Unix epoch.
    pub const fn from_unix_nanos(ns: i128) -> Result<Emt, Error> {
        if ns < Emt::MIN.0 || ns > Emt::MAX.0 {
            return Err(Error::Range);
        }
        Ok(Emt(ns))
    }

    /// From nanoseconds since the Unix epoch held in an `i64`; every `i64` is in range.
    pub const fn from_unix_nanos_i64(ns: i64) -> Emt {
        Emt(ns as i128)
    }

    /// From a Unix day number (days since 1970-01-01, may be negative) and the
    /// nanoseconds elapsed in that day.
    pub const fn from_unix_day(unix_day: i64, ns_of_day: u64) -> Result<Emt, Error> {
        if unix_day < MIN_UNIX_DAY || unix_day > MAX_UNIX_DAY || ns_of_day >= NANOS_PER_DAY {
            return Err(Error::Range);
        }
        Ok(Emt(unix_day as i128 * NS128 + ns_of_day as i128))
    }

    /// From EMT fields. `day` counts from 0 and must exist in the week-year.
    ///
    /// ```
    /// use earthmetrictime::{Emt, Error};
    /// assert_eq!(Emt::from_week_year_day(2026, 346, 0)?.date().as_str(), "2026@346");
    /// assert_eq!(Emt::from_week_year_day(2025, 364, 0), Err(Error::Range)); // a short year
    /// # Ok::<(), Error>(())
    /// ```
    pub const fn from_week_year_day(
        week_year: i32,
        day: u16,
        ns_of_day: u64,
    ) -> Result<Emt, Error> {
        if !week_year_ok(week_year as i64)
            || day as i64 >= year_length_raw(week_year as i64)
            || ns_of_day >= NANOS_PER_DAY
        {
            return Err(Error::Range);
        }
        let unix_day = year_start_raw(week_year as i64) + day as i64;
        Ok(Emt(unix_day as i128 * NS128 + ns_of_day as i128))
    }

    /// The current instant from the system clock.
    #[cfg(feature = "std")]
    pub fn now() -> Emt {
        Emt::try_from(std::time::SystemTime::now()).expect("system clock within the EMT range")
    }

    /// Nanoseconds since the Unix epoch.
    pub const fn unix_nanos(self) -> i128 {
        self.0
    }

    /// Nanoseconds since the Unix epoch as an `i64`, or `None` before 1677 or after 2262.
    pub const fn unix_nanos_i64(self) -> Option<i64> {
        if self.0 < i64::MIN as i128 || self.0 > i64::MAX as i128 {
            return None;
        }
        Some(self.0 as i64)
    }

    /// (Unix day, nanoseconds of day), by floor division.
    pub(crate) const fn split(self) -> (i64, i64) {
        (
            self.0.div_euclid(NS128) as i64,
            self.0.rem_euclid(NS128) as i64,
        )
    }

    /// The day number counted from 1970-01-01 (negative before it).
    pub const fn unix_day(self) -> i64 {
        self.split().0
    }

    /// Nanoseconds since the day began at 00:00 UTC, `0 <= ns_of_day < NANOS_PER_DAY`.
    pub const fn ns_of_day(self) -> u64 {
        self.split().1 as u64
    }

    /// The whole Modified Julian Date.
    pub const fn mjd_day(self) -> i64 {
        self.unix_day() + MJD_UNIX_EPOCH
    }

    /// Every field at once.
    pub const fn fields(self) -> Fields {
        let (unix_day, ns) = self.split();
        let wd = weekday_of_unix_day(unix_day);
        let wy = civil_year(unix_day - wd + 3); // the year of this week's Thursday
        let day = unix_day - year_start_raw(wy);
        Fields {
            week_year: wy as i32,
            day: day as u16,
            ns_of_day: ns as u64,
            weekday: wd as u8,
            week: (day / 7) as u8,
            quarter: (day / 91) as u8,
            leap_week: day >= 364,
            long_year: year_length_raw(wy) == 371,
            mjd_day: unix_day + MJD_UNIX_EPOCH,
        }
    }

    /// The ISO 8601 week-numbering year. **Not** the Gregorian year: the two differ on a
    /// few days around most New Years.
    pub const fn week_year(self) -> i32 {
        self.fields().week_year
    }

    /// Day of the week-year, counting from 0.
    pub const fn day(self) -> u16 {
        self.fields().day
    }

    /// Day of the week: 0 = Monday … 6 = Sunday.
    pub const fn weekday(self) -> u8 {
        weekday_of_unix_day(self.unix_day()) as u8
    }

    /// Week of the week-year, counting from 0. The ISO week number is `week() + 1`.
    pub const fn week(self) -> u8 {
        self.fields().week
    }

    /// The 91-day quarter, 0–3; 4 means the leap week.
    pub const fn quarter(self) -> u8 {
        self.fields().quarter
    }

    /// Whether the instant falls in the leap week (days 364–370).
    pub const fn leap_week(self) -> bool {
        self.fields().leap_week
    }

    /// Whether the instant's week-year has 371 days.
    pub const fn long_year(self) -> bool {
        self.fields().long_year
    }

    /// The instant at which this day began (fraction `.000`).
    pub const fn start_of_day(self) -> Emt {
        Emt(self.0 - self.split().1 as i128)
    }

    // ---------- arithmetic ----------

    /// `self + d`, or `None` if the result is outside [`Emt::MIN`]..=[`Emt::MAX`].
    pub const fn checked_add(self, d: Duration) -> Option<Emt> {
        match self.0.checked_add(d.as_nanos()) {
            Some(ns) => match Emt::from_unix_nanos(ns) {
                Ok(e) => Some(e),
                Err(_) => None,
            },
            None => None,
        }
    }

    /// `self - d`, or `None` if the result is out of range.
    pub const fn checked_sub(self, d: Duration) -> Option<Emt> {
        match self.0.checked_sub(d.as_nanos()) {
            Some(ns) => match Emt::from_unix_nanos(ns) {
                Ok(e) => Some(e),
                Err(_) => None,
            },
            None => None,
        }
    }

    /// The instant `n` days later (earlier if negative) at the same time of day, or
    /// `None` if out of range.
    pub const fn checked_add_days(self, n: i64) -> Option<Emt> {
        self.checked_add(Duration::from_days(n))
    }

    /// The duration from `earlier` to `self` (negative if `earlier` is later). Never overflows.
    pub const fn duration_since(self, earlier: Emt) -> Duration {
        Duration::from_nanos(self.0 - earlier.0)
    }

    /// The same day number and time of day `n` week-years on. A leap-week day (364–370)
    /// that lands in a short year becomes day 363 with [`Overflow::Clamp`] and is
    /// [`Error::NoSuchDay`] with [`Overflow::Error`].
    ///
    /// ```
    /// use earthmetrictime::{Emt, Overflow};
    /// let t: Emt = "2026@368.5".parse()?;      // 1 January 2027, in the leap week
    /// assert_eq!(t.plus_years(1, Overflow::Clamp)?.stamp(1).as_str(), "2027@363.5");
    /// assert!(t.plus_years(1, Overflow::Error).is_err());
    /// assert_eq!(t.plus_years(6, Overflow::Error)?.stamp(1).as_str(), "2032@368.5");
    /// # Ok::<(), earthmetrictime::Error>(())
    /// ```
    pub const fn plus_years(self, n: i32, mode: Overflow) -> Result<Emt, Error> {
        let f = self.fields();
        match plus_years(f.week_year, f.day, n, mode) {
            Ok((y, d, _)) => Emt::from_week_year_day(y, d, f.ns_of_day),
            Err(e) => Err(e),
        }
    }
}

impl fmt::Debug for Emt {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "Emt({}, unix_nanos: {})", self.stamp(9).as_str(), self.0)
    }
}

impl core::ops::Add<Duration> for Emt {
    type Output = Emt;
    /// Panics if the result is out of range; see [`Emt::checked_add`].
    fn add(self, d: Duration) -> Emt {
        self.checked_add(d)
            .expect("overflow when adding a duration to an Emt")
    }
}

impl core::ops::Sub<Duration> for Emt {
    type Output = Emt;
    /// Panics if the result is out of range; see [`Emt::checked_sub`].
    fn sub(self, d: Duration) -> Emt {
        self.checked_sub(d)
            .expect("overflow when subtracting a duration from an Emt")
    }
}

impl core::ops::Sub<Emt> for Emt {
    type Output = Duration;
    fn sub(self, other: Emt) -> Duration {
        self.duration_since(other)
    }
}

impl core::ops::AddAssign<Duration> for Emt {
    fn add_assign(&mut self, d: Duration) {
        *self = *self + d;
    }
}

impl core::ops::SubAssign<Duration> for Emt {
    fn sub_assign(&mut self, d: Duration) {
        *self = *self - d;
    }
}
