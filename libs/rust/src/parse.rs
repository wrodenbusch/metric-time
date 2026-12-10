//! Strict parsing (SPEC section 3).

use crate::{Emt, Error, MAX_PRECISION, MJD_UNIX_EPOCH, NANOS_PER_DAY};

/// Length of the run of ASCII digits at the start of `s`.
fn digit_run(s: &[u8]) -> usize {
    s.iter().take_while(|c| c.is_ascii_digit()).count()
}

/// Up to 18 ASCII digits as an integer.
fn small_int(digits: &[u8]) -> u64 {
    digits.iter().fold(0, |v, c| v * 10 + u64::from(c - b'0'))
}

fn all_zero(s: &[u8]) -> bool {
    s.iter().all(|&c| c == b'0')
}

/// 0–18 fraction digits of a day: the interval they name starts at `floor + rem / pow`
/// nanoseconds and is `NANOS_PER_DAY / pow` nanoseconds wide.
fn frac_parts(digits: &[u8]) -> (u64, u128, u128) {
    let scaled = u128::from(small_int(digits)) * u128::from(NANOS_PER_DAY); // < 8.64e31
    let pow = 10u128.pow(digits.len() as u32);
    ((scaled / pow) as u64, scaled % pow, pow)
}

/// The earliest whole nanosecond inside the interval the digits name,
/// `[D, D+1) × 10^-len` day; if the interval is narrower than a nanosecond and contains
/// none, the floor of its start (SPEC section 3).
fn frac_to_ns(digits: &[u8]) -> u64 {
    let (floor, rem, pow) = frac_parts(digits);
    // ceil(start) < start + width
    floor + u64::from(rem != 0 && pow - rem < u128::from(NANOS_PER_DAY))
}

/// The same rule for a negative day count `-(n + 0.D)`, whose interval starts at
/// `-(n + D × 10^-len)` days and runs toward zero: how many nanoseconds to go back from
/// `-n` days.
fn frac_to_ns_negative(digits: &[u8]) -> u64 {
    let (floor, rem, _) = frac_parts(digits);
    // The ceiling of the (negative) start lies inside the interval when rem < width * pow.
    floor + u64::from(rem >= u128::from(NANOS_PER_DAY))
}

/// The rest of a string that must be empty or `.` followed by 1 to `max` digits.
fn optional_fraction(s: &[u8], max: usize) -> Result<&[u8], Error> {
    match s.split_first() {
        None => Ok(s),
        Some((b'.', digits)) => {
            let n = digit_run(digits);
            if n == 0 || n != digits.len() || n > max {
                return Err(Error::Syntax);
            }
            Ok(digits)
        }
        Some(_) => Err(Error::Syntax),
    }
}

/// `url` additionally allows `%40` in place of the `@`. (The reference replaces the first
/// `%40` with `@` and parses the result; a `%40` anywhere else cannot yield a valid
/// string, so accepting it only as the separator is the same thing.)
fn parse_stamp(s: &[u8], url: bool) -> Result<Emt, Error> {
    let (neg, s) = match s.split_first() {
        Some((b'-', rest)) => (true, rest),
        _ => (false, s),
    };
    let n = digit_run(s);
    if n < 4 {
        return Err(Error::Syntax);
    }
    let (year, s) = s.split_at(n);
    let s = if let Some(rest) = s.strip_prefix(b"@") {
        rest
    } else if let (true, Some(rest)) = (url, s.strip_prefix(b"%40")) {
        rest
    } else if let Some(rest) = s.strip_prefix(b"emt") {
        rest
    } else {
        return Err(Error::Syntax);
    };
    if digit_run(s) < 3 {
        return Err(Error::Syntax);
    }
    let (day, s) = s.split_at(3);
    let frac = optional_fraction(s, MAX_PRECISION as usize)?;
    if (n > 4 && year[0] == b'0') || (neg && all_zero(year)) {
        return Err(Error::Syntax); // non-canonical year
    }
    if n > 9 {
        return Err(Error::Range);
    }
    let y = small_int(year) as i32; // at most 999_999_999
    Emt::from_week_year_day(
        if neg { -y } else { y },
        small_int(day) as u16,
        frac_to_ns(frac),
    )
}

fn parse_mjd(s: &[u8]) -> Result<Emt, Error> {
    let s = match s.strip_prefix(b"MJD ") {
        Some(rest) => rest,
        None => &s[3..],
    };
    let (neg, s) = match s.split_first() {
        Some((b'-', rest)) => (true, rest),
        _ => (false, s),
    };
    let n = digit_run(s);
    if n == 0 {
        return Err(Error::Syntax);
    }
    let (whole, s) = s.split_at(n);
    let frac = optional_fraction(s, MAX_PRECISION as usize)?;
    if n > 1 && whole[0] == b'0' {
        return Err(Error::Syntax);
    }
    if neg && all_zero(whole) && all_zero(frac) {
        return Err(Error::Syntax); // negative zero
    }
    if n > 15 {
        return Err(Error::Range);
    }
    let m = small_int(whole) as i64;
    if !neg {
        return Emt::from_unix_day(m - MJD_UNIX_EPOCH, frac_to_ns(frac));
    }
    let mut ns = frac_to_ns_negative(frac);
    let mut day = -m - MJD_UNIX_EPOCH;
    if ns > 0 {
        day -= 1;
        ns = NANOS_PER_DAY - ns;
    }
    Emt::from_unix_day(day, ns)
}

impl Emt {
    /// Parses a stamp (`2026@346.534`), a date (`2026@346`), the restricted form
    /// (`2026emt346.534`) or a labelled day count (`mjd61384.534`, `MJD 61384.534`) and
    /// returns the **earliest nanosecond inside the interval it names** (for up to 11
    /// fraction digits that is exactly the interval's start). Consequently
    /// `Emt::parse(&t.stamp(p)) == Ok(t)` for `p >= 14`, and a parsed string formats back
    /// to itself.
    ///
    /// Parsing is strict: the whole string must match, with no surrounding white space,
    /// no sign on non-negative years, ASCII digits only, and the day must exist in that
    /// week-year. The short form (`@346.534`), the clock form (`.534`), a time alone
    /// (`534emt`) and the URL form (see [`Emt::parse_url`]) are rejected.
    ///
    /// ```
    /// use earthmetrictime::{Emt, Error};
    /// assert_eq!(Emt::parse("2026@346.534")?.unix_nanos(), 1_796_906_937_600_000_000);
    /// assert_eq!(Emt::parse("mjd61384.534")?, Emt::parse("2026emt346.534")?);
    /// assert_eq!(Emt::parse("2025@364"), Err(Error::Range));   // 2025 is a short year
    /// assert_eq!(Emt::parse("@346.534"), Err(Error::Syntax));
    /// # Ok::<(), Error>(())
    /// ```
    pub fn parse(s: &str) -> Result<Emt, Error> {
        let b = s.as_bytes();
        if b.starts_with(b"mjd") || b.starts_with(b"MJD") {
            parse_mjd(b)
        } else {
            parse_stamp(b, false)
        }
    }

    /// [`Emt::parse`] that also accepts the URL spelling `2026%40346.534`.
    pub fn parse_url(s: &str) -> Result<Emt, Error> {
        let b = s.as_bytes();
        if b.starts_with(b"mjd") || b.starts_with(b"MJD") {
            parse_mjd(b)
        } else {
            parse_stamp(b, true)
        }
    }
}

impl core::str::FromStr for Emt {
    type Err = Error;
    fn from_str(s: &str) -> Result<Emt, Error> {
        Emt::parse(s)
    }
}

/// Parses a time alone (`534emt`, `534.12emt`, or the prose form `534 EMT`) into
/// nanoseconds since the start of the day (the earliest nanosecond inside the named
/// interval). A time alone is not an instant.
///
/// ```
/// use earthmetrictime::parse_time_of_day;
/// assert_eq!(parse_time_of_day("534emt"), Ok(46_137_600_000_000));
/// assert!(parse_time_of_day("534").is_err()); // a bare number is never a time
/// ```
pub fn parse_time_of_day(s: &str) -> Result<u64, Error> {
    let b = s.as_bytes();
    let b = b
        .strip_suffix(b" EMT")
        .or_else(|| b.strip_suffix(b"emt"))
        .ok_or(Error::Syntax)?;
    if digit_run(b) < 3 {
        return Err(Error::Syntax);
    }
    let (millidays, rest) = b.split_at(3);
    let decimals = optional_fraction(rest, MAX_PRECISION as usize - 3)?;
    let mut digits = [0u8; MAX_PRECISION as usize];
    digits[..3].copy_from_slice(millidays);
    digits[3..3 + decimals.len()].copy_from_slice(decimals);
    Ok(frac_to_ns(&digits[..3 + decimals.len()]))
}

/// Whether `s` is a valid stamp or date in the `@` form (`2026@346.534`).
///
/// A stamp has the shape of an e-mail address and of `user@host`, and e-mail validators
/// accept it. Check this first wherever text is classified as an address, a host or a
/// mention, and never auto-link a stamp (SPEC section 4).
///
/// ```
/// use earthmetrictime::is_stamp;
/// assert!(is_stamp("2026@046.534"));
/// assert!(!is_stamp("2026@example.com"));
/// ```
pub fn is_stamp(s: &str) -> bool {
    s.contains('@') && parse_stamp(s.as_bytes(), false).is_ok()
}
