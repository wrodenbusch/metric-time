use diesel::prelude::*;
use earthmetrictime::db::UnixNanos;
use earthmetrictime::Emt;
use earthmetrictime_dbtests::*;

diesel::table! {
    emt_diesel (n) {
        n -> Integer,
        tz -> Timestamptz,
        ts -> Timestamp,
        ns -> Nullable<BigInt>,
    }
}

#[derive(Queryable, Insertable, Debug, PartialEq)]
#[diesel(table_name = emt_diesel)]
struct Row {
    n: i32,
    tz: Emt,
    ts: Emt,
    ns: Option<UnixNanos>,
}

#[test]
fn diesel_postgres() -> Result<(), Box<dyn std::error::Error>> {
    let Some(url) = database_url() else {
        return Ok(());
    };
    let mut conn = PgConnection::establish(&url)?;
    diesel::sql_query("create temp table emt_diesel (n int primary key, tz timestamptz not null, ts timestamp not null, ns bigint)")
        .execute(&mut conn)?;

    let all = vector_instants();
    let (mut stored, mut out_of_range, mut exact) = (0usize, 0, 0);
    for (n, (e, ..)) in all.iter().enumerate() {
        let row = Row {
            n: n as i32,
            tz: *e,
            ts: *e,
            ns: e.unix_nanos_i64().map(|_| UnixNanos(*e)),
        };
        let result = diesel::insert_into(emt_diesel::table)
            .values(&row)
            .execute(&mut conn);
        if *e < postgres_min() {
            assert!(result.is_err(), "PostgreSQL accepted {e}, before its range");
            out_of_range += 1;
        } else {
            result?;
            stored += 1;
            exact += usize::from(row.ns.is_some());
        }
    }
    let rows: Vec<Row> = emt_diesel::table
        .order((emt_diesel::tz, emt_diesel::n))
        .load(&mut conn)?;
    assert_eq!(rows.len(), stored);
    let mut previous = Emt::MIN;
    for row in &rows {
        let want = all[row.n as usize].0;
        assert_eq!(
            (row.tz, row.ts),
            (floor_micros(want), floor_micros(want)),
            "row {}",
            row.n
        );
        assert_eq!(row.ns.map(|x| x.0), want.unix_nanos_i64().map(|_| want));
        assert!(row.tz >= previous);
        previous = row.tz;
    }
    println!(
        "diesel/PostgreSQL: {stored} of {} vector instants stored and read back; {out_of_range} before PostgreSQL's range rejected; {exact} exact through BIGINT",
        all.len()
    );
    assert!(stored + out_of_range == all.len() && stored > 6000);

    // Filtering by an instant in the query builder, and refusing what BIGINT cannot hold.
    let t = Emt::parse("2026@346.534")?;
    let later: i64 = emt_diesel::table
        .filter(emt_diesel::tz.gt(t))
        .count()
        .get_result(&mut conn)?;
    let direct = all
        .iter()
        .filter(|(e, ..)| floor_micros(*e) > t && *e >= postgres_min())
        .count() as i64;
    assert_eq!(later, direct);
    let far = Emt::parse("3000@000")?;
    let bad = Row {
        n: -1,
        tz: far,
        ts: far,
        ns: Some(UnixNanos(far)),
    };
    assert!(diesel::insert_into(emt_diesel::table)
        .values(&bad)
        .execute(&mut conn)
        .is_err());
    Ok(())
}
