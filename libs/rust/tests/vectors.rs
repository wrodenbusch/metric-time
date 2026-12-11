//! Loads the shared test suite `vectors/vectors.json` and checks every case in it.
//!
//! `tests/data/vectors.json` is a symbolic link to the repository's `vectors/vectors.json`;
//! `cargo package` stores the file's contents, so the published crate carries its own copy
//! and these tests run from the `.crate` too.

use earthmetrictime::{
    is_long_year, labels, nth_weekday_of_quarter, nth_weekday_of_year, parse_time_of_day,
    parse_words, plus_years, spoken, words, year_length, year_start, Duration, DurationStyle, Emt,
    Error, Fields, Overflow, Unit, WordStyle, NANOS_PER_DAY,
};
use serde_json::Value;

#[test]
fn spec_version() {
    assert_eq!(vectors()["spec_version"], earthmetrictime::SPEC_VERSION);
}

fn vectors() -> Value {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/tests/data/vectors.json");
    let text = std::fs::read_to_string(path).expect("vectors/vectors.json is readable");
    serde_json::from_str(&text).expect("vectors.json is JSON")
}

fn s<'a>(v: &'a Value, key: &str) -> &'a str {
    v[key]
        .as_str()
        .unwrap_or_else(|| panic!("{key} is not a string in {v}"))
}

fn int(v: &Value, key: &str) -> i64 {
    v[key]
        .as_i64()
        .unwrap_or_else(|| panic!("{key} is not an integer in {v}"))
}

fn big(v: &Value, key: &str) -> i128 {
    s(v, key)
        .parse()
        .unwrap_or_else(|_| panic!("{key} is not a decimal integer in {v}"))
}

fn list<'a>(v: &'a Value, key: &str, expected: usize) -> &'a Vec<Value> {
    let rows = v[key]
        .as_array()
        .unwrap_or_else(|| panic!("{key} is not an array"));
    assert_eq!(rows.len(), expected, "number of {key} cases");
    rows
}

type FieldTuple = (i32, u16, u64, u8, u8, u8, bool, bool, i64);

fn field_tuple(f: &Fields) -> FieldTuple {
    (
        f.week_year,
        f.day,
        f.ns_of_day,
        f.weekday,
        f.week,
        f.quarter,
        f.leap_week,
        f.long_year,
        f.mjd_day,
    )
}

#[test]
fn instants() {
    let v = vectors();
    let mut in_i64 = 0;
    let rows = list(&v, "instants", 6576);
    for r in rows {
        let ns = big(r, "unix_ns");
        let e = Emt::from_unix_nanos(ns).expect("in range");
        assert_eq!(e.unix_nanos(), ns);
        let want = (
            int(r, "week_year") as i32,
            int(r, "day") as u16,
            big(r, "ns_of_day") as u64,
            int(r, "weekday") as u8,
            int(r, "week") as u8,
            int(r, "quarter") as u8,
            r["leap_week"].as_bool().unwrap(),
            r["long_year"].as_bool().unwrap(),
            int(r, "mjd_day"),
        );
        assert_eq!(field_tuple(&e.fields()), want, "{ns}");
        let single = (
            e.week_year(),
            e.day(),
            e.ns_of_day(),
            e.weekday(),
            e.week(),
            e.quarter(),
            e.leap_week(),
            e.long_year(),
            e.mjd_day(),
        );
        assert_eq!(single, want, "{ns}");
        assert_eq!(e.unix_day(), want.8 - 40_587);
        let want = e.fields();
        // SPEC §3a: the 1-based labels are the 0-based fields plus one.
        let l = e.labels();
        assert_eq!(l, want.labels());
        assert_eq!(l.iso_week, want.week + 1);
        assert_eq!(l.iso_weekday, want.weekday + 1);
        assert_eq!(
            l.quarter_number,
            (want.quarter < 4).then(|| want.quarter + 1)
        );

        assert_eq!(e.date(), s(r, "date"), "{ns}");
        assert_eq!(e.stamp(0), s(r, "date"), "{ns}");
        assert_eq!(e.stamp(3), s(r, "stamp3"), "{ns}");
        assert_eq!(e.stamp(5), s(r, "stamp5"), "{ns}");
        assert_eq!(e.to_string(), s(r, "stamp5"), "{ns}");
        assert_eq!(format!("{e:.9}"), s(r, "stamp9"), "{ns}");
        assert_eq!(e.restricted(3), s(r, "restricted3"), "{ns}");
        assert_eq!(e.url(3), s(r, "url3"), "{ns}");
        assert_eq!(e.short(3), s(r, "short3"), "{ns}");
        assert_eq!(e.time_of_day(3), s(r, "time3"), "{ns}");
        assert_eq!(e.time_of_day(5), s(r, "time5"), "{ns}");
        assert_eq!(e.clock(3), s(r, "clock3"), "{ns}");
        assert_eq!(e.clock(5), s(r, "clock5"), "{ns}");
        assert_eq!(e.mjd(0), s(r, "mjd0"), "{ns}");
        assert_eq!(e.mjd(3), s(r, "mjd3"), "{ns}");
        assert_eq!(e.mjd(5), s(r, "mjd5"), "{ns}");

        // Every parseable form names an interval that contains the instant.
        let day = NANOS_PER_DAY as i128;
        for (key, width) in [
            ("date", day),
            ("stamp3", day / 1_000),
            ("stamp5", day / 100_000),
            ("stamp9", day / 1_000_000_000),
            ("restricted3", day / 1_000),
            ("mjd0", day),
            ("mjd3", day / 1_000),
            ("mjd5", day / 100_000),
        ] {
            let p: Emt = s(r, key)
                .parse()
                .unwrap_or_else(|e| panic!("{}: {e}", s(r, key)));
            let diff = (e - p).as_nanos();
            assert!(
                (0..width).contains(&diff),
                "{} parses {diff} ns before {ns}",
                s(r, key)
            );
        }
        assert_eq!(Emt::parse(s(r, "url3")), Err(Error::Syntax));
        assert_eq!(Emt::parse_url(s(r, "url3")), Emt::parse(s(r, "stamp3")));
        let tod = parse_time_of_day(s(r, "time5")).unwrap();
        assert!(tod <= want.ns_of_day && want.ns_of_day - tod < NANOS_PER_DAY / 100_000);

        assert_eq!(e.unix_nanos_i64().is_some(), i64::try_from(ns).is_ok());
        if let Some(n) = e.unix_nanos_i64() {
            in_i64 += 1;
            assert_eq!(Emt::from_unix_nanos_i64(n), e);
        }
    }
    println!(
        "instants: {} of {} rows passed field-for-field, 0 skipped; {in_i64} fit i64 nanoseconds",
        rows.len(),
        rows.len()
    );
}

#[test]
fn parsing() {
    let v = vectors();
    for c in list(&v, "parse_ok", 29) {
        assert_eq!(
            Emt::parse(s(c, "input")).map(Emt::unix_nanos),
            Ok(big(c, "unix_ns")),
            "{c}"
        );
        assert_eq!(
            s(c, "input").parse::<Emt>().map(Emt::unix_nanos),
            Ok(big(c, "unix_ns"))
        );
    }
    for c in list(&v, "parse_bad", 41) {
        let input = c.as_str().unwrap();
        assert!(Emt::parse(input).is_err(), "accepted {input:?}");
    }
    for c in list(&v, "parse_url_ok", 3) {
        assert_eq!(
            Emt::parse_url(s(c, "input")).map(Emt::unix_nanos),
            Ok(big(c, "unix_ns")),
            "{c}"
        );
    }
    for c in list(&v, "time_ok", 9) {
        assert_eq!(
            parse_time_of_day(s(c, "input")),
            Ok(big(c, "ns_of_day") as u64),
            "{c}"
        );
    }
    for c in list(&v, "time_bad", 17) {
        let input = c.as_str().unwrap();
        assert_eq!(
            parse_time_of_day(input),
            Err(Error::Syntax),
            "accepted {input:?}"
        );
    }
}

#[test]
fn years_and_plus_years() {
    let v = vectors();
    for c in list(&v, "years", 863) {
        let y = int(c, "week_year") as i32;
        let length = int(c, "length") as u16;
        assert_eq!(year_start(y), Ok(int(c, "start_unix_day")), "{c}");
        assert_eq!(year_length(y), Ok(length), "{c}");
        assert_eq!(is_long_year(y), length == 371);
        let first = Emt::from_week_year_day(y, 0, 0).unwrap();
        assert_eq!(
            (first.unix_day(), first.weekday()),
            (int(c, "start_unix_day"), 0)
        );
        let last = Emt::from_week_year_day(y, length - 1, NANOS_PER_DAY - 1).unwrap();
        assert_eq!(
            (last.week_year(), last.day(), last.weekday()),
            (y, length - 1, 6)
        );
        assert_eq!(Emt::from_week_year_day(y, length, 0), Err(Error::Range));
    }
    for c in list(&v, "plus_years", 9) {
        let (y, d, n) = (
            int(c, "week_year") as i32,
            int(c, "day") as u16,
            int(c, "years") as i32,
        );
        let want = (
            int(c, "result_week_year") as i32,
            int(c, "result_day") as u16,
        );
        let clamped = c["clamped"].as_bool().unwrap();
        assert_eq!(
            plus_years(y, d, n, Overflow::Clamp),
            Ok((want.0, want.1, clamped)),
            "{c}"
        );
        let strict = plus_years(y, d, n, Overflow::Error);
        if clamped {
            assert_eq!(strict, Err(Error::NoSuchDay), "{c}");
        } else {
            assert_eq!(strict, Ok((want.0, want.1, false)), "{c}");
        }
        let tod = 46_137_600_000_000;
        let to = Emt::from_week_year_day(y, d, tod)
            .unwrap()
            .plus_years(n, Overflow::Clamp)
            .unwrap();
        assert_eq!(
            (to.week_year(), to.day(), to.ns_of_day()),
            (want.0, want.1, tod),
            "{c}"
        );
    }
}

#[test]
fn durations() {
    let v = vectors();
    for c in list(&v, "durations", 9) {
        let d = Duration::from_nanos(big(c, "ns"));
        assert_eq!(d.format(Unit::Days, 3).unwrap(), s(c, "d3"), "{c}");
        assert_eq!(d.to_string(), s(c, "d3"), "{c}");
        assert_eq!(d.format(Unit::Days, 6).unwrap(), s(c, "d6"), "{c}");
        assert_eq!(format!("{d:.6}"), s(c, "d6"), "{c}");
        assert_eq!(d.format(Unit::Millidays, 1).unwrap(), s(c, "md1"), "{c}");
        assert_eq!(d.format(Unit::Millidays, 0).unwrap(), s(c, "md0"), "{c}");
        assert_eq!(d.format(Unit::Microdays, 0).unwrap(), s(c, "ud0"), "{c}");
    }
}

/// The `roundtrip` section pins the parse rule of SPEC section 3: the earliest nanosecond
/// inside the named interval. From 14 digits up that is the original instant.
#[test]
fn roundtrip() {
    let v = vectors();
    for c in list(&v, "roundtrip", 407) {
        let e = Emt::from_unix_nanos(big(c, "unix_ns")).unwrap();
        for p in [12u8, 14, 18] {
            let want = Emt::from_unix_nanos(big(c, &format!("parsed{p}"))).unwrap();
            let (stamp, mjd) = (s(c, &format!("stamp{p}")), s(c, &format!("mjd{p}")));
            assert_eq!(e.stamp(p), stamp, "{c}");
            assert_eq!(e.mjd(p), mjd, "{c}");
            assert_eq!(Emt::parse(stamp), Ok(want), "{stamp}");
            assert_eq!(Emt::parse(mjd), Ok(want), "{mjd}");
            assert_eq!(want.stamp(p), stamp, "format(parse(s)) != s");
            assert_eq!(want.mjd(p), mjd, "format(parse(s)) != s");
            assert!(p < 14 || want == e, "{c}");
        }
        assert_eq!(e.time_of_day(18), s(c, "time18"), "{c}");
        assert_eq!(parse_time_of_day(s(c, "time18")), Ok(e.ns_of_day()), "{c}");
    }
}

#[test]
fn duration_parsing() {
    let v = vectors();
    for c in list(&v, "duration_ok", 27) {
        assert_eq!(
            Duration::parse(s(c, "input")).map(Duration::as_nanos),
            Ok(big(c, "ns")),
            "{c}"
        );
        assert_eq!(
            s(c, "input").parse::<Duration>().map(Duration::as_nanos),
            Ok(big(c, "ns")),
            "{c}"
        );
    }
    for c in list(&v, "duration_bad", 26) {
        let input = c.as_str().unwrap();
        assert_eq!(
            Duration::parse(input),
            Err(Error::Syntax),
            "accepted {input:?}"
        );
    }
}

#[test]
fn spoken_english() {
    let v = vectors();
    for c in list(&v, "spoken", 1000) {
        let md = int(c, "millidays") as u16;
        assert_eq!(spoken(md).unwrap(), s(c, "text"), "{c}");
        let e = Emt::from_unix_day(
            20_000,
            u64::from(md) * (NANOS_PER_DAY / 1_000) + 86_399_999_999,
        )
        .unwrap();
        assert_eq!(e.millidays(), md);
        assert_eq!(e.spoken(), s(c, "text"), "{c}");
    }
    assert_eq!(spoken(1000), Err(Error::Range));
    assert_eq!(spoken(u16::MAX), Err(Error::Range));
}

/// The `duration_roundtrip` section pins the draft-5 rule: parsing a duration returns
/// the smallest magnitude inside the interval its digits name.
#[test]
fn duration_roundtrip() {
    let v = vectors();
    for c in list(&v, "duration_roundtrip", 200) {
        let d = Duration::from_nanos(big(c, "ns"));
        for (key, unit, p) in [
            ("d18", Unit::Days, 18u8),
            ("d14", Unit::Days, 14),
            ("md15", Unit::Millidays, 15),
            ("ud12", Unit::Microdays, 12),
            ("d6", Unit::Days, 6),
        ] {
            let text = s(c, key);
            let want = Duration::from_nanos(big(c, &format!("parsed_{key}")));
            assert_eq!(d.format(unit, p).unwrap(), text, "{c}");
            assert_eq!(Duration::parse(text), Ok(want), "{text}");
            let again = want.format(unit, p).unwrap();
            assert!(
                again == text || text.strip_prefix('-') == Some(again.as_str()),
                "{text}"
            );
            assert!(
                key == "d6" || want == d,
                "{text} does not carry the duration exactly"
            );
        }
    }
}

fn opt_u8(v: &Value, key: &str) -> Option<u8> {
    if v[key].is_null() {
        None
    } else {
        Some(int(v, key) as u8)
    }
}

/// SPEC §3a: labels and every written-out style, and reading each back.
#[test]
fn words_section() {
    let v = vectors();
    let rows = list(&v, "words", 377);
    for c in rows {
        let y = int(c, "week_year") as i32;
        let day_text = s(c, "day");
        let day: u16 = day_text[day_text.len() - 3..].parse().unwrap();
        let l = labels(y, day).unwrap();
        assert_eq!(l.iso_week, int(c, "iso_week") as u8, "{c}");
        assert_eq!(l.iso_weekday, int(c, "iso_weekday") as u8, "{c}");
        assert_eq!(l.quarter_number, opt_u8(c, "quarter_number"), "{c}");
        assert_eq!(l.week_of_quarter, opt_u8(c, "week_of_quarter"), "{c}");
        assert_eq!(l.weekday_name, s(c, "weekday_name"), "{c}");
        assert_eq!(l.leap_week, c["leap_week"].as_bool().unwrap(), "{c}");
        let e = Emt::from_week_year_day(y, day, 12_345).unwrap();
        assert_eq!(e.labels(), l);
        for (key, style) in [
            ("day", WordStyle::Day),
            ("quarter", WordStyle::Quarter),
            ("season", WordStyle::Season),
            ("year", WordStyle::Year),
            ("week", WordStyle::Week),
            ("display", WordStyle::Display),
        ] {
            assert_eq!(words(y, day, style).unwrap(), s(c, key), "{key} {c}");
            assert_eq!(e.words(style), s(c, key), "{key} {c}");
            if key != "display" {
                assert_eq!(parse_words(s(c, key)), Ok((y, day)), "{}", s(c, key));
            }
        }
        if s(c, "season").contains(" of Fall ") {
            let autumn = s(c, "season").replace(" of Fall ", " of Autumn ");
            assert_eq!(parse_words(&autumn), Ok((y, day)), "{autumn}");
        }
    }
    assert_eq!(words(2025, 364, WordStyle::Day), Err(Error::Range));
    println!(
        "words: {} of {} rows pass in all six styles",
        rows.len(),
        rows.len()
    );
}

#[test]
fn words_bad_section() {
    let v = vectors();
    for c in list(&v, "words_bad", 17) {
        let input = c.as_str().unwrap();
        assert!(parse_words(input).is_err(), "accepted {input:?}");
    }
}

#[test]
fn recurrences() {
    let v = vectors();
    for c in list(&v, "recur_quarter", 60) {
        assert_eq!(
            nth_weekday_of_quarter(
                int(c, "week_year") as i32,
                int(c, "quarter_number") as u8,
                int(c, "n") as i8,
                int(c, "iso_weekday") as u8
            ),
            Ok(int(c, "day") as u16),
            "{c}"
        );
    }
    for c in list(&v, "recur_year", 25) {
        assert_eq!(
            nth_weekday_of_year(
                int(c, "week_year") as i32,
                int(c, "n") as i8,
                int(c, "iso_weekday") as u8
            ),
            Ok(int(c, "day") as u16),
            "{c}"
        );
    }
    for c in list(&v, "next_quarterly", 60) {
        let after = Emt::from_unix_nanos(big(c, "after_unix_ns")).unwrap();
        assert_eq!(
            after
                .next_quarterly(int(c, "n") as i8, int(c, "iso_weekday") as u8)
                .map(Emt::unix_nanos),
            Ok(big(c, "next_unix_ns")),
            "{c}"
        );
    }
}

/// SPEC §3b: the five unit constants.
#[test]
fn units() {
    let v = vectors();
    for c in list(&v, "units", 5) {
        let (konst, dur, unit) = match s(c, "name") {
            "DAY" => (earthmetrictime::DAY, Duration::DAY, Unit::Days),
            "DECIDAY" => (earthmetrictime::DECIDAY, Duration::DECIDAY, Unit::Decidays),
            "CENTIDAY" => (
                earthmetrictime::CENTIDAY,
                Duration::CENTIDAY,
                Unit::Centidays,
            ),
            "MILLIDAY" => (
                earthmetrictime::MILLIDAY,
                Duration::MILLIDAY,
                Unit::Millidays,
            ),
            "MICRODAY" => (
                earthmetrictime::MICRODAY,
                Duration::MICRODAY,
                Unit::Microdays,
            ),
            other => panic!("unknown unit {other}"),
        };
        assert_eq!(i128::from(konst), big(c, "ns"), "{c}");
        assert_eq!(dur.as_nanos(), big(c, "ns"), "{c}");
        assert_eq!(unit.duration(), dur, "{c}");
        assert_eq!(unit.symbol(), s(c, "symbol"), "{c}");
    }
}

/// Formatting and parsing in decidays and centidays.
#[test]
fn duration_units() {
    let v = vectors();
    for c in list(&v, "duration_units", 52) {
        let d = Duration::from_nanos(big(c, "ns"));
        for (key, unit, p) in [
            ("dd0", Unit::Decidays, 0u8),
            ("dd3", Unit::Decidays, 3),
            ("dd13", Unit::Decidays, 13),
            ("cd0", Unit::Centidays, 0),
            ("cd2", Unit::Centidays, 2),
            ("cd12", Unit::Centidays, 12),
        ] {
            let text = s(c, key);
            assert_eq!(d.format(unit, p).unwrap(), text, "{key} {c}");
            assert_eq!(
                Duration::parse(text).map(Duration::as_nanos),
                Ok(big(c, &format!("parsed_{key}"))),
                "{text}"
            );
        }
    }
}

/// SPEC §3b: durations in words, both styles, auto and explicit units.
#[test]
fn duration_words() {
    let v = vectors();
    let rows = list(&v, "duration_words", 50);
    for c in rows {
        let d = Duration::from_nanos(big(c, "ns"));
        for (key, unit, style, p) in [
            ("auto_short", None, DurationStyle::Short, 0u8),
            ("auto_formal", None, DurationStyle::Formal, 0),
            ("short_cd0", Some(Unit::Centidays), DurationStyle::Short, 0),
            (
                "formal_cd0",
                Some(Unit::Centidays),
                DurationStyle::Formal,
                0,
            ),
            ("short_cd2", Some(Unit::Centidays), DurationStyle::Short, 2),
            (
                "formal_cd2",
                Some(Unit::Centidays),
                DurationStyle::Formal,
                2,
            ),
            ("short_dd1", Some(Unit::Decidays), DurationStyle::Short, 1),
            ("formal_dd1", Some(Unit::Decidays), DurationStyle::Formal, 1),
            ("short_d3", Some(Unit::Days), DurationStyle::Short, 3),
            ("formal_d3", Some(Unit::Days), DurationStyle::Formal, 3),
            ("short_md0", Some(Unit::Millidays), DurationStyle::Short, 0),
            (
                "formal_md0",
                Some(Unit::Millidays),
                DurationStyle::Formal,
                0,
            ),
            ("short_ud0", Some(Unit::Microdays), DurationStyle::Short, 0),
            (
                "formal_ud0",
                Some(Unit::Microdays),
                DurationStyle::Formal,
                0,
            ),
        ] {
            let text = s(c, key);
            assert_eq!(d.words(unit, style, p).unwrap(), text, "{key} {c}");
            // Every written form reads back to the earliest duration of its interval.
            let back = Duration::parse_words(text).unwrap_or_else(|e| panic!("{text}: {e}"));
            assert_eq!(
                back.words(unit.or(Some(d.auto_unit())), style, p).unwrap(),
                text
            );
        }
    }
    assert_eq!(
        Duration::ZERO.words(None, DurationStyle::Short, 19),
        Err(Error::Precision)
    );
}

#[test]
fn duration_words_parsing() {
    let v = vectors();
    for c in list(&v, "duration_words_ok", 19) {
        assert_eq!(
            Duration::parse_words(s(c, "input")).map(Duration::as_nanos),
            Ok(big(c, "ns")),
            "{c}"
        );
    }
    for c in list(&v, "duration_words_bad", 24) {
        let input = c.as_str().unwrap();
        assert!(Duration::parse_words(input).is_err(), "accepted {input:?}");
    }
}

/// SPEC §3a (draft 7): four-week moons.
#[test]
fn moons() {
    let v = vectors();
    for c in list(&v, "moons", 377) {
        let (y, day) = (int(c, "week_year") as i32, int(c, "day") as u16);
        let l = labels(y, day).unwrap();
        assert_eq!(l.moon, opt_u8(c, "moon"), "{c}");
        assert_eq!(l.day_of_moon, opt_u8(c, "day_of_moon"), "{c}");
        assert_eq!(
            words(y, day, WordStyle::Moon).unwrap(),
            s(c, "words"),
            "{c}"
        );
        assert_eq!(parse_words(s(c, "words")), Ok((y, day)), "{c}");
    }
    for c in list(&v, "moons_bad", 14) {
        let input = c.as_str().unwrap();
        assert!(parse_words(input).is_err(), "accepted {input:?}");
    }
}
