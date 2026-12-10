use earthmetrictime::db::UnixNanos;
use earthmetrictime::Emt;
use earthmetrictime_dbtests::*;
use sqlx::{Connection, Row};

#[tokio::test(flavor = "current_thread")]
async fn sqlx_postgres() -> Result<(), Box<dyn std::error::Error>> {
    let Some(url) = database_url() else {
        return Ok(());
    };
    let mut conn = sqlx::PgConnection::connect(&url).await?;
    sqlx::query("create temp table emt_sqlx (n int primary key, tz timestamptz, ts timestamp, ns bigint, stamp text)")
        .execute(&mut conn)
        .await?;

    let all = vector_instants();
    let (mut stored, mut out_of_range, mut exact) = (0, 0, 0);
    for (n, (e, ..)) in all.iter().enumerate() {
        let nanos = e.unix_nanos_i64().map(|_| UnixNanos(*e));
        let result = sqlx::query("insert into emt_sqlx values ($1, $2, $3, $4, $5)")
            .bind(n as i32)
            .bind(*e)
            .bind(*e)
            .bind(nanos)
            .bind(e.stamp(18).to_string())
            .execute(&mut conn)
            .await;
        if *e < postgres_min() {
            assert!(result.is_err(), "PostgreSQL accepted {e}, before its range");
            out_of_range += 1;
        } else {
            result?;
            stored += 1;
            exact += usize::from(nanos.is_some());
        }
    }
    // A value outside int64 nanoseconds is refused by the encoder, not saturated.
    let far = Emt::parse("3000@000")?;
    assert!(sqlx::query("select $1::bigint")
        .bind(UnixNanos(far))
        .fetch_one(&mut conn)
        .await
        .is_err());

    let rows = sqlx::query(
        "select n, tz, ts, ns, stamp, to_char(tz at time zone 'UTC', 'IYYY IW ID') as iso from emt_sqlx order by tz, n",
    )
    .fetch_all(&mut conn)
    .await?;
    assert_eq!(rows.len(), stored);
    let (mut previous, mut iso_checked) = (Emt::MIN, 0);
    for row in rows {
        let n: i32 = row.try_get("n")?;
        let (want, week_year, week, weekday) = all[n as usize];
        let tz: Emt = row.try_get("tz")?;
        let ts: Emt = row.try_get("ts")?;
        let ns: Option<UnixNanos> = row.try_get("ns")?;
        let stamp: String = row.try_get("stamp")?;
        assert_eq!(
            (tz, ts),
            (floor_micros(want), floor_micros(want)),
            "row {n}"
        );
        assert_eq!(
            ns.map(|x| x.0),
            want.unix_nanos_i64().map(|_| want),
            "row {n}"
        );
        assert_eq!(Emt::parse(&stamp)?, want);
        assert!(
            tz >= previous,
            "ORDER BY disagrees with Emt ordering at row {n}"
        );
        previous = tz;
        // PostgreSQL's own ISO 8601 week calendar (it prints AD years only).
        if week_year >= 1 {
            let iso: String = row.try_get("iso")?;
            assert_eq!(
                iso,
                format!("{week_year:04} {:02} {}", week + 1, weekday + 1),
                "row {n}"
            );
            iso_checked += 1;
        }
    }
    println!(
        "sqlx/PostgreSQL: {stored} of {} vector instants stored and read back; {out_of_range} before PostgreSQL's range rejected; {exact} exact through BIGINT; {iso_checked} agree with PostgreSQL's ISO week",
        all.len()
    );
    assert!(stored + out_of_range == all.len() && stored > 6000);

    // NULL, arrays, and comparison done by the server.
    let t = Emt::parse("2026@346.534")?;
    let row = sqlx::query("select null::timestamptz as a, $1::timestamptz > $2::timestamptz as b, $3::timestamptz[] as c")
        .bind(t)
        .bind(t.checked_add_days(-1).unwrap())
        .bind(vec![t, t.checked_add_days(1).unwrap()])
        .fetch_one(&mut conn)
        .await?;
    assert_eq!(row.try_get::<Option<Emt>, _>("a")?, None);
    assert!(row.try_get::<bool, _>("b")?);
    assert_eq!(
        row.try_get::<Vec<Emt>, _>("c")?,
        vec![t, t.checked_add_days(1).unwrap()]
    );
    Ok(())
}

#[tokio::test(flavor = "current_thread")]
async fn sqlx_sqlite() -> Result<(), Box<dyn std::error::Error>> {
    // SQLite needs no server: an in-memory database.
    let mut conn = sqlx::SqliteConnection::connect("sqlite::memory:").await?;
    sqlx::query("create table emt_rows (n integer primary key, at datetime, ns integer)")
        .execute(&mut conn)
        .await?;
    let all = vector_instants();
    let mut tx = conn.begin().await?;
    for (n, (e, ..)) in all.iter().enumerate() {
        sqlx::query("insert into emt_rows values (?, ?, ?)")
            .bind(n as i64)
            .bind(*e)
            .bind(e.unix_nanos_i64().map(|_| UnixNanos(*e)))
            .execute(&mut *tx)
            .await?;
    }
    tx.commit().await?;
    let rows = sqlx::query("select n, at, ns, typeof(at) as kind from emt_rows")
        .fetch_all(&mut conn)
        .await?;
    let (mut exact_text, mut exact_int) = (0, 0);
    for row in &rows {
        let n: i64 = row.try_get("n")?;
        let want = all[n as usize].0;
        let at: Emt = row.try_get("at")?;
        assert_eq!(at, want, "row {n}: SQLite text timestamp is not exact");
        assert_eq!(row.try_get::<String, _>("kind")?, "text");
        exact_text += 1;
        let ns: Option<UnixNanos> = row.try_get("ns")?;
        assert_eq!(ns.map(|x| x.0), want.unix_nanos_i64().map(|_| want));
        exact_int += usize::from(ns.is_some());
    }
    println!("sqlx/SQLite: {exact_text} of {} vector instants exact as text timestamps; {exact_int} exact as INTEGER nanoseconds", all.len());
    assert_eq!(exact_text, all.len());
    Ok(())
}
