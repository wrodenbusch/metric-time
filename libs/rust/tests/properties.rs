//! Property tests with a deterministic generator (no extra dependencies), plus the edge
//! cases the vectors do not cover.

use earthmetrictime::{
    is_long_year, is_stamp, parse_time_of_day, year_length, year_start, Duration, Emt, Error, Form,
    Overflow, Unit, MAX_WEEK_YEAR, MIN_WEEK_YEAR, NANOS_PER_DAY,
};

const DAY: i128 = NANOS_PER_DAY as i128;

/// xorshift64*: small, deterministic, good enough to spread test inputs.
struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        self.0 ^= self.0 >> 12;
        self.0 ^= self.0 << 25;
        self.0 ^= self.0 >> 27;
        self.0.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }
    fn below(&mut self, n: u128) -> u128 {
        (u128::from(self.next()) << 64 | u128::from(self.next())) % n
    }
    fn instant(&mut self) -> Emt {
        let span = (Emt::MAX.unix_nanos() - Emt::MIN.unix_nanos()) as u128 + 1;
        let ns = match self.next() % 4 {
            0 => 1_700_000_000_000_000_000 + self.below(200_000_000_000_000_000) as i128,
            1 => -219_000_000_000_000_000_000 + self.below(780_000_000_000_000_000_000) as i128,
            2 => {
                [0, -40_587 * DAY][self.next() as usize % 2] + self.below(6 * DAY as u128) as i128
                    - 3 * DAY
            }
            _ => Emt::MIN.unix_nanos() + self.below(span) as i128,
        };
        let ns = match self.next() % 5 {
            0 => ns.div_euclid(DAY) * DAY,
            1 => ns.div_euclid(DAY) * DAY + DAY - 1,
            2 => ns.div_euclid(1_000_000_000) * 1_000_000_000,
            _ => ns,
        };
        Emt::from_unix_nanos(ns).unwrap()
    }
}

#[test]
fn format_then_parse_names_the_containing_interval() {
    let mut rng = Rng(20261210);
    for _ in 0..200_000 {
        let e = rng.instant();
        let p = (rng.next() % 19) as u8;
        let f = e.fields();

        // The reference formula for the fraction digits, in u128.
        let frac = u128::from(f.ns_of_day) * 10u128.pow(p.into()) / DAY as u128;
        let sign = if f.week_year < 0 { "-" } else { "" };
        let mut want = format!("{sign}{:04}@{:03}", f.week_year.unsigned_abs(), f.day);
        if p > 0 {
            want += &format!(".{frac:0width$}", width = p as usize);
        }
        let stamp = e.stamp(p);
        assert_eq!(stamp, want.as_str());
        assert_eq!(format!("{e:.prec$}", prec = p as usize), want);

        // parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day; equality from 14
        // digits up; and format(parse(s), p) == s.
        for (form, text) in [
            (Form::Stamp, stamp),
            (Form::Restricted, e.restricted(p)),
            (Form::Mjd, e.mjd(p)),
        ] {
            let back = Emt::parse(&text).unwrap_or_else(|err| panic!("{}: {err}", &*text));
            let diff = (e - back).as_nanos();
            assert!(diff >= 0, "{} parses after the instant", &*text);
            assert!(
                diff * 10i128.pow(p.into()) < DAY,
                "{} parses {diff} ns early",
                &*text
            );
            assert!(p < 14 || diff == 0, "{} does not round-trip", &*text);
            assert_eq!(back.format(form, p).unwrap(), text);
        }
        assert_eq!(Emt::parse_url(&e.url(p)), Emt::parse(&stamp));
        assert!(is_stamp(&stamp));
        assert!(!is_stamp(&e.restricted(p)) && !is_stamp(&e.short(p)) && !is_stamp(&e.mjd(p)));

        if p >= 3 {
            let all = format!("{frac:0width$}", width = p as usize);
            let want = if p > 3 {
                format!("{}.{}emt", &all[..3], &all[3..])
            } else {
                format!("{all}emt")
            };
            assert_eq!(e.time_of_day(p), want.as_str());
            let ns = parse_time_of_day(&want).unwrap();
            assert!(ns <= f.ns_of_day && (p < 14 || ns == f.ns_of_day));
        }
        if p >= 1 {
            assert_eq!(
                e.clock(p),
                format!(".{frac:0width$}", width = p as usize).as_str()
            );
            assert_eq!(e.short(p), &want[want.find('@').unwrap()..]);
        }

        // MJD: the sign and the whole part are those of the true real number.
        let mjd = e.mjd(p);
        assert_eq!(mjd.starts_with("mjd-"), f.mjd_day < 0);
        if p == 0 {
            assert_eq!(mjd, format!("mjd{}", f.mjd_day).as_str());
        }

        assert_eq!(e.start_of_day().ns_of_day(), 0);
        assert_eq!(e.start_of_day().unix_day(), e.unix_day());
        assert_eq!(
            Emt::from_week_year_day(f.week_year, f.day, f.ns_of_day),
            Ok(e)
        );
        assert_eq!(Emt::from_unix_day(e.unix_day(), f.ns_of_day), Ok(e));
    }
}

#[test]
fn durations_against_the_reference_formula() {
    let mut rng = Rng(7);
    let edge = [
        0i128,
        1,
        -1,
        i64::MAX as i128,
        i64::MIN as i128,
        DAY,
        -DAY,
        DAY - 1,
        86_399_999,
    ];
    for k in 0..100_000 {
        // Small enough that the reference's |ns| * scale * 10^p fits in u128.
        let p = (rng.next() % 12) as u8;
        let ns = if k < edge.len() {
            edge[k]
        } else {
            rng.below(1 << 70) as i128 - (1 << 69)
        };
        for (unit, scale, suffix) in [
            (Unit::Days, 1u128, "d"),
            (Unit::Millidays, 1_000, "md"),
            (Unit::Microdays, 1_000_000, "ud"),
        ] {
            let units = ns.unsigned_abs() * scale * 10u128.pow(p.into()) / DAY as u128;
            let (whole, frac) = (units / 10u128.pow(p.into()), units % 10u128.pow(p.into()));
            let sign = if ns < 0 && units != 0 { "-" } else { "" };
            let want = if p > 0 {
                format!("{sign}{whole}.{frac:0width$}{suffix}", width = p as usize)
            } else {
                format!("{sign}{whole}{suffix}")
            };
            assert_eq!(
                Duration::from_nanos(ns).format(unit, p).unwrap(),
                want.as_str()
            );
        }
    }
    // |parse(format(d))| <= |d| and within one unit of the last digit; the same sign;
    // format(parse(s)) == s; exact once the last digit is finer than a nanosecond.
    for _ in 0..100_000 {
        let p = (rng.next() % 19) as u8;
        let ns = rng.below(1 << 100) as i128 - (1 << 99);
        for (unit, scale, exact_from) in [
            (Unit::Days, 1i128, 14),
            (Unit::Millidays, 1_000, 11),
            (Unit::Microdays, 1_000_000, 8),
        ] {
            let text = Duration::from_nanos(ns).format(unit, p).unwrap();
            let back = Duration::parse(&text).unwrap_or_else(|e| panic!("{}: {e}", &*text));
            let diff = ns.abs() - back.as_nanos().abs();
            assert!(
                diff >= 0 && (back.as_nanos() == 0 || back.is_negative() == (ns < 0)),
                "{}",
                &*text
            );
            // diff < day / (scale * 10^p), compared without overflow
            let width = DAY / scale / 10i128.pow(p.into());
            assert!(diff <= width, "{} -> {back:?} for {ns}", &*text);
            assert!(p < exact_from || diff == 0, "{} is not exact", &*text);
            let again = back.format(unit, p).unwrap();
            assert!(
                again == text || text.strip_prefix('-') == Some(again.as_str()),
                "{} -> {}",
                &*text,
                &*again
            );
        }
    }
    assert_eq!(
        Duration::parse("999999999999999999999999999999999999999999d"),
        Err(Error::Range)
    );
    assert_eq!(
        Duration::parse("170141183460469231731687303715884105728ud"),
        Err(Error::Range)
    );
    assert_eq!(
        Duration::from_nanos(i128::MIN)
            .format(Unit::Microdays, 18)
            .map(|s| s.len()),
        Ok(53)
    );
    assert_eq!(Duration::ZERO.format(Unit::Days, 19), Err(Error::Precision));
    assert_eq!(
        format!(
            "{:>10.1}|{:<8}|{:^9.0}",
            Duration::DAY,
            Duration::MILLIDAY,
            -Duration::DAY
        ),
        "      1.0d|0.001d  |   -1d   "
    );
}

#[test]
fn mutated_strings_never_panic_and_agree_with_the_grammar() {
    // A poor man's fuzzer: mutate valid strings and check the parser against an
    // independent, slower recogniser of the grammar.
    fn grammar_stamp(s: &str) -> bool {
        let s = s.strip_prefix('-').unwrap_or(s);
        let n = s.bytes().take_while(u8::is_ascii_digit).count();
        if n < 4 {
            return false;
        }
        let rest = &s[n..];
        let rest = match rest.strip_prefix('@').or_else(|| rest.strip_prefix("emt")) {
            Some(r) => r,
            None => return false,
        };
        let (day, frac) = match rest.split_once('.') {
            Some((d, f)) => (d, Some(f)),
            None => (rest, None),
        };
        day.len() == 3
            && day.bytes().all(|c| c.is_ascii_digit())
            && frac.map_or(true, |f| {
                (1..=18).contains(&f.len()) && f.bytes().all(|c| c.is_ascii_digit())
            })
    }
    fn grammar_mjd(s: &str) -> bool {
        let rest = match s
            .strip_prefix("MJD ")
            .or_else(|| s.strip_prefix("MJD"))
            .or_else(|| s.strip_prefix("mjd"))
        {
            Some(r) => r,
            None => return false,
        };
        let rest = rest.strip_prefix('-').unwrap_or(rest);
        let (whole, frac) = match rest.split_once('.') {
            Some((w, f)) => (w, Some(f)),
            None => (rest, None),
        };
        !whole.is_empty()
            && whole.bytes().all(|c| c.is_ascii_digit())
            && frac.map_or(true, |f| {
                (1..=18).contains(&f.len()) && f.bytes().all(|c| c.is_ascii_digit())
            })
    }
    let seeds = [
        "2026@346.534",
        "2026emt346.53412",
        "-0044@100.25",
        "10000@000.1",
        "mjd61384.534",
        "MJD 61384.534",
        "mjd-0.75",
        "0000@000",
        "2026@370.999999999999999999",
        "534emt",
        "534 EMT",
        "999.999999emt",
        "2026%40346.534",
    ];
    let alphabet = b"0123456789@.-emtMJD %+,\n4";
    let mut rng = Rng(99);
    let (mut accepted, mut rejected) = (0u32, 0u32);
    for _ in 0..400_000 {
        let mut b = seeds[rng.next() as usize % seeds.len()].as_bytes().to_vec();
        for _ in 0..=rng.next() % 3 {
            let at = rng.next() as usize % (b.len() + 1);
            let c = alphabet[rng.next() as usize % alphabet.len()];
            match rng.next() % 3 {
                0 if at < b.len() => b[at] = c,
                1 if at < b.len() => {
                    b.remove(at);
                }
                _ => b.insert(at, c),
            }
        }
        let text = String::from_utf8(b).unwrap();
        let well_formed = grammar_stamp(&text) || grammar_mjd(&text);
        match Emt::parse(&text) {
            Ok(e) => {
                accepted += 1;
                assert!(well_formed, "accepted {text:?}");
                let again = Emt::parse(&e.stamp(18)).unwrap();
                assert_eq!(again, e, "{text:?}");
            }
            Err(Error::Syntax) => rejected += 1,
            Err(Error::Range) => {
                rejected += 1;
                assert!(well_formed, "range error for malformed {text:?}");
            }
            Err(other) => panic!("{text:?}: unexpected {other:?}"),
        }
        // Must not panic on anything.
        let _ = Emt::parse_url(&text);
        let _ = parse_time_of_day(&text);
        let _ = is_stamp(&text);
    }
    assert!(
        accepted > 10_000 && rejected > 10_000,
        "{accepted} accepted, {rejected} rejected"
    );
}

#[test]
fn arithmetic() {
    let t = Emt::parse("2026@346.534").unwrap();
    assert_eq!(
        (t + Duration::from_millidays(466)).to_string(),
        "2026@347.00000"
    );
    assert_eq!((t - Duration::from_millidays(535)).stamp(3), "2026@345.999");
    assert_eq!((t + Duration::from_days(25)).stamp(3), "2027@000.534");
    assert_eq!((t - Duration::from_weeks(1)).weekday(), t.weekday());
    assert_eq!(t.checked_add_days(25).unwrap() - t, Duration::DAY * 25);
    assert_eq!((t - (t + Duration::DAY)).whole_days(), -1);
    let mut u = t;
    u += Duration::MICRODAY;
    u -= Duration::MICRODAY;
    assert_eq!(u, t);
    assert!(t < t + Duration::from_nanos(1));
    assert_eq!(Emt::MAX.checked_add(Duration::from_nanos(1)), None);
    assert_eq!(Emt::MIN.checked_sub(Duration::from_nanos(1)), None);
    assert_eq!(Emt::MAX.checked_add(Duration::from_nanos(i128::MAX)), None);
    assert_eq!(Emt::MIN.checked_add_days(i64::MIN), None);
    assert_eq!(
        (Emt::MAX - Emt::MIN).whole_days() + 1,
        (Emt::MAX.unix_day() - Emt::MIN.unix_day() + 1).into()
    );
    assert_eq!(
        (Emt::MIN.week_year(), Emt::MIN.day(), Emt::MIN.ns_of_day()),
        (MIN_WEEK_YEAR, 0, 0)
    );
    assert_eq!(Emt::MAX.week_year(), MAX_WEEK_YEAR);
    assert_eq!(Emt::MAX.stamp(18), "999999999@363.999999999999988425");
    assert_eq!(Emt::default(), Emt::UNIX_EPOCH);
    assert_eq!(
        format!("{:?}", Emt::UNIX_EPOCH),
        "Emt(1970@003.000000000, unix_nanos: 0)"
    );
    assert_eq!(
        format!("[{:>16.3}] [{:<10.0}] [{:*^12.0}]", t, t, t),
        "[    2026@346.534] [2026@346  ] [**2026@346**]"
    );
    assert_eq!(
        Duration::from(core::time::Duration::from_secs(5_400)),
        Duration::from_nanos(5_400_000_000_000)
    );
    assert_eq!(
        core::time::Duration::try_from(Duration::MILLIDAY),
        Ok(core::time::Duration::from_millis(86_400))
    );
    assert_eq!(
        core::time::Duration::try_from(-Duration::MILLIDAY),
        Err(Error::Range)
    );
}

#[test]
#[should_panic(expected = "overflow")]
fn adding_past_the_end_panics() {
    let _ = Emt::MAX + Duration::from_nanos(1);
}

#[test]
#[should_panic(expected = "precision 2 is not valid")]
fn a_time_alone_needs_three_digits() {
    let _ = Emt::UNIX_EPOCH.time_of_day(2);
}

#[test]
fn precision_limits() {
    let t = Emt::parse("2026@346.534").unwrap();
    for (form, min) in [
        (Form::Stamp, 0),
        (Form::Restricted, 0),
        (Form::Url, 0),
        (Form::Short, 0),
        (Form::Time, 3),
        (Form::Clock, 1),
        (Form::Mjd, 0),
    ] {
        for p in 0..=20u8 {
            assert_eq!(
                t.format(form, p).is_ok(),
                (min..=18).contains(&p),
                "{form:?} {p}"
            );
        }
    }
    assert_eq!(t.format(Form::Date, 200).unwrap(), "2026@346");
    use std::fmt::Write;
    assert!(write!(String::new(), "{t:.19}").is_err());
}

#[test]
fn range_and_year_rules() {
    for bad in [
        "1000000000@000",
        "-1000000000@000",
        "99999999999999999999999999@000",
        "mjd9999999999999999999",
        "mjd-400000000000",
        "mjd400000000000",
    ] {
        assert_eq!(Emt::parse(bad), Err(Error::Range), "{bad}");
    }
    assert_eq!(Emt::parse("999999999@363.999999999999999999"), Ok(Emt::MAX));
    assert_eq!(Emt::parse("-999999999@000"), Ok(Emt::MIN));
    assert_eq!(
        Emt::from_unix_nanos(Emt::MAX.unix_nanos() + 1),
        Err(Error::Range)
    );
    assert_eq!(Emt::from_unix_nanos(i128::MIN), Err(Error::Range));
    assert_eq!(
        year_start(MAX_WEEK_YEAR),
        Ok(Emt::MAX.unix_day() - i64::from(year_length(MAX_WEEK_YEAR).unwrap()) + 1)
    );
    assert_eq!(year_length(MIN_WEEK_YEAR - 1), Err(Error::Range));
    assert!(!is_long_year(MAX_WEEK_YEAR + 1));
    assert_eq!((2000..2400).filter(|&y| is_long_year(y)).count(), 71);

    // 1 January 2027 is in week-year 2026.
    let new_year = Emt::from_unix_nanos(1_798_761_600_000_000_000).unwrap();
    assert_eq!(new_year.date(), "2026@368");
    assert!(new_year.leap_week() && new_year.quarter() == 4 && new_year.week() == 52);
    assert_eq!(
        new_year.plus_years(1, Overflow::Clamp).unwrap().date(),
        "2027@363"
    );
    assert_eq!(
        new_year.plus_years(1, Overflow::Error),
        Err(Error::NoSuchDay)
    );
    assert_eq!(
        new_year.plus_years(i32::MAX, Overflow::Clamp),
        Err(Error::Range)
    );
    assert_eq!(
        new_year.plus_years(i32::MIN, Overflow::Clamp),
        Err(Error::Range)
    );
}

/// SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
#[test]
fn interoperability_guards() {
    for stamp in ["2026@346.534", "2026@046.534", "2026@100.5"] {
        assert!(is_stamp(stamp));
    }
    for other in [
        "user@example.com",
        "2026@example.com",
        "a@b",
        "@346.534",
        "2026emt346.534",
        "2025@364",
        "",
        "2026@346.534 ",
    ] {
        assert!(!is_stamp(other), "{other}");
    }
    // The URL helper never emits '@', so its output cannot be read as userinfo@host.
    let t = Emt::parse("2026@046.534").unwrap();
    assert_eq!(t.url(3), "2026%40046.534");
    assert!(!t.url(18).contains('@') && !t.restricted(18).contains('@'));
    assert_eq!(Emt::parse_url(&t.url(3)), Ok(t));
}
