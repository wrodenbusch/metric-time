//! Adapter tests. Each block runs only when its feature is enabled
//! (`cargo test --all-features` runs them all).

#[allow(unused_imports)]
use earthmetrictime::{Duration, Emt, Error};

/// The instants of the shared vectors, with their expected week-year, week and weekday.
#[allow(dead_code)]
fn vector_instants() -> Vec<(Emt, i64, i64, i64)> {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/tests/data/vectors.json");
    let v: serde_json::Value =
        serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    v["instants"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| {
            let ns: i128 = r["unix_ns"].as_str().unwrap().parse().unwrap();
            (
                Emt::from_unix_nanos(ns).unwrap(),
                r["week_year"].as_i64().unwrap(),
                r["week"].as_i64().unwrap(),
                r["weekday"].as_i64().unwrap(),
            )
        })
        .collect()
}

#[cfg(feature = "std")]
#[test]
fn system_time() {
    use std::time::{Duration as StdDuration, SystemTime, UNIX_EPOCH};
    let t = Emt::parse("2026@346.534").unwrap();
    let st = SystemTime::try_from(t).unwrap();
    assert_eq!(
        st,
        UNIX_EPOCH + StdDuration::from_nanos(1_796_906_937_600_000_000)
    );
    assert_eq!(Emt::try_from(st), Ok(t));
    // 100 ns, not 1 ns: SystemTime on Windows counts in 100 ns steps and would drop a single
    // nanosecond before this library ever saw it.
    let before = UNIX_EPOCH - StdDuration::new(86_400, 100);
    let e = Emt::try_from(before).unwrap();
    assert_eq!(e.unix_nanos(), -86_400_000_000_100);
    assert_eq!(SystemTime::try_from(e), Ok(before));
    // Whether Emt::MAX fits is platform-dependent (it does on Linux); it must not panic.
    let _ = SystemTime::try_from(Emt::MAX);
    let _ = SystemTime::try_from(Emt::MIN);
    let now = Emt::now();
    assert!(
        now > t.checked_add_days(-400).unwrap(),
        "the clock reads {now}"
    );
    let (mut ok, mut skipped) = (0, 0);
    for (e, ..) in vector_instants() {
        match SystemTime::try_from(e) {
            Ok(st) => {
                // Windows keeps SystemTime in 100 ns steps, so the conversion there cannot be
                // exact for most rows; it must come back within one step.
                #[cfg(windows)]
                {
                    let back = Emt::try_from(st).unwrap();
                    assert!(
                        (back.unix_nanos() - e.unix_nanos()).abs() < 100,
                        "{e} came back as {back}"
                    );
                }
                #[cfg(not(windows))]
                assert_eq!(Emt::try_from(st), Ok(e));
                ok += 1;
            }
            Err(_) => skipped += 1,
        }
    }
    println!("SystemTime: {ok} vector instants round-tripped, {skipped} outside its range");
    assert!(ok >= 5297);
}

#[cfg(feature = "chrono")]
#[test]
fn chrono() {
    use chrono::{DateTime, Datelike, FixedOffset, TimeZone, Utc};
    let t = Emt::parse("2026@346.534").unwrap();
    let dt = DateTime::<Utc>::try_from(t).unwrap();
    use chrono::Timelike;
    assert_eq!(
        (
            dt.year(),
            dt.month(),
            dt.day(),
            dt.hour(),
            dt.minute(),
            dt.second(),
            dt.nanosecond()
        ),
        (2026, 12, 10, 12, 48, 57, 600_000_000)
    );
    assert_eq!(Emt::from(dt), t);
    let tokyo = FixedOffset::east_opt(9 * 3600)
        .unwrap()
        .from_utc_datetime(&dt.naive_utc());
    assert_eq!(Emt::from(tokyo), t, "the time zone is irrelevant");
    assert_eq!(
        Emt::from(Utc.with_ymd_and_hms(2027, 1, 1, 0, 0, 0).unwrap()).date(),
        "2026@368"
    );
    assert_eq!(DateTime::<Utc>::try_from(Emt::MAX), Err(Error::Range));
    assert_eq!(
        Emt::from(DateTime::<Utc>::MIN_UTC).week_year(),
        DateTime::<Utc>::MIN_UTC.iso_week().year()
    );
    let (mut ok, mut skipped) = (0, 0);
    for (e, week_year, week, weekday) in vector_instants() {
        match DateTime::<Utc>::try_from(e) {
            Ok(dt) => {
                assert_eq!(Emt::from(dt), e);
                // chrono's own ISO week arithmetic is an independent check.
                assert_eq!(i64::from(dt.iso_week().year()), week_year, "{e}");
                assert_eq!(i64::from(dt.iso_week().week()), week + 1, "{e}");
                assert_eq!(
                    i64::from(dt.weekday().num_days_from_monday()),
                    weekday,
                    "{e}"
                );
                ok += 1;
            }
            Err(_) => skipped += 1,
        }
    }
    println!("chrono: {ok} vector instants round-tripped and ISO-week checked, {skipped} outside its range");
    assert_eq!((ok, skipped), (6576, 0));
}

#[cfg(feature = "time")]
#[test]
fn time() {
    use time::{OffsetDateTime, UtcOffset};
    let t = Emt::parse("2026@346.534").unwrap();
    let odt = OffsetDateTime::try_from(t).unwrap();
    assert_eq!(
        (
            odt.year(),
            odt.ordinal(),
            odt.hour(),
            odt.minute(),
            odt.second()
        ),
        (2026, 344, 12, 48, 57)
    );
    assert_eq!(odt.offset(), UtcOffset::UTC);
    assert_eq!(Emt::from(odt), t);
    assert_eq!(
        Emt::from(odt.to_offset(UtcOffset::from_hms(-7, 0, 0).unwrap())),
        t
    );
    assert_eq!(OffsetDateTime::try_from(Emt::MAX), Err(Error::Range));
    let (mut ok, mut skipped) = (0, 0);
    for (e, week_year, week, weekday) in vector_instants() {
        match OffsetDateTime::try_from(e) {
            Ok(odt) => {
                assert_eq!(Emt::from(odt), e);
                let (y, w, wd) = odt.to_iso_week_date();
                assert_eq!(
                    (
                        i64::from(y),
                        i64::from(w),
                        i64::from(wd.number_days_from_monday())
                    ),
                    (week_year, week + 1, weekday),
                    "{e}"
                );
                ok += 1;
            }
            Err(_) => skipped += 1,
        }
    }
    println!("time: {ok} vector instants round-tripped and ISO-week checked, {skipped} outside its range");
    assert!(ok > 5000 && ok + skipped == 6576);
}

#[cfg(feature = "jiff")]
#[test]
fn jiff() {
    use jiff::{tz::Offset, Timestamp};
    let t = Emt::parse("2026@346.534").unwrap();
    let ts = Timestamp::try_from(t).unwrap();
    assert_eq!(ts.to_string(), "2026-12-10T12:48:57.6Z");
    assert_eq!(Emt::from(ts), t);
    assert_eq!(Timestamp::try_from(Emt::MAX), Err(Error::Range));
    assert!(Emt::from(Timestamp::MIN) < Emt::from(Timestamp::MAX));
    let (mut ok, mut skipped) = (0, 0);
    for (e, week_year, week, weekday) in vector_instants() {
        match Timestamp::try_from(e) {
            Ok(ts) => {
                assert_eq!(Emt::from(ts), e);
                let iso = Offset::UTC.to_datetime(ts).date().iso_week_date();
                assert_eq!(
                    (
                        i64::from(iso.year()),
                        i64::from(iso.week()),
                        i64::from(iso.weekday().to_monday_zero_offset())
                    ),
                    (week_year, week + 1, weekday),
                    "{e}"
                );
                ok += 1;
            }
            Err(_) => skipped += 1,
        }
    }
    println!("jiff: {ok} vector instants round-tripped and ISO-week checked, {skipped} outside its range");
    assert!(ok > 5000 && ok + skipped == 6576);
}

#[cfg(feature = "serde")]
#[test]
fn serde() {
    #[derive(serde::Serialize, serde::Deserialize, PartialEq, Debug)]
    struct Event {
        at: Emt,
        #[serde(with = "earthmetrictime::serde::unix_nanos")]
        exact: Emt,
        took: Duration,
        maybe: Option<Emt>,
    }
    let t = Emt::parse("2026@346.534").unwrap();
    let event = Event {
        at: t,
        exact: t,
        took: Duration::from_millidays(-62),
        maybe: None,
    };
    let json = serde_json::to_string(&event).unwrap();
    assert_eq!(
        json,
        r#"{"at":"2026@346.534000000000000000","exact":"1796906937600000000","took":"-5356800000000","maybe":null}"#
    );
    assert_eq!(serde_json::from_str::<Event>(&json).unwrap(), event);
    assert_eq!(
        serde_json::from_str::<Emt>(r#""2026emt346.534""#).unwrap(),
        t
    );
    assert_eq!(serde_json::from_str::<Emt>(r#""mjd61384.534""#).unwrap(), t);
    for bad in [
        r#""@346.534""#,
        r#""2025@364""#,
        "61384.534",
        r#"" 2026@346""#,
        "null",
        r#""2026%40346""#,
    ] {
        assert!(serde_json::from_str::<Emt>(bad).is_err(), "{bad}");
    }
    for bad in [
        r#""1.5""#, r#""+5""#, r#""05""#, r#""-0""#, r#""""#, "5", r#""1e3""#,
    ] {
        assert!(serde_json::from_str::<Duration>(bad).is_err(), "{bad}");
    }
    // An 18-digit stamp carries the instant exactly.
    let mut total = 0;
    for (e, ..) in vector_instants() {
        let event = Event {
            at: e,
            exact: e,
            took: e - t,
            maybe: Some(e),
        };
        let back: Event = serde_json::from_str(&serde_json::to_string(&event).unwrap()).unwrap();
        assert_eq!(back, event);
        total += 1;
    }
    println!("serde: {total} vector instants round-trip exactly as stamp strings");
}
