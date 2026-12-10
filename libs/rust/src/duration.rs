//! Signed durations in decimal days.

use crate::format::{pad_without_truncating, Formatted};
use crate::{Error, MAX_PRECISION, NS128};
use core::fmt;

/// A unit for writing durations. Decidays and centidays are always written as words, so
/// they have no unit here.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Unit {
    /// Days, suffix `d`.
    Days,
    /// Millidays (86.4 s), suffix `md`.
    Millidays,
    /// Microdays (86.4 ms), suffix `ud`. The micro sign is never emitted.
    Microdays,
}

/// A signed span of time with nanosecond resolution. There is no year-length unit:
/// "n years later" is [`Emt::plus_years`](crate::Emt::plus_years).
///
/// `Display` writes decimal days; the precision flag selects the fraction digits
/// (default 3), truncated toward zero.
///
/// ```
/// use earthmetrictime::{Duration, Unit};
/// let d = Duration::from_millidays(62) + Duration::from_microdays(500); // 90 minutes
/// assert_eq!(d, Duration::from_nanos(5_400_000_000_000));
/// assert_eq!(format!("{d:.4}"), "0.0625d");
/// assert_eq!(d.format(Unit::Millidays, 1)?.as_str(), "62.5md");
/// assert_eq!(d.format(Unit::Microdays, 0)?.as_str(), "62500ud");
/// # Ok::<(), earthmetrictime::Error>(())
/// ```
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Duration(i128);

impl Duration {
    /// No time at all.
    pub const ZERO: Duration = Duration(0);
    /// One day: 86 400 s.
    pub const DAY: Duration = Duration(NS128);
    /// One milliday: 86.4 s.
    pub const MILLIDAY: Duration = Duration(NS128 / 1_000);
    /// One microday: 86.4 ms.
    pub const MICRODAY: Duration = Duration(NS128 / 1_000_000);

    /// From nanoseconds.
    pub const fn from_nanos(ns: i128) -> Duration {
        Duration(ns)
    }

    /// From whole days.
    pub const fn from_days(n: i64) -> Duration {
        Duration(n as i128 * NS128)
    }

    /// From whole weeks.
    pub const fn from_weeks(n: i64) -> Duration {
        Duration(n as i128 * 7 * NS128)
    }

    /// From whole millidays.
    pub const fn from_millidays(n: i64) -> Duration {
        Duration(n as i128 * (NS128 / 1_000))
    }

    /// From whole microdays.
    pub const fn from_microdays(n: i64) -> Duration {
        Duration(n as i128 * (NS128 / 1_000_000))
    }

    /// The length in nanoseconds.
    pub const fn as_nanos(self) -> i128 {
        self.0
    }

    /// Whole days, truncated toward zero.
    pub const fn whole_days(self) -> i128 {
        self.0 / NS128
    }

    /// Whether the duration is negative.
    pub const fn is_negative(self) -> bool {
        self.0 < 0
    }

    /// The absolute value (saturating at the largest duration).
    pub const fn abs(self) -> Duration {
        Duration(self.0.saturating_abs())
    }

    /// `self + other`, or `None` on overflow.
    pub const fn checked_add(self, other: Duration) -> Option<Duration> {
        match self.0.checked_add(other.0) {
            Some(v) => Some(Duration(v)),
            None => None,
        }
    }

    /// `self - other`, or `None` on overflow.
    pub const fn checked_sub(self, other: Duration) -> Option<Duration> {
        match self.0.checked_sub(other.0) {
            Some(v) => Some(Duration(v)),
            None => None,
        }
    }

    /// Writes the duration in decimal days (`0.062d`), millidays (`62.5md`) or microdays
    /// (`62500ud`) with `precision` fraction digits (0–18), truncated toward zero.
    pub fn format(self, unit: Unit, precision: u8) -> Result<Formatted, Error> {
        if precision > MAX_PRECISION {
            return Err(Error::Precision);
        }
        let (per, suffix) = match unit {
            Unit::Days => (NS128 as u128, "d"),
            Unit::Millidays => (NS128 as u128 / 1_000, "md"),
            Unit::Microdays => (NS128 as u128 / 1_000_000, "ud"),
        };
        let a = self.0.unsigned_abs();
        let whole = a / per;
        let mut frac = Formatted::new();
        let nonzero = frac.push_frac((a % per) as i64, per as i64, precision) || whole != 0;
        let mut out = Formatted::new();
        if self.0 < 0 && nonzero {
            out.push(b'-');
        }
        out.push_uint(whole, 1);
        if precision > 0 {
            out.push(b'.');
            out.push_str(frac.as_str());
        }
        out.push_str(suffix);
        Ok(out)
    }
}

impl fmt::Display for Duration {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let precision = u8::try_from(f.precision().unwrap_or(3)).map_err(|_| fmt::Error)?;
        let s = self.format(Unit::Days, precision).map_err(|_| fmt::Error)?;
        pad_without_truncating(f, s.as_str())
    }
}

impl core::ops::Add for Duration {
    type Output = Duration;
    fn add(self, other: Duration) -> Duration {
        self.checked_add(other)
            .expect("overflow when adding durations")
    }
}

impl core::ops::Sub for Duration {
    type Output = Duration;
    fn sub(self, other: Duration) -> Duration {
        self.checked_sub(other)
            .expect("overflow when subtracting durations")
    }
}

impl core::ops::Neg for Duration {
    type Output = Duration;
    fn neg(self) -> Duration {
        Duration(
            self.0
                .checked_neg()
                .expect("overflow when negating a duration"),
        )
    }
}

impl core::ops::Mul<i64> for Duration {
    type Output = Duration;
    fn mul(self, n: i64) -> Duration {
        Duration(
            self.0
                .checked_mul(n as i128)
                .expect("overflow when multiplying a duration"),
        )
    }
}

/// `core::time::Duration` is unsigned and always fits.
impl From<core::time::Duration> for Duration {
    fn from(d: core::time::Duration) -> Duration {
        Duration(d.as_nanos() as i128) // at most 2^64 * 10^9 < 2^127
    }
}

/// Fails with [`Error::Range`] for a negative duration or one longer than
/// `core::time::Duration` can hold.
impl TryFrom<Duration> for core::time::Duration {
    type Error = Error;
    fn try_from(d: Duration) -> Result<core::time::Duration, Error> {
        if d.0 < 0 {
            return Err(Error::Range);
        }
        let secs = u64::try_from(d.0 / 1_000_000_000).map_err(|_| Error::Range)?;
        Ok(core::time::Duration::new(
            secs,
            (d.0 % 1_000_000_000) as u32,
        ))
    }
}
