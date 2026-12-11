//! Weeks, quarters and dates in words (SPEC section 3a), and quarterly recurrences.
//!
//! Days count from 0 because a day number is a measurement. Weeks, weekdays and quarters
//! are labels, and labels count from 1: [`Labels`] carries the 1-based display values
//! next to the 0-based arithmetic fields of [`Fields`](crate::Fields).

use crate::format::Formatted;
use crate::{week_year_ok, year_length_raw, Emt, Error, Fields};

/// English weekday names, Monday first: `WEEKDAY_NAMES[iso_weekday - 1]`.
pub const WEEKDAY_NAMES: [&str; 7] = [
    "Monday",
    "Tuesday",
    "Wednesday",
    "Thursday",
    "Friday",
    "Saturday",
    "Sunday",
];

/// Casual names of the quarters, Q1 first (northern hemisphere; SPEC §3a). Reading also
/// accepts "Autumn" for Q4.
pub const SEASON_NAMES: [&str; 4] = ["Winter", "Spring", "Summer", "Fall"];

/// The 1-based display labels of a day (SPEC §3a). Returned by [`labels`],
/// [`Emt::labels`] and [`Fields::labels`].
///
/// ```
/// use earthmetrictime::Emt;
/// let l = "2026@346.534".parse::<Emt>()?.labels();
/// assert_eq!((l.iso_week, l.iso_weekday, l.weekday_name), (50, 4, "Thursday"));
/// assert_eq!((l.quarter_number, l.week_of_quarter), (Some(4), Some(11)));
/// # Ok::<(), earthmetrictime::Error>(())
/// ```
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[non_exhaustive]
pub struct Labels {
    /// The week of the week-year, 1–53. Equal to the ISO 8601 week number.
    pub iso_week: u8,
    /// The day of the week, 1 = Monday … 7 = Sunday.
    pub iso_weekday: u8,
    /// The quarter, 1–4; `None` in the leap week, which belongs to no quarter.
    pub quarter_number: Option<u8>,
    /// The week of the quarter, 1–13; `None` in the leap week.
    pub week_of_quarter: Option<u8>,
    /// The English weekday name, e.g. `"Thursday"`.
    pub weekday_name: &'static str,
    /// Whether the day is in the leap week (days 364–370).
    pub leap_week: bool,
    /// The four-week moon, 1–13; `None` in the leap week (SPEC §3a, draft 7).
    pub moon: Option<u8>,
    /// The day of the moon, 1–28; `None` in the leap week.
    pub day_of_moon: Option<u8>,
}

const fn labels_raw(day: u16) -> Labels {
    let leap = day >= 364;
    Labels {
        iso_week: (day / 7 + 1) as u8,
        iso_weekday: (day % 7 + 1) as u8,
        quarter_number: if leap {
            None
        } else {
            Some((day / 91 + 1) as u8)
        },
        week_of_quarter: if leap {
            None
        } else {
            Some((day % 91 / 7 + 1) as u8)
        },
        weekday_name: WEEKDAY_NAMES[(day % 7) as usize],
        leap_week: leap,
        moon: if leap {
            None
        } else {
            Some((day / 28 + 1) as u8)
        },
        day_of_moon: if leap {
            None
        } else {
            Some((day % 28 + 1) as u8)
        },
    }
}

const fn day_ok(week_year: i32, day: u16) -> bool {
    week_year_ok(week_year as i64) && (day as i64) < year_length_raw(week_year as i64)
}

/// The 1-based display labels of day `day` (counting from 0) of a week-year, or
/// [`Error::Range`] if that day does not exist.
pub const fn labels(week_year: i32, day: u16) -> Result<Labels, Error> {
    if !day_ok(week_year, day) {
        return Err(Error::Range);
    }
    Ok(labels_raw(day))
}

impl Fields {
    /// The 1-based display labels of this day.
    pub const fn labels(&self) -> Labels {
        labels_raw(self.day)
    }
}

/// Which written-out form [`words`] produces (SPEC §3a). Examples are for `2026@346`.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[non_exhaustive]
pub enum WordStyle {
    /// `2026 day 346`.
    Day,
    /// `the 11th Thursday of Q4 2026`; in the leap week `leap Thursday 2026`.
    Quarter,
    /// `the 11th Thursday of Fall 2026` (casual use only); in the leap week `leap Thursday 2026`.
    Season,
    /// `the 50th Thursday of 2026`; the ordinal is the ISO week.
    Year,
    /// `Thursday of week 50, 2026`.
    Week,
    /// The display line `Thursday · week 50 · Q4`, or `Thursday · leap week`.
    Display,
    /// `moon 13, day 11, 2026`; in the leap week `leap Thursday 2026`.
    Moon,
}

/// The ordinal of a positive number: `1st`, `2nd`, `3rd`, `4th`, `11th`, `21st`, `112th`.
pub fn ordinal(n: u32) -> Formatted {
    let mut out = Formatted::new();
    push_ordinal(&mut out, n);
    out
}

const fn suffix(n: u32) -> &'static str {
    if n % 100 >= 10 && n % 100 <= 20 {
        return "th";
    }
    match n % 10 {
        1 => "st",
        2 => "nd",
        3 => "rd",
        _ => "th",
    }
}

fn push_ordinal(out: &mut Formatted, n: u32) {
    out.push_uint(n as u128, 1);
    out.push_str(suffix(n));
}

fn push_year(out: &mut Formatted, week_year: i32) {
    if week_year < 0 {
        out.push(b'-');
    }
    out.push_uint(week_year.unsigned_abs() as u128, 4);
}

/// Writes day `day` (counting from 0) of a week-year in words, with exactly the
/// reference's English wording. [`Error::Range`] if that day does not exist.
///
/// ```
/// use earthmetrictime::{words, WordStyle};
/// assert_eq!(words(2026, 346, WordStyle::Quarter)?, "the 11th Thursday of Q4 2026");
/// assert_eq!(words(2026, 346, WordStyle::Display)?, "Thursday · week 50 · Q4");
/// assert_eq!(words(2026, 367, WordStyle::Quarter)?, "leap Thursday 2026");
/// # Ok::<(), earthmetrictime::Error>(())
/// ```
pub fn words(week_year: i32, day: u16, style: WordStyle) -> Result<Formatted, Error> {
    let l = labels(week_year, day)?;
    let wd = l.weekday_name;
    let mut out = Formatted::new();
    match (style, l.quarter_number, l.week_of_quarter) {
        (WordStyle::Day, _, _) => {
            push_year(&mut out, week_year);
            out.push_str(" day ");
            out.push_uint(day as u128, 3);
        }
        (WordStyle::Display, Some(q), _) => {
            out.push_str(wd);
            out.push_str(" · week ");
            out.push_uint(l.iso_week as u128, 1);
            out.push_str(" · Q");
            out.push_uint(q as u128, 1);
        }
        (WordStyle::Display, None, _) => {
            out.push_str(wd);
            out.push_str(" · leap week");
        }
        (WordStyle::Quarter | WordStyle::Season, Some(q), Some(w)) => {
            out.push_str("the ");
            push_ordinal(&mut out, w as u32);
            out.push(b' ');
            out.push_str(wd);
            out.push_str(" of ");
            if style == WordStyle::Quarter {
                out.push(b'Q');
                out.push_uint(q as u128, 1);
            } else {
                out.push_str(SEASON_NAMES[q as usize - 1]);
            }
            out.push(b' ');
            push_year(&mut out, week_year);
        }
        (WordStyle::Moon, Some(_), _) => {
            out.push_str("moon ");
            out.push_uint(l.moon.unwrap_or(0) as u128, 1);
            out.push_str(", day ");
            out.push_uint(l.day_of_moon.unwrap_or(0) as u128, 1);
            out.push_str(", ");
            push_year(&mut out, week_year);
        }
        (WordStyle::Quarter | WordStyle::Season | WordStyle::Moon, _, _) => {
            out.push_str("leap ");
            out.push_str(wd);
            out.push(b' ');
            push_year(&mut out, week_year);
        }
        (WordStyle::Year, _, _) => {
            out.push_str("the ");
            push_ordinal(&mut out, l.iso_week as u32);
            out.push(b' ');
            out.push_str(wd);
            out.push_str(" of ");
            push_year(&mut out, week_year);
        }
        (WordStyle::Week, _, _) => {
            out.push_str(wd);
            out.push_str(" of week ");
            out.push_uint(l.iso_week as u128, 1);
            out.push_str(", ");
            push_year(&mut out, week_year);
        }
    }
    Ok(out)
}

// ---------- strict reading ----------

struct Cursor<'a> {
    s: &'a [u8],
}

impl<'a> Cursor<'a> {
    fn lit(&mut self, p: &str) -> Result<(), Error> {
        match self.s.strip_prefix(p.as_bytes()) {
            Some(rest) => {
                self.s = rest;
                Ok(())
            }
            None => Err(Error::Syntax),
        }
    }

    /// One of `names`, case-sensitively; returns its index.
    fn one_of(&mut self, names: &[&str]) -> Result<usize, Error> {
        for (i, n) in names.iter().enumerate() {
            if self.lit(n).is_ok() {
                return Ok(i);
            }
        }
        Err(Error::Syntax)
    }

    /// `[1-9][0-9]?`, which must not be followed by another digit.
    fn small(&mut self) -> Result<u32, Error> {
        let (n, len) = match self.s {
            [a @ b'1'..=b'9', b @ b'0'..=b'9', ..] => (((a - b'0') * 10 + (b - b'0')) as u32, 2),
            [a @ b'1'..=b'9', ..] => ((a - b'0') as u32, 1),
            _ => return Err(Error::Syntax),
        };
        self.s = &self.s[len..];
        match self.s.first() {
            Some(b'0'..=b'9') => Err(Error::Syntax),
            _ => Ok(n),
        }
    }

    /// An ordinal with the correct suffix for its number: `11th`, never `11st`.
    fn ordinal(&mut self) -> Result<u32, Error> {
        let n = self.small()?;
        let suf = self.one_of(&["st", "nd", "rd", "th"])?;
        if ["st", "nd", "rd", "th"][suf] != suffix(n) {
            return Err(Error::Syntax);
        }
        Ok(n)
    }

    fn weekday(&mut self) -> Result<u16, Error> {
        self.one_of(&WEEKDAY_NAMES).map(|i| i as u16)
    }

    /// `-?[0-9]{4,}` running to the end of the input, in canonical form (no `-0000`, no
    /// leading zero beyond four digits).
    fn year_to_end(&mut self) -> Result<i32, Error> {
        let (neg, digits) = match self.s {
            [b'-', rest @ ..] => (true, rest),
            rest => (false, rest),
        };
        if digits.len() < 4 || !digits.iter().all(u8::is_ascii_digit) {
            return Err(Error::Syntax);
        }
        let all_zero = digits.iter().all(|&c| c == b'0');
        if (neg && all_zero) || (digits.len() > 4 && digits[0] == b'0') {
            return Err(Error::Syntax);
        }
        self.s = &[];
        if digits.len() > 9 {
            return Err(Error::Range);
        }
        let v = digits
            .iter()
            .fold(0i32, |acc, &c| acc * 10 + (c - b'0') as i32);
        Ok(if neg { -v } else { v })
    }
}

/// Reads a date in words written in exactly one of the forms [`words`] produces (styles
/// `Day`, `Quarter`, `Season`, `Year`, `Week`, `Moon` and the leap-week form), returning
/// `(week_year, day)`. Strict: exact casing and spacing, the correct ordinal suffix, a
/// canonical year. "Autumn" is accepted as well as "Fall".
///
/// [`Error::Syntax`] if the text is not one of those forms; [`Error::Range`] if it names
/// a day that does not exist (a 14th week of a quarter, a leap week in a short year) or a
/// week-year outside the supported range.
///
/// ```
/// use earthmetrictime::{parse_words, Error};
/// assert_eq!(parse_words("the 11th Thursday of Q4 2026"), Ok((2026, 346)));
/// assert_eq!(parse_words("the 1st Thursday of Spring 2026"), Ok((2026, 94)));
/// assert_eq!(parse_words("moon 4, day 11, 2026"), Ok((2026, 94)));
/// assert_eq!(parse_words("the 11st Thursday of Q4 2026"), Err(Error::Syntax));
/// assert_eq!(parse_words("leap Thursday 2025"), Err(Error::Range)); // 2025 is short
/// ```
pub fn parse_words(s: &str) -> Result<(i32, u16), Error> {
    let mut c = Cursor { s: s.as_bytes() };
    let (week_year, day): (i32, u32) = if c.lit("the ").is_ok() {
        let n = c.ordinal()?;
        c.lit(" ")?;
        let wd = c.weekday()? as u32;
        c.lit(" of ")?;
        let quarter = if c.lit("Q").is_ok() {
            let q = c.small()?;
            if !(1..=4).contains(&q) {
                return Err(Error::Syntax);
            }
            c.lit(" ")?;
            Some(q - 1)
        } else if let Ok(i) = c.one_of(&["Winter", "Spring", "Summer", "Fall", "Autumn"]) {
            c.lit(" ")?;
            Some(if i == 4 { 3 } else { i as u32 })
        } else {
            None
        };
        let y = c.year_to_end()?;
        match quarter {
            Some(_) if n > 13 => return Err(Error::Range), // a quarter has 13 weeks
            Some(q) => (y, q * 91 + (n - 1) * 7 + wd),
            None => (y, (n - 1) * 7 + wd),
        }
    } else if c.lit("moon ").is_ok() {
        let moon = c.small()?;
        c.lit(", day ")?;
        let dm = c.small()?;
        c.lit(", ")?;
        let y = c.year_to_end()?;
        if !(1..=13).contains(&moon) || !(1..=28).contains(&dm) {
            return Err(Error::Range); // a year has 13 moons of 28 days
        }
        (y, (moon - 1) * 28 + dm - 1)
    } else if c.lit("leap ").is_ok() {
        let wd = c.weekday()? as u32;
        c.lit(" ")?;
        (c.year_to_end()?, 364 + wd)
    } else if let Ok(wd) = c.weekday() {
        c.lit(" of week ")?;
        let w = c.small()?;
        c.lit(", ")?;
        (c.year_to_end()?, (w - 1) * 7 + wd as u32)
    } else {
        // `-?[0-9]{4,} day [0-9]{3}`: the year is everything before " day ".
        let at = s.find(" day ").ok_or(Error::Syntax)?;
        let digits = &s.as_bytes()[at + 5..];
        if digits.len() != 3 || !digits.iter().all(u8::is_ascii_digit) {
            return Err(Error::Syntax);
        }
        let mut yc = Cursor {
            s: &s.as_bytes()[..at],
        };
        let y = yc.year_to_end()?;
        c.s = &[];
        let d = digits
            .iter()
            .fold(0u32, |acc, &c| acc * 10 + (c - b'0') as u32);
        (y, d)
    };
    if !c.s.is_empty() {
        return Err(Error::Syntax);
    }
    if day > u16::MAX as u32 || !day_ok(week_year, day as u16) {
        return Err(Error::Range);
    }
    Ok((week_year, day as u16))
}

// ---------- recurrences ----------

/// The day number (counting from 0) of the `n`th given weekday of a quarter: `n` is
/// 1–13, or −1…−13 counting from the end; `quarter_number` is 1–4 and `iso_weekday` 1–7
/// (1 = Monday). Every quarter has exactly 13 weeks, so the answer depends only on the
/// arguments, not on the year; `week_year` is checked for range only.
///
/// ```
/// use earthmetrictime::nth_weekday_of_quarter;
/// // "every third Monday of the quarter": days 014, 105, 196, 287 in every year
/// assert_eq!(nth_weekday_of_quarter(2026, 2, 3, 1), Ok(105));
/// assert_eq!(nth_weekday_of_quarter(2026, 4, -1, 5), Ok(361)); // the last Friday of Q4
/// ```
pub const fn nth_weekday_of_quarter(
    week_year: i32,
    quarter_number: u8,
    n: i8,
    iso_weekday: u8,
) -> Result<u16, Error> {
    if !week_year_ok(week_year as i64)
        || quarter_number < 1
        || quarter_number > 4
        || iso_weekday < 1
        || iso_weekday > 7
        || n == 0
        || n < -13
        || n > 13
    {
        return Err(Error::Range);
    }
    let week = (if n > 0 { n - 1 } else { 13 + n }) as u16;
    Ok((quarter_number as u16 - 1) * 91 + week * 7 + iso_weekday as u16 - 1)
}

/// The day number of the `n`th given weekday of a week-year: `n` is 1–52 (1–53 in a
/// long year) or negative counting from the end; `iso_weekday` is 1–7. The `n`th
/// weekday is in ISO week `n`.
///
/// ```
/// use earthmetrictime::nth_weekday_of_year;
/// assert_eq!(nth_weekday_of_year(2026, 50, 4), Ok(346)); // the 50th Thursday of 2026
/// assert_eq!(nth_weekday_of_year(2026, -1, 1), Ok(364)); // 2026 is long: Monday of week 53
/// assert!(nth_weekday_of_year(2025, 53, 1).is_err());    // 2025 is short
/// ```
pub const fn nth_weekday_of_year(week_year: i32, n: i8, iso_weekday: u8) -> Result<u16, Error> {
    if !week_year_ok(week_year as i64) {
        return Err(Error::Range);
    }
    let weeks = (year_length_raw(week_year as i64) / 7) as i16;
    let n = n as i16;
    if iso_weekday < 1 || iso_weekday > 7 || n == 0 || n < -weeks || n > weeks {
        return Err(Error::Range);
    }
    let week = (if n > 0 { n - 1 } else { weeks + n }) as u16;
    Ok(week * 7 + iso_weekday as u16 - 1)
}

impl Emt {
    /// The 1-based display labels of this instant's day (SPEC §3a).
    pub const fn labels(self) -> Labels {
        labels_raw(self.fields().day)
    }

    /// This instant's day in words; see [`words`].
    ///
    /// ```
    /// use earthmetrictime::{Emt, WordStyle};
    /// let t: Emt = "2026@346.534".parse()?;
    /// assert_eq!(t.words(WordStyle::Week), "Thursday of week 50, 2026");
    /// assert_eq!(t.words(WordStyle::Season), "the 11th Thursday of Fall 2026");
    /// # Ok::<(), earthmetrictime::Error>(())
    /// ```
    pub fn words(self, style: WordStyle) -> Formatted {
        let f = self.fields();
        // Cannot fail: every Emt's day exists in its week-year.
        words(f.week_year, f.day, style).unwrap_or_else(|_| Formatted::new())
    }

    /// The start (00:00 UTC) of the next `n`th-given-weekday-of-the-quarter strictly
    /// after this instant; `n` and `iso_weekday` as in [`nth_weekday_of_quarter`].
    /// [`Error::Range`] for invalid arguments or past [`Emt::MAX`].
    ///
    /// ```
    /// use earthmetrictime::Emt;
    /// let t: Emt = "2026@346.534".parse()?;
    /// // the next third Monday of a quarter
    /// assert_eq!(t.next_quarterly(3, 1)?.date(), "2027@014");
    /// # Ok::<(), earthmetrictime::Error>(())
    /// ```
    pub const fn next_quarterly(self, n: i8, iso_weekday: u8) -> Result<Emt, Error> {
        let y = self.fields().week_year;
        let mut k = 0;
        while k < 8 {
            let yy = y as i64 + (k / 4) as i64;
            if !week_year_ok(yy) {
                return Err(Error::Range);
            }
            let day = match nth_weekday_of_quarter(yy as i32, (k % 4 + 1) as u8, n, iso_weekday) {
                Ok(d) => d,
                Err(e) => return Err(e),
            };
            match Emt::from_week_year_day(yy as i32, day, 0) {
                Ok(t) if t.0 > self.0 => return Ok(t),
                Ok(_) => {}
                Err(e) => return Err(e),
            }
            k += 1;
        }
        Err(Error::Range) // unreachable: a later quarter always exists within two years
    }
}
