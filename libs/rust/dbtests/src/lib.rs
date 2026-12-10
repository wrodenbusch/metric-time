//! Shared helpers for the database integration tests.

use earthmetrictime::Emt;

/// The instants of the shared vectors with their expected week-year, week and weekday.
pub fn vector_instants() -> Vec<(Emt, i64, i64, i64)> {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../../vectors/vectors.json");
    let v: serde_json::Value =
        serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    let rows: Vec<_> = v["instants"]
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
        .collect();
    assert_eq!(rows.len(), 6576);
    rows
}

/// What a PostgreSQL timestamp can hold of an instant: whole microseconds, floored.
pub fn floor_micros(e: Emt) -> Emt {
    let ns = e.unix_nanos();
    Emt::from_unix_nanos(ns - ns.rem_euclid(1_000)).unwrap()
}

/// The PostgreSQL to test against, or `None` (with a loud message) if it is not configured.
pub fn database_url() -> Option<String> {
    match std::env::var("EMT_TEST_DATABASE_URL") {
        Ok(url) if !url.is_empty() => Some(url),
        _ => {
            eprintln!(
                "EMT_TEST_DATABASE_URL is not set: the PostgreSQL integration tests did NOT run"
            );
            None
        }
    }
}

/// The earliest instant PostgreSQL's timestamp types can hold (4713 BC).
pub fn postgres_min() -> Emt {
    // 4713-01-01 BC proleptic Gregorian is Julian Day 38 (PostgreSQL's limit is JD 0,
    // 4714-11-24 BC); MJD = JD - 2400000.5.
    Emt::parse("mjd-2400000.5").unwrap()
}
