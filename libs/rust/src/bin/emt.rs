//! Converts between Unix nanoseconds and Earth Metric Time.
//!
//! ```text
//! emt now [-p N] [-form F]             the current stamp
//! emt format [-p N] [-form F] UNIX_NS  format an instant
//! emt parse STRING                     stamp, restricted or MJD form -> Unix nanoseconds
//! emt time STRING                      a time alone ("534emt") -> nanoseconds of the day
//! emt fields UNIX_NS                   every field, one per line
//! emt batch                            one tab-separated request per line on stdin
//! ```
//! Forms: stamp, date, restricted, url, short, time, clock, mjd.

use earthmetrictime::{parse_time_of_day, Duration, Emt, Form, Overflow, Unit};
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
        _ => return None,
    })
}

fn run(args: &[String]) -> Result<(), String> {
    let usage =
        || "usage: emt now|format|parse|time|fields|batch [-p N] [-form F] [ARG]".to_string();
    let mut precision: Option<u8> = None;
    let mut form_name = "stamp";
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
            println!(
                "week_year={}\nday={}\nns_of_day={}\nweekday={}\nweek={}\nquarter={}\nleap_week={}\nlong_year={}\nmjd_day={}",
                f.week_year, f.day, f.ns_of_day, f.weekday, f.week, f.quarter, f.leap_week, f.long_year, f.mjd_day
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
