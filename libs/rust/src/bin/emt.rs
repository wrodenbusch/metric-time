//! Converts between Unix nanoseconds and Earth Metric Time.
//!
//! ```text
//! emt now [-p N] [-form F]             the current stamp
//! emt format [-p N] [-form F] UNIX_NS  format an instant
//! emt parse STRING                     stamp, restricted or MJD form -> Unix nanoseconds
//! emt time STRING                      a time alone ("534emt") -> nanoseconds of the day
//! emt fields UNIX_NS                   every field, one per line
//! emt words [-style S] UNIX_NS         the day in words (S: day, quarter, season, year,
//!                                      week, display, moon; default: all, one per line)
//! emt parsewords TEXT                  a date in words -> the date stamp (2026@346)
//! emt batch                            one tab-separated request per line on stdin
//! ```
//! Forms: stamp, date, restricted, url, short, time, clock, mjd.

use earthmetrictime::{
    nth_weekday_of_quarter, nth_weekday_of_year, parse_time_of_day, parse_words, words, Duration,
    DurationStyle, Emt, Form, Overflow, Unit, WordStyle,
};
use std::io::{BufRead, Write};
use std::process::ExitCode;

fn form(name: &str) -> Option<Form> {
    Some(match name {
        "stamp" => Form::Stamp,
        "date" => Form::Date,
        "restricted" => Form::Restricted,
        "url" => Form::Url,
        "short" => Form::Short,
        "time" => Form::Time,
        "clock" => Form::Clock,
        "mjd" => Form::Mjd,
        _ => return None,
    })
}

const STYLES: [(&str, WordStyle); 7] = [
    ("day", WordStyle::Day),
    ("quarter", WordStyle::Quarter),
    ("season", WordStyle::Season),
    ("year", WordStyle::Year),
    ("week", WordStyle::Week),
    ("display", WordStyle::Display),
    ("moon", WordStyle::Moon),
];

fn unit(name: &str) -> Option<Option<Unit>> {
    Some(match name {
        "auto" => None,
        "d" => Some(Unit::Days),
        "dd" => Some(Unit::Decidays),
        "cd" => Some(Unit::Centidays),
        "md" => Some(Unit::Millidays),
        "ud" | "µd" => Some(Unit::Microdays),
        _ => return None,
    })
}

fn style(name: &str) -> Option<WordStyle> {
    STYLES.iter().find(|(n, _)| *n == name).map(|&(_, s)| s)
}

/// A canonical decimal integer: no '+', no white space.
fn integer(s: &str) -> Option<i128> {
    let digits = s.strip_prefix('-').unwrap_or(s);
    if digits.is_empty() || !digits.bytes().all(|c| c.is_ascii_digit()) {
        return None;
    }
    s.parse().ok()
}

fn instant(s: &str) -> Option<Emt> {
    Emt::from_unix_nanos(integer(s)?).ok()
}

/// One line of the batch protocol, which the Go, Rust and C++ tools share so that they
/// can be tested against each other.
fn request(line: &str) -> Option<String> {
    let p: Vec<&str> = line.split('\t').collect();
    Some(match p.as_slice() {
        ["format", f, prec, ns] => instant(ns)?
            .format(form(f)?, prec.parse().ok()?)
            .ok()?
            .to_string(),
        ["parse", s] => Emt::parse(s).ok()?.unix_nanos().to_string(),
        ["parseurl", s] => Emt::parse_url(s).ok()?.unix_nanos().to_string(),
        ["time", s] => parse_time_of_day(s).ok()?.to_string(),
        ["fields", ns] => {
            let f = instant(ns)?.fields();
            format!(
                "{} {} {} {} {} {} {} {} {}",
                f.week_year,
                f.day,
                f.ns_of_day,
                f.weekday,
                f.week,
                f.quarter,
                f.leap_week as u8,
                f.long_year as u8,
                f.mjd_day
            )
        }
        ["duration", unit, prec, ns] => {
            let unit = match *unit {
                "d" => Unit::Days,
                "dd" => Unit::Decidays,
                "cd" => Unit::Centidays,
                "md" => Unit::Millidays,
                "ud" => Unit::Microdays,
                _ => return None,
            };
            let ns = i64::try_from(integer(ns)?).ok()?;
            Duration::from_nanos(ns.into())
                .format(unit, prec.parse().ok()?)
                .ok()?
                .to_string()
        }
        ["parseduration", s] => i64::try_from(Duration::parse(s).ok()?.as_nanos())
            .ok()?
            .to_string(),
        ["spoken", n] => earthmetrictime::spoken(u16::try_from(integer(n)?).ok()?)
            .ok()?
            .to_string(),
        ["plusyears", ns, n, mode] => {
            let mode = match *mode {
                "clamp" => Overflow::Clamp,
                "error" => Overflow::Error,
                _ => return None,
            };
            let n = i32::try_from(integer(n)?).ok()?;
            instant(ns)?
                .plus_years(n, mode)
                .ok()?
                .unix_nanos()
                .to_string()
        }
        ["words", st, y, d] => words(
            i32::try_from(integer(y)?).ok()?,
            u16::try_from(integer(d)?).ok()?,
            style(st)?,
        )
        .ok()?
        .to_string(),
        ["durationwords", u, st, prec, ns] => Duration::from_nanos(integer(ns)?)
            .words(
                unit(u)?,
                match *st {
                    "short" => DurationStyle::Short,
                    "formal" => DurationStyle::Formal,
                    _ => return None,
                },
                prec.parse().ok()?,
            )
            .ok()?
            .to_string(),
        ["parsedurationwords", s] => Duration::parse_words(s).ok()?.as_nanos().to_string(),
        ["parsewords", s] => {
            let (y, d) = parse_words(s).ok()?;
            format!("{y} {d}")
        }
        ["nthquarter", y, q, n, wd] => nth_weekday_of_quarter(
            i32::try_from(integer(y)?).ok()?,
            u8::try_from(integer(q)?).ok()?,
            i8::try_from(integer(n)?).ok()?,
            u8::try_from(integer(wd)?).ok()?,
        )
        .ok()?
        .to_string(),
        ["nthyear", y, n, wd] => nth_weekday_of_year(
            i32::try_from(integer(y)?).ok()?,
            i8::try_from(integer(n)?).ok()?,
            u8::try_from(integer(wd)?).ok()?,
        )
        .ok()?
        .to_string(),
        ["nextquarterly", ns, n, wd] => instant(ns)?
            .next_quarterly(
                i8::try_from(integer(n)?).ok()?,
                u8::try_from(integer(wd)?).ok()?,
            )
            .ok()?
            .unix_nanos()
            .to_string(),
        _ => return None,
    })
}

fn run(args: &[String]) -> Result<(), String> {
    let usage = || {
        "usage: emt now|format|parse|time|fields|words|parsewords|batch [-p N] [-form F] [-style S] [ARG]".to_string()
    };
    let mut precision: Option<u8> = None;
    let mut form_name = "stamp";
    let mut style_name: Option<&str> = None;
    let mut rest: Vec<&str> = Vec::new();
    let mut k = 1;
    while k < args.len() {
        match args[k].as_str() {
            "-p" | "--p" if k + 1 < args.len() => {
                precision = Some(args[k + 1].parse().map_err(|_| usage())?);
                k += 1;
            }
            "-form" | "--form" if k + 1 < args.len() => {
                form_name = &args[k + 1];
                k += 1;
            }
            "-style" | "--style" if k + 1 < args.len() => {
                style_name = Some(&args[k + 1]);
                k += 1;
            }
            other => rest.push(other),
        }
        k += 1;
    }
    let precision = precision.unwrap_or(if matches!(form_name, "time" | "clock" | "short") {
        3
    } else {
        5
    });
    let show = |e: Emt| -> Result<(), String> {
        let f = form(form_name).ok_or(format!("unknown form {form_name:?}"))?;
        println!("{}", e.format(f, precision).map_err(|e| e.to_string())?);
        Ok(())
    };
    let need_instant = |s: &str| instant(s).ok_or(format!("not an instant in range: {s:?}"));
    match (args.first().map(String::as_str), rest.as_slice()) {
        (Some("now"), []) => show(Emt::now()),
        (Some("format"), [ns]) => show(need_instant(ns)?),
        (Some("parse"), [s]) => {
            println!("{}", Emt::parse(s).map_err(|e| e.to_string())?.unix_nanos());
            Ok(())
        }
        (Some("time"), [s]) => {
            println!("{}", parse_time_of_day(s).map_err(|e| e.to_string())?);
            Ok(())
        }
        (Some("fields"), [ns]) => {
            let f = need_instant(ns)?.fields();
            let l = f.labels();
            let show = |v: Option<u8>| v.map_or("none".to_string(), |v| v.to_string());
            println!(
                "week_year={}\nday={}\nns_of_day={}\nweekday={}\nweek={}\nquarter={}\nleap_week={}\nlong_year={}\nmjd_day={}",
                f.week_year, f.day, f.ns_of_day, f.weekday, f.week, f.quarter, f.leap_week, f.long_year, f.mjd_day
            );
            println!(
                "iso_week={}\niso_weekday={}\nweekday_name={}\nquarter_number={}\nweek_of_quarter={}",
                l.iso_week, l.iso_weekday, l.weekday_name, show(l.quarter_number), show(l.week_of_quarter)
            );
            Ok(())
        }
        (Some("words"), [ns]) => {
            let t = need_instant(ns)?;
            match style_name {
                Some(name) => {
                    println!(
                        "{}",
                        t.words(style(name).ok_or(format!("unknown style {name:?}"))?)
                    )
                }
                None => {
                    for (_, st) in STYLES {
                        println!("{}", t.words(st));
                    }
                }
            }
            Ok(())
        }
        (Some("parsewords"), [s]) => {
            let (y, d) = parse_words(s).map_err(|e| e.to_string())?;
            println!(
                "{}",
                Emt::from_week_year_day(y, d, 0)
                    .map_err(|e| e.to_string())?
                    .date()
            );
            Ok(())
        }
        (Some("batch"), []) => {
            let stdout = std::io::stdout();
            let mut out = std::io::BufWriter::new(stdout.lock());
            for line in std::io::stdin().lock().lines() {
                let line = line.map_err(|e| e.to_string())?;
                let answer = request(&line).unwrap_or_else(|| "ERR".to_string());
                writeln!(out, "{answer}").map_err(|e| e.to_string())?;
            }
            Ok(())
        }
        _ => Err(usage()),
    }
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match run(&args) {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("emt: {message}");
            ExitCode::from(if message.starts_with("usage") { 2 } else { 1 })
        }
    }
}
