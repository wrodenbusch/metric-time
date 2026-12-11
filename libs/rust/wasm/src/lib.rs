//! The WebAssembly interface of Earth Metric Time. See `pkg/emt.mjs` for the JavaScript
//! side; nothing here is meant to be called by hand.
//!
//! Conventions: text and results travel through one 256-byte scratch buffer whose
//! address is `emt_buf()`. Unix nanoseconds are an `i128` passed as two 64-bit halves
//! (`lo` unsigned, `hi` signed). Functions return a length or 0 on success and a
//! negative error code on failure: -1 syntax, -2 range, -3 precision, -4 no such day,
//! -5 bad argument.
#![no_std]

use core::cell::UnsafeCell;
use earthmetrictime::{
    nth_weekday_of_quarter, nth_weekday_of_year, parse_time_of_day, parse_words, spoken, words,
    Duration, DurationStyle, Emt, Error, Form, Overflow, Unit, WordStyle,
};

const SIZE: usize = 256;

struct Scratch(UnsafeCell<[u8; SIZE]>);
// A WebAssembly instance is single-threaded and these functions never re-enter.
unsafe impl Sync for Scratch {}
static SCRATCH: Scratch = Scratch(UnsafeCell::new([0; SIZE]));

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! {
    core::arch::wasm32::unreachable()
}

fn buf() -> &'static mut [u8; SIZE] {
    // SAFETY: single-threaded, and no reference to the buffer outlives one exported call.
    unsafe { &mut *SCRATCH.0.get() }
}

fn code(e: Error) -> i32 {
    match e {
        Error::Syntax => -1,
        Error::Range => -2,
        Error::Precision => -3,
        Error::NoSuchDay => -4,
        _ => -5,
    }
}

fn ns(lo: u64, hi: i64) -> i128 {
    (i128::from(hi) << 64) | i128::from(lo)
}

fn instant(lo: u64, hi: i64) -> Result<Emt, Error> {
    Emt::from_unix_nanos(ns(lo, hi))
}

fn put_text(s: &str) -> i32 {
    buf()[..s.len()].copy_from_slice(s.as_bytes());
    s.len() as i32
}

fn put_i128(v: i128) -> i32 {
    buf()[..16].copy_from_slice(&v.to_le_bytes());
    0
}

/// The text the caller wrote into the buffer, if it is valid UTF-8.
fn text(len: u32) -> Result<&'static str, Error> {
    let len = len as usize;
    if len > SIZE {
        return Err(Error::Syntax); // no valid EMT string is that long
    }
    core::str::from_utf8(&buf()[..len]).map_err(|_| Error::Syntax)
}

fn done(r: Result<i32, Error>) -> i32 {
    r.unwrap_or_else(code)
}

/// The address of the scratch buffer (256 bytes).
#[no_mangle]
pub extern "C" fn emt_buf() -> *mut u8 {
    SCRATCH.0.get().cast()
}

/// Formats an instant. `form`: 0 stamp, 1 date, 2 restricted, 3 url, 4 short, 5 time,
/// 6 clock, 7 mjd. Returns the length of the text now in the buffer.
#[no_mangle]
pub extern "C" fn emt_format(lo: u64, hi: i64, form: u32, precision: u32) -> i32 {
    let form = match form {
        0 => Form::Stamp,
        1 => Form::Date,
        2 => Form::Restricted,
        3 => Form::Url,
        4 => Form::Short,
        5 => Form::Time,
        6 => Form::Clock,
        7 => Form::Mjd,
        _ => return -5,
    };
    let precision = u8::try_from(precision).unwrap_or(u8::MAX);
    done(
        instant(lo, hi)
            .and_then(|t| t.format(form, precision))
            .map(|s| put_text(&s)),
    )
}

/// Parses the `len` bytes in the buffer (`url` non-zero also accepts `%40`). On success
/// the buffer holds the 16-byte little-endian Unix nanoseconds.
#[no_mangle]
pub extern "C" fn emt_parse(len: u32, url: u32) -> i32 {
    done(
        text(len)
            .and_then(|s| {
                if url != 0 {
                    Emt::parse_url(s)
                } else {
                    Emt::parse(s)
                }
            })
            .map(|t| put_i128(t.unix_nanos())),
    )
}

/// Parses a time alone; on success the buffer holds the nanoseconds of the day (16 bytes).
#[no_mangle]
pub extern "C" fn emt_parse_time(len: u32) -> i32 {
    done(
        text(len)
            .and_then(parse_time_of_day)
            .map(|v| put_i128(v.into())),
    )
}

/// Writes fifteen little-endian `i64` fields into the buffer: week_year, day, ns_of_day,
/// weekday, week, quarter, leap_week, long_year, mjd_day, then the 1-based labels
/// iso_week, iso_weekday, quarter_number, week_of_quarter, moon and day_of_moon (the last
/// four 0 in the leap week).
#[no_mangle]
pub extern "C" fn emt_fields(lo: u64, hi: i64) -> i32 {
    done(instant(lo, hi).map(|t| {
        let f = t.fields();
        let l = f.labels();
        let values: [i64; 15] = [
            f.week_year.into(),
            f.day.into(),
            f.ns_of_day as i64,
            f.weekday.into(),
            f.week.into(),
            f.quarter.into(),
            f.leap_week.into(),
            f.long_year.into(),
            f.mjd_day,
            l.iso_week.into(),
            l.iso_weekday.into(),
            l.quarter_number.unwrap_or(0).into(),
            l.week_of_quarter.unwrap_or(0).into(),
            l.moon.unwrap_or(0).into(),
            l.day_of_moon.unwrap_or(0).into(),
        ];
        for (k, v) in values.iter().enumerate() {
            buf()[k * 8..k * 8 + 8].copy_from_slice(&v.to_le_bytes());
        }
        0
    }))
}

/// The same day number `years` week-years on (`strict` non-zero: fail instead of
/// clamping). On success the buffer holds the new Unix nanoseconds.
#[no_mangle]
pub extern "C" fn emt_plus_years(lo: u64, hi: i64, years: i64, strict: u32) -> i32 {
    let mode = if strict != 0 {
        Overflow::Error
    } else {
        Overflow::Clamp
    };
    let Ok(years) = i32::try_from(years) else {
        return -2;
    };
    done(
        instant(lo, hi)
            .and_then(|t| t.plus_years(years, mode))
            .map(|t| put_i128(t.unix_nanos())),
    )
}

fn unit_of(code: u32) -> Option<Unit> {
    Some(match code {
        0 => Unit::Days,
        1 => Unit::Millidays,
        2 => Unit::Microdays,
        3 => Unit::Decidays,
        4 => Unit::Centidays,
        _ => return None,
    })
}

/// Formats a duration in nanoseconds. `unit`: 0 days, 1 millidays, 2 microdays,
/// 3 decidays, 4 centidays.
#[no_mangle]
pub extern "C" fn emt_format_duration(lo: u64, hi: i64, unit: u32, precision: u32) -> i32 {
    let Some(unit) = unit_of(unit) else {
        return -5;
    };
    let precision = u8::try_from(precision).unwrap_or(u8::MAX);
    done(
        Duration::from_nanos(ns(lo, hi))
            .format(unit, precision)
            .map(|s| put_text(&s)),
    )
}

/// Parses a duration; on success the buffer holds the signed nanoseconds (16 bytes).
#[no_mangle]
pub extern "C" fn emt_parse_duration(len: u32) -> i32 {
    done(
        text(len)
            .and_then(Duration::parse)
            .map(|d| put_i128(d.as_nanos())),
    )
}

/// The spoken English form of 0..=999 millidays.
#[no_mangle]
pub extern "C" fn emt_spoken(millidays: u32) -> i32 {
    let Ok(md) = u16::try_from(millidays) else {
        return -2;
    };
    done(spoken(md).map(|s| put_text(&s)))
}

/// The first and last representable instants: 32 bytes, minimum then maximum.
#[no_mangle]
pub extern "C" fn emt_range() -> i32 {
    buf()[..16].copy_from_slice(&Emt::MIN.unix_nanos().to_le_bytes());
    buf()[16..32].copy_from_slice(&Emt::MAX.unix_nanos().to_le_bytes());
    0
}

fn style(n: u32) -> Option<WordStyle> {
    Some(match n {
        0 => WordStyle::Day,
        1 => WordStyle::Quarter,
        2 => WordStyle::Season,
        3 => WordStyle::Year,
        4 => WordStyle::Week,
        5 => WordStyle::Display,
        6 => WordStyle::Moon,
        _ => return None,
    })
}

/// A day of a week-year in words. `style`: 0 day, 1 quarter, 2 season, 3 year, 4 week,
/// 5 display, 6 moon. Returns the length of the UTF-8 text now in the buffer.
#[no_mangle]
pub extern "C" fn emt_words(week_year: i32, day: u32, style_code: u32) -> i32 {
    let (Some(st), Ok(day)) = (style(style_code), u16::try_from(day)) else {
        return if style(style_code).is_none() { -5 } else { -2 };
    };
    done(words(week_year, day, st).map(|s| put_text(&s)))
}

/// Reads a date in words; on success the buffer holds two `i64`: week_year and day.
#[no_mangle]
pub extern "C" fn emt_parse_words(len: u32) -> i32 {
    done(text(len).and_then(parse_words).map(|(y, d)| {
        buf()[..8].copy_from_slice(&i64::from(y).to_le_bytes());
        buf()[8..16].copy_from_slice(&i64::from(d).to_le_bytes());
        0
    }))
}

/// The day number of the nth weekday (1 = Monday) of a quarter (1-4); n is 1-13 or -1..-13.
#[no_mangle]
pub extern "C" fn emt_nth_weekday_of_quarter(
    week_year: i32,
    quarter: u32,
    n: i32,
    weekday: u32,
) -> i32 {
    let (Ok(q), Ok(n), Ok(wd)) = (
        u8::try_from(quarter),
        i8::try_from(n),
        u8::try_from(weekday),
    ) else {
        return -2;
    };
    done(nth_weekday_of_quarter(week_year, q, n, wd).map(i32::from))
}

/// The day number of the nth weekday of a week-year; n is 1-52/53 or negative.
#[no_mangle]
pub extern "C" fn emt_nth_weekday_of_year(week_year: i32, n: i32, weekday: u32) -> i32 {
    let (Ok(n), Ok(wd)) = (i8::try_from(n), u8::try_from(weekday)) else {
        return -2;
    };
    done(nth_weekday_of_year(week_year, n, wd).map(i32::from))
}

/// The start of the next nth-weekday-of-the-quarter after an instant; on success the
/// buffer holds its Unix nanoseconds.
#[no_mangle]
pub extern "C" fn emt_next_quarterly(lo: u64, hi: i64, n: i32, weekday: u32) -> i32 {
    let (Ok(n), Ok(wd)) = (i8::try_from(n), u8::try_from(weekday)) else {
        return -2;
    };
    done(
        instant(lo, hi)
            .and_then(|t| t.next_quarterly(n, wd))
            .map(|t| put_i128(t.unix_nanos())),
    )
}

/// A duration in words. `unit` as in `emt_format_duration`, or 5 for auto; `style` 0 short,
/// 1 formal. Returns the length of the text now in the buffer.
#[no_mangle]
pub extern "C" fn emt_duration_words(
    lo: u64,
    hi: i64,
    unit: u32,
    style: u32,
    precision: u32,
) -> i32 {
    let unit = match unit {
        5 => None,
        u => match unit_of(u) {
            Some(u) => Some(u),
            None => return -5,
        },
    };
    let style = match style {
        0 => DurationStyle::Short,
        1 => DurationStyle::Formal,
        _ => return -5,
    };
    let precision = u8::try_from(precision).unwrap_or(u8::MAX);
    done(
        Duration::from_nanos(ns(lo, hi))
            .words(unit, style, precision)
            .map(|s| put_text(&s)),
    )
}

/// Reads a duration in words; on success the buffer holds the signed nanoseconds.
#[no_mangle]
pub extern "C" fn emt_parse_duration_words(len: u32) -> i32 {
    done(
        text(len)
            .and_then(Duration::parse_words)
            .map(|d| put_i128(d.as_nanos())),
    )
}
