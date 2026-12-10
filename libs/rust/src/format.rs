//! Written forms (SPEC section 3). Fractions are truncated, never rounded.

use crate::{Emt, Error, MAX_PRECISION, MJD_UNIX_EPOCH, NS};
use core::fmt;

/// One of the written forms of an instant.
///
/// Non-exhaustive: forms may be added in a minor release, so a `match` needs a `_` arm.
///
/// ```compile_fail
/// # use earthmetrictime::Form;
/// fn name(f: Form) -> &'static str {
///     match f {
///         Form::Stamp | Form::Date | Form::Restricted | Form::Url => "a",
///         Form::Short | Form::Time | Form::Clock | Form::Mjd => "b",
///     }
/// }
/// ```
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[non_exhaustive]
pub enum Form {
    /// `2026@346.53412` — the canonical date and time. Precision 0–18.
    Stamp,
    /// `2026@346` — a whole day. Precision is ignored.
    Date,
    /// `2026emt346.53412` — the only fallback where `@` is not allowed.
    Restricted,
    /// `2026%40346.53412` — inside a URL path or query.
    Url,
    /// `@346.534` — display only; never stored, exchanged or parsed.
    Short,
    /// `534emt`, `534.12emt` — the time of day alone. Precision 3–18.
    Time,
    /// `.534` — clock faces only. Precision 1–18.
    Clock,
    /// `mjd61384.53412` — the Modified Julian Date. Precision 0–18.
    Mjd,
}

/// A formatted value held inline (no allocation). It implements `Display`,
/// `AsRef<str>` and `Deref<Target = str>`, and compares equal to string slices.
#[derive(Clone, Copy)]
pub struct Formatted {
    buf: [u8; Formatted::CAP],
    len: u8,
}

impl Formatted {
    const CAP: usize = 64;

    pub(crate) const fn new() -> Self {
        Formatted {
            buf: [0; Self::CAP],
            len: 0,
        }
    }

    pub(crate) fn push(&mut self, c: u8) {
        self.buf[self.len as usize] = c;
        self.len += 1;
    }

    pub(crate) fn push_str(&mut self, s: &str) {
        for &c in s.as_bytes() {
            self.push(c);
        }
    }

    /// Appends `v` in decimal, zero-padded to at least `width` digits.
    pub(crate) fn push_uint(&mut self, mut v: u128, width: usize) {
        let mut tmp = [0u8; 40];
        let mut n = 0;
        loop {
            tmp[n] = b'0' + (v % 10) as u8;
            n += 1;
            v /= 10;
            if v == 0 {
                break;
            }
        }
        for _ in n..width {
            self.push(b'0');
        }
        while n > 0 {
            n -= 1;
            self.push(tmp[n]);
        }
    }

    /// Appends exactly `precision` digits of `ns / per`, truncated, and returns whether
    /// any of them is non-zero. Long division one digit at a time stays inside `i64`.
    pub(crate) fn push_frac(&mut self, mut ns: i64, per: i64, precision: u8) -> bool {
        let mut nonzero = false;
        for _ in 0..precision {
            ns *= 10;
            let digit = (ns / per) as u8;
            ns %= per;
            nonzero |= digit != 0;
            self.push(b'0' + digit);
        }
        nonzero
    }

    /// The text.
    pub fn as_str(&self) -> &str {
        // Only whole UTF-8 strings and ASCII bytes are ever pushed.
        core::str::from_utf8(&self.buf[..self.len as usize]).unwrap_or_default()
    }
}

impl fmt::Display for Formatted {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.pad(self.as_str())
    }
}

impl fmt::Debug for Formatted {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Debug::fmt(self.as_str(), f)
    }
}

impl AsRef<str> for Formatted {
    fn as_ref(&self) -> &str {
        self.as_str()
    }
}

impl core::ops::Deref for Formatted {
    type Target = str;
    fn deref(&self) -> &str {
        self.as_str()
    }
}

impl PartialEq<str> for Formatted {
    fn eq(&self, other: &str) -> bool {
        self.as_str() == other
    }
}

impl PartialEq<&str> for Formatted {
    fn eq(&self, other: &&str) -> bool {
        self.as_str() == *other
    }
}

impl PartialEq for Formatted {
    fn eq(&self, other: &Formatted) -> bool {
        self.as_str() == other.as_str()
    }
}

impl Eq for Formatted {}

impl Emt {
    fn write_stamp(self, out: &mut Formatted, sep: &str, precision: u8, with_year: bool) {
        let f = self.fields();
        if with_year {
            if f.week_year < 0 {
                out.push(b'-');
            }
            out.push_uint(f.week_year.unsigned_abs() as u128, 4);
        }
        out.push_str(sep);
        out.push_uint(f.day as u128, 3);
        if precision > 0 {
            out.push(b'.');
            out.push_frac(f.ns_of_day as i64, NS, precision);
        }
    }

    fn write_mjd(self, out: &mut Formatted, precision: u8) {
        // The MJD is a real number truncated toward minus infinity: with M the whole MJD
        // day and F the truncated fraction digits, the value is M + 0.F. For negative M
        // that is written -(|M| - 0.F), which needs a borrow whenever F is not zero.
        let (unix_day, ns) = self.split();
        let m = unix_day + MJD_UNIX_EPOCH;
        let mut frac = Formatted::new();
        let nonzero = frac.push_frac(ns, NS, precision);
        out.push_str("mjd");
        let mut whole = m.unsigned_abs();
        if m < 0 {
            out.push(b'-');
            if nonzero {
                whole -= 1;
                // frac = 10^precision - frac, digit by digit (ten's complement).
                let digits = &mut frac.buf[..precision as usize];
                let mut k = digits.len() - 1;
                while digits[k] == b'0' {
                    k -= 1;
                }
                digits[k] = b'0' + (10 - (digits[k] - b'0'));
                for d in &mut digits[..k] {
                    *d = b'0' + (9 - (*d - b'0'));
                }
            }
        }
        out.push_uint(whole as u128, 1);
        if precision > 0 {
            out.push(b'.');
            out.push_str(frac.as_str());
        }
    }

    /// Formats the instant in any form. `precision` is the number of fraction digits:
    /// 0–18 for stamp, restricted, URL, short and MJD forms; 3–18 for [`Form::Time`];
    /// 1–18 for [`Form::Clock`]; ignored for [`Form::Date`]. Fractions are truncated.
    pub fn format(self, form: Form, precision: u8) -> Result<Formatted, Error> {
        let (min, precision) = match form {
            Form::Time => (3, precision),
            Form::Clock => (1, precision),
            Form::Date => (0, 0),
            _ => (0, precision),
        };
        if precision < min || precision > MAX_PRECISION {
            return Err(Error::Precision);
        }
        let mut out = Formatted::new();
        match form {
            Form::Stamp | Form::Date => self.write_stamp(&mut out, "@", precision, true),
            Form::Restricted => self.write_stamp(&mut out, "emt", precision, true),
            Form::Url => self.write_stamp(&mut out, "%40", precision, true),
            Form::Short => self.write_stamp(&mut out, "@", precision, false),
            Form::Time => {
                let mut all = Formatted::new();
                all.push_frac(self.split().1, NS, precision);
                let (millidays, rest) = all.as_str().split_at(3);
                out.push_str(millidays);
                if !rest.is_empty() {
                    out.push(b'.');
                    out.push_str(rest);
                }
                out.push_str("emt");
            }
            Form::Clock => {
                out.push(b'.');
                out.push_frac(self.split().1, NS, precision);
            }
            Form::Mjd => self.write_mjd(&mut out, precision),
        }
        Ok(out)
    }

    fn must(self, form: Form, precision: u8) -> Formatted {
        match self.format(form, precision) {
            Ok(s) => s,
            Err(_) => panic!("precision {precision} is not valid for {form:?}"),
        }
    }

    /// The canonical stamp: `2026@346.53412` for precision 5; precision 0 gives the date.
    ///
    /// This and the other shorthand formatters panic if `precision` is out of range for
    /// the form (above 18, or below the form's minimum); use [`Emt::format`] for a `Result`.
    pub fn stamp(self, precision: u8) -> Formatted {
        self.must(Form::Stamp, precision)
    }

    /// The whole-day form, `2026@346`.
    pub fn date(self) -> Formatted {
        self.must(Form::Date, 0)
    }

    /// `2026emt346.53412`: the only fallback where `@` is not allowed.
    pub fn restricted(self, precision: u8) -> Formatted {
        self.must(Form::Restricted, precision)
    }

    /// `2026%40346.53412`, for a URL path or query. Never place a stamp directly after
    /// `//`: `http://2026@046.534/` is user 2026 at host 38.0.2.22.
    pub fn url(self, precision: u8) -> Formatted {
        self.must(Form::Url, precision)
    }

    /// `@346.534`: **display only** (the year is implied). Never stored or parsed.
    pub fn short(self, precision: u8) -> Formatted {
        self.must(Form::Short, precision)
    }

    /// The time alone: `534emt` for precision 3, `534.12emt` for precision 5.
    pub fn time_of_day(self, precision: u8) -> Formatted {
        self.must(Form::Time, precision)
    }

    /// `.534`: clock faces only.
    pub fn clock(self, precision: u8) -> Formatted {
        self.must(Form::Clock, precision)
    }

    /// The labelled Modified Julian Date, `mjd61384.53412`, truncated toward minus infinity.
    pub fn mjd(self, precision: u8) -> Formatted {
        self.must(Form::Mjd, precision)
    }
}

const ONES: [&str; 20] = [
    "zero",
    "one",
    "two",
    "three",
    "four",
    "five",
    "six",
    "seven",
    "eight",
    "nine",
    "ten",
    "eleven",
    "twelve",
    "thirteen",
    "fourteen",
    "fifteen",
    "sixteen",
    "seventeen",
    "eighteen",
    "nineteen",
];
const TENS: [&str; 10] = [
    "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety",
];

/// The spoken English form of a three-digit time, 0–999 millidays: 534 is
/// `five thirty-four E M T`. The first digit is said as a word, then the last two digits
/// as a number; a final `00` is "hundred", `0n` is "oh n", and the suffix is always said.
/// [`Error::Range`] outside 0–999.
///
/// ```
/// use earthmetrictime::spoken;
/// assert_eq!(spoken(534)?.as_str(), "five thirty-four E M T");
/// assert_eq!(spoken(505)?.as_str(), "five oh five E M T");
/// assert_eq!(spoken(41)?.as_str(), "zero forty-one E M T");
/// # Ok::<(), earthmetrictime::Error>(())
/// ```
pub fn spoken(millidays: u16) -> Result<Formatted, Error> {
    if millidays > 999 {
        return Err(Error::Range);
    }
    let (h, r) = ((millidays / 100) as usize, (millidays % 100) as usize);
    let mut out = Formatted::new();
    out.push_str(ONES[h]);
    out.push(b' ');
    if r == 0 {
        out.push_str("hundred");
    } else if r < 10 {
        out.push_str("oh ");
        out.push_str(ONES[r]);
    } else if r < 20 {
        out.push_str(ONES[r]);
    } else {
        out.push_str(TENS[r / 10]);
        if r % 10 != 0 {
            out.push(b'-');
            out.push_str(ONES[r % 10]);
        }
    }
    out.push_str(" E M T");
    Ok(out)
}

impl Emt {
    /// The thousandths of the day elapsed, 0–999, truncated: the three digits of the
    /// time alone.
    pub const fn millidays(self) -> u16 {
        (self.split().1 / (NS / 1_000)) as u16
    }

    /// The spoken English form of the time of day, e.g. `five thirty-four E M T`.
    pub fn spoken(self) -> Formatted {
        match spoken(self.millidays()) {
            Ok(s) => s,
            Err(_) => Formatted::new(), // unreachable: millidays() is always 0..=999
        }
    }
}

/// The stamp. `{}` gives 5 fraction digits; `{:.3}` gives 3; `{:.0}` the date alone.
/// Width and fill are honoured.
///
/// # Panics
///
/// A precision above 18 makes `fmt` return `fmt::Error`, which `format!` and `to_string`
/// turn into a panic. Use [`Emt::format`] to get an [`Error::Precision`] instead.
impl fmt::Display for Emt {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let precision = u8::try_from(f.precision().unwrap_or(5)).map_err(|_| fmt::Error)?;
        let s = self
            .format(Form::Stamp, precision)
            .map_err(|_| fmt::Error)?;
        pad_without_truncating(f, s.as_str())
    }
}

/// `Formatter::pad` would treat the precision as a maximum string length; here the
/// precision means fraction digits, so apply width, fill and alignment by hand.
pub(crate) fn pad_without_truncating(f: &mut fmt::Formatter<'_>, s: &str) -> fmt::Result {
    use fmt::Write;
    let missing = f.width().unwrap_or(0).saturating_sub(s.len());
    let (before, after) = match f.align() {
        Some(fmt::Alignment::Right) => (missing, 0),
        Some(fmt::Alignment::Center) => (missing / 2, missing - missing / 2),
        _ => (0, missing),
    };
    let fill = f.fill();
    for _ in 0..before {
        f.write_char(fill)?;
    }
    f.write_str(s)?;
    for _ in 0..after {
        f.write_char(fill)?;
    }
    Ok(())
}
