//! Signed durations in decimal days.

use crate::format::{pad_without_truncating, Formatted};
use crate::{Error, MAX_PRECISION, NS128};
use core::fmt;

/// A unit of duration (SPEC §3b): day `d`, deciday `dd`, centiday `cd`, milliday `md`,
/// microday `ud`.
///
/// Non-exhaustive: units may be added in a minor release, so a `match` needs a `_` arm.
///
/// ```compile_fail
/// # use earthmetrictime::Unit;
/// fn suffix(u: Unit) -> &'static str {
///     match u {
///         Unit::Days => "d",
///         Unit::Decidays => "dd",
///         Unit::Centidays => "cd",
///         Unit::Millidays => "md",
///         Unit::Microdays => "ud",
///     }
/// }
/// ```
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[non_exhaustive]
pub enum Unit {
    /// Days, suffix `d`.
    Days,
    /// Decidays (2 h 24 min), suffix `dd`.
    Decidays,
    /// Centidays (14 min 24 s), suffix `cd`.
    Centidays,
    /// Millidays (86.4 s), suffix `md`.
    Millidays,
    /// Microdays (86.4 ms), suffix `ud`. The micro sign is never emitted.
    Microdays,
}

impl Unit {
    /// Every unit, largest first.
    pub const ALL: [Unit; 5] = [
        Unit::Days,
        Unit::Decidays,
        Unit::Centidays,
        Unit::Millidays,
        Unit::Microdays,
    ];

    /// The symbol written after a number: `d`, `dd`, `cd`, `md` or `ud`.
    pub const fn symbol(self) -> &'static str {
        match self {
            Unit::Days => "d",
            Unit::Decidays => "dd",
            Unit::Centidays => "cd",
            Unit::Millidays => "md",
            Unit::Microdays => "ud",
        }
    }

    /// One of this unit, e.g. `Unit::Centidays.duration() == Duration::CENTIDAY`.
    pub const fn duration(self) -> Duration {
        Duration(self.per() as i128)
    }

    const fn per(self) -> u128 {
        NS128 as u128
            / match self {
                Unit::Days => 1,
                Unit::Decidays => 10,
                Unit::Centidays => 100,
                Unit::Millidays => 1_000,
                Unit::Microdays => 1_000_000,
            }
    }

    /// (singular, plural) names in a style.
    const fn names(self, style: DurationStyle) -> (&'static str, &'static str) {
        match (style, self) {
            (_, Unit::Days) => ("day", "days"),
            (DurationStyle::Short, Unit::Decidays) => ("deci", "deci"),
            (DurationStyle::Short, Unit::Centidays) => ("centi", "centi"),
            (DurationStyle::Short, Unit::Millidays) => ("milli", "milli"),
            (DurationStyle::Short, Unit::Microdays) => ("micro", "micro"),
            (DurationStyle::Formal, Unit::Decidays) => ("deciday", "decidays"),
            (DurationStyle::Formal, Unit::Centidays) => ("centiday", "centidays"),
            (DurationStyle::Formal, Unit::Millidays) => ("milliday", "millidays"),
            (DurationStyle::Formal, Unit::Microdays) => ("microday", "microdays"),
        }
    }
}

/// How [`Duration::words`] names the unit (SPEC §3b).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
#[non_exhaustive]
pub enum DurationStyle {
    /// The everyday form: `day`/`days`, and `deci`, `centi`, `milli`, `micro` with no
    /// plural — "2 centi". The default.
    #[default]
    Short,
    /// The formal form: `day`/`days`, `deciday`/`decidays`, `centiday`/`centidays`, …
    Formal,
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
    /// One deciday: 2 h 24 min.
    pub const DECIDAY: Duration = Duration(NS128 / 10);
    /// One centiday: 14 min 24 s.
    pub const CENTIDAY: Duration = Duration(NS128 / 100);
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

    /// From whole decidays.
    pub const fn from_decidays(n: i64) -> Duration {
        Duration(n as i128 * (NS128 / 10))
    }

    /// From whole centidays.
    pub const fn from_centidays(n: i64) -> Duration {
        Duration(n as i128 * (NS128 / 100))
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

    /// Parses a duration written in decimal days (`0.0625d`), decidays (`1.5dd`),
    /// centidays (`2cd`), millidays (`62.5md`) or microdays (`10ud`; the spelling `10µd`
    /// is accepted too). The magnitude is the
    /// smallest one inside the interval the digits name (else it is truncated toward
    /// zero), so `Duration::parse(&d.format(unit, p)?)` formats back identically, and 14
    /// fraction digits of a day carry a nanosecond duration exactly.
    ///
    /// Parsing is strict: an optional `-`, digits with no leading zeros beyond a single
    /// `0`, an optional `.` with 1 to 18 digits, then the unit; no white space.
    /// A value too large for the type is [`Error::Range`].
    ///
    /// ```
    /// use earthmetrictime::{Duration, Error};
    /// assert_eq!(Duration::parse("62.5md"), Ok(Duration::from_nanos(5_400_000_000_000)));
    /// assert_eq!(Duration::parse("2cd"), Ok(Duration::CENTIDAY * 2));
    /// assert_eq!("-1.5d".parse::<Duration>()?.as_nanos(), -129_600_000_000_000);
    /// assert_eq!(Duration::parse("1 d"), Err(Error::Syntax));
    /// # Ok::<(), Error>(())
    /// ```
    pub fn parse(s: &str) -> Result<Duration, Error> {
        let b = s.as_bytes();
        let (b, unit) = if let Some(rest) = b.strip_suffix(b"md") {
            (rest, Unit::Millidays)
        } else if let Some(rest) = b.strip_suffix(b"ud") {
            (rest, Unit::Microdays)
        } else if let Some(rest) = b.strip_suffix("µd".as_bytes()) {
            (rest, Unit::Microdays)
        } else if let Some(rest) = b.strip_suffix(b"dd") {
            (rest, Unit::Decidays)
        } else if let Some(rest) = b.strip_suffix(b"cd") {
            (rest, Unit::Centidays)
        } else if let Some(rest) = b.strip_suffix(b"d") {
            (rest, Unit::Days)
        } else {
            return Err(Error::Syntax);
        };
        Duration::parse_number(b, unit)
    }

    /// `-?[0-9]+(\.[0-9]{1,18})?` (canonical integer part) as a count of `unit`.
    fn parse_number(b: &[u8], unit: Unit) -> Result<Duration, Error> {
        let per = unit.per();
        let (neg, b) = match b.split_first() {
            Some((b'-', rest)) => (true, rest),
            _ => (false, b),
        };
        let n = b.iter().take_while(|c| c.is_ascii_digit()).count();
        if n == 0 || (n > 1 && b[0] == b'0') {
            return Err(Error::Syntax);
        }
        let (whole, rest) = b.split_at(n);
        let frac = match rest.split_first() {
            None => rest,
            Some((b'.', digits))
                if !digits.is_empty()
                    && digits.len() <= MAX_PRECISION as usize
                    && digits.iter().all(u8::is_ascii_digit) =>
            {
                digits
            }
            Some(_) => return Err(Error::Syntax),
        };
        // |ns| = whole * per + (frac * per / 10^len), where the last term is resolved by the
        // same rule as for instants: the digits name an interval per / 10^len ns wide, and
        // the result is the smallest whole nanosecond inside it, or the floor of its start
        // if it holds none. (The reference's formula, split so that nothing overflows silently.)
        let mut ns: u128 = 0;
        for c in whole {
            ns = ns
                .checked_mul(10)
                .and_then(|v| v.checked_add(u128::from(c - b'0')))
                .ok_or(Error::Range)?;
        }
        let f = frac
            .iter()
            .fold(0u128, |v, c| v * 10 + u128::from(c - b'0')); // < 10^18
        let pow = 10u128.pow(frac.len() as u32);
        let (floor, rem) = (f * per / pow, f * per % pow);
        let part = floor + u128::from(rem != 0 && pow - rem < per); // ceil(start) < start + width
        let ns = ns
            .checked_mul(per)
            .and_then(|v| v.checked_add(part))
            .ok_or(Error::Range)?;
        let ns = i128::try_from(ns).map_err(|_| Error::Range)?;
        Ok(Duration(if neg { -ns } else { ns }))
    }

    /// Writes the duration in decimal days (`0.062d`), decidays (`0.6dd`), centidays
    /// (`6.25cd`), millidays (`62.5md`) or microdays (`62500ud`) with `precision` fraction
    /// digits (0–18), truncated toward zero.
    pub fn format(self, unit: Unit, precision: u8) -> Result<Formatted, Error> {
        let mut out = self.number(unit, precision)?;
        out.push_str(unit.symbol());
        Ok(out)
    }

    /// The number `format` writes, without the unit symbol.
    fn number(self, unit: Unit, precision: u8) -> Result<Formatted, Error> {
        if precision > MAX_PRECISION {
            return Err(Error::Precision);
        }
        let per = unit.per();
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
        Ok(out)
    }

    /// The largest unit of which the duration holds at least one whole; microdays below
    /// that (SPEC §3b `auto`).
    pub const fn auto_unit(self) -> Unit {
        let a = self.0.unsigned_abs();
        let mut k = 0;
        while k < 5 {
            if a >= Unit::ALL[k].per() {
                return Unit::ALL[k];
            }
            k += 1;
        }
        Unit::Microdays
    }

    /// The duration in words (SPEC §3b): the number exactly as [`Duration::format`] writes
    /// it (truncated toward zero, `precision` decimals), a space, and the unit's name. The
    /// singular is used only when the number is exactly `1` or `-1`. `unit: None` is `auto`:
    /// the largest unit holding at least one whole.
    ///
    /// ```
    /// use earthmetrictime::{Duration, DurationStyle, Unit};
    /// let half_hour = Duration::from_nanos(1_800_000_000_000);
    /// assert_eq!(half_hour.words(None, DurationStyle::Short, 0)?, "2 centi");
    /// assert_eq!(half_hour.words(None, DurationStyle::Formal, 0)?, "2 centidays");
    /// assert_eq!(Duration::DECIDAY.words(None, DurationStyle::Formal, 0)?, "1 deciday");
    /// assert_eq!(Duration::from_nanos(43_200_000_000_000).words(Some(Unit::Days), DurationStyle::Short, 1)?, "0.5 days");
    /// # Ok::<(), earthmetrictime::Error>(())
    /// ```
    pub fn words(
        self,
        unit: Option<Unit>,
        style: DurationStyle,
        precision: u8,
    ) -> Result<Formatted, Error> {
        let unit = match unit {
            Some(u) => u,
            None => self.auto_unit(),
        };
        let mut out = self.number(unit, precision)?;
        let one = matches!(out.as_str(), "1" | "-1");
        let (singular, plural) = unit.names(style);
        out.push(b' ');
        out.push_str(if one { singular } else { plural });
        Ok(out)
    }

    /// Strictly reads a duration in words in either style ("2 centi", "1 deciday",
    /// "0.5 days"): exact spacing and lower case, the singular only with `1`/`-1` and the
    /// plural never with them. Returns the earliest duration of the interval, as
    /// [`Duration::parse`] does.
    ///
    /// ```
    /// use earthmetrictime::{Duration, Error};
    /// assert_eq!(Duration::parse_words("2 centi"), Ok(Duration::CENTIDAY * 2));
    /// assert_eq!(Duration::parse_words("1 days"), Err(Error::Syntax));
    /// ```
    pub fn parse_words(s: &str) -> Result<Duration, Error> {
        let (num, word) = s.split_once(' ').ok_or(Error::Syntax)?;
        let n = num.strip_prefix('-').unwrap_or(num);
        // The number: `-?[0-9]+(\.[0-9]{1,18})?`, checked in full by parse_number.
        if n.is_empty() || !n.as_bytes()[0].is_ascii_digit() {
            return Err(Error::Syntax);
        }
        let is_one = n == "1";
        for unit in Unit::ALL {
            for style in [DurationStyle::Short, DurationStyle::Formal] {
                let (singular, plural) = unit.names(style);
                let ok = if singular == plural {
                    word == singular
                } else if word == singular {
                    if !is_one {
                        return Err(Error::Syntax);
                    }
                    true
                } else if word == plural {
                    if is_one {
                        return Err(Error::Syntax);
                    }
                    true
                } else {
                    false
                };
                if ok {
                    return Duration::parse_number(num.as_bytes(), unit);
                }
            }
        }
        Err(Error::Syntax)
    }
}

impl core::str::FromStr for Duration {
    type Err = Error;
    fn from_str(s: &str) -> Result<Duration, Error> {
        Duration::parse(s)
    }
}

/// Decimal days, `{}` with 3 fraction digits, `{:.4}` with 4.
///
/// # Panics
///
/// A precision above 18 makes `fmt` return `fmt::Error`, which `format!` and `to_string`
/// turn into a panic. Use [`Duration::format`] to get an [`Error::Precision`] instead.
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
