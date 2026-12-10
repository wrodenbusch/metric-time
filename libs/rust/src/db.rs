//! Database type mappings (features `sqlx09-postgres`, `sqlx09-sqlite`, `diesel-postgres`).
//!
//! An [`Emt`] is stored as the database's **native timestamp**, so that the column
//! sorts, compares and indexes as a time and other tools can read it:
//!
//! | backend | column | resolution kept |
//! |---|---|---|
//! | PostgreSQL (`sqlx`, `diesel`) | `TIMESTAMPTZ` (also `TIMESTAMP`, read as UTC) | microseconds; the rest is floored |
//!
//! With `sqlx` an `Emt` is always *sent* as `TIMESTAMPTZ`. Prefer `TIMESTAMPTZ` columns:
//! if you bind one into a `TIMESTAMP` column the server converts it using the session's
//! time zone, which is only the same instant when that zone is UTC. (`diesel` knows the
//! column type and writes UTC in both cases.)
//!
//! | backend | column | resolution kept |
//! |---|---|---|
//! | SQLite (`sqlx`) | `TEXT`/`DATETIME` in RFC 3339, as sqlx stores `chrono` values | nanoseconds |
//!
//! Where the nanosecond matters on PostgreSQL, wrap the value in [`UnixNanos`], which is
//! stored as a `BIGINT` of nanoseconds since the Unix epoch: exact, for instants from
//! 1677 to 2262 (an error outside that range, never a saturated value).
//!
//! Machine data stays in native types; if people read the table, store the stamp
//! (`emt.stamp(3)`) in a text column beside it (SPEC section 4.3).

use crate::{Emt, Error};

/// An [`Emt`] stored as a `BIGINT` of nanoseconds since the Unix epoch. Exact.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
#[cfg_attr(
    feature = "diesel-postgres",
    derive(diesel::expression::AsExpression, diesel::deserialize::FromSqlRow)
)]
#[cfg_attr(feature = "diesel-postgres", diesel(sql_type = diesel::sql_types::BigInt))]
pub struct UnixNanos(pub Emt);

impl UnixNanos {
    fn to_i64(self) -> Result<i64, Error> {
        self.0.unix_nanos_i64().ok_or(Error::Range)
    }
}

impl From<Emt> for UnixNanos {
    fn from(e: Emt) -> Self {
        UnixNanos(e)
    }
}

impl From<UnixNanos> for Emt {
    fn from(n: UnixNanos) -> Self {
        n.0
    }
}

/// The instant floored to a whole microsecond: what a PostgreSQL timestamp can hold.
#[allow(dead_code)]
fn floor_to_micros(e: Emt) -> Emt {
    let ns = e.unix_nanos();
    Emt::from_unix_nanos(ns - ns.rem_euclid(1_000)).unwrap_or(e)
}

#[cfg(any(feature = "sqlx09-postgres", feature = "sqlx09-sqlite"))]
mod sqlx_impls {
    use super::*;
    use chrono::{DateTime, NaiveDateTime, Utc};
    use sqlx::encode::IsNull;
    use sqlx::error::BoxDynError;
    use sqlx::{Database, Decode, Encode, Type, ValueRef};

    /// Implements the sqlx traits for one backend by delegating to that backend's own
    /// `chrono::DateTime<Utc>` and `i64` support, so text and binary protocols, arrays
    /// and special values behave exactly as sqlx's native types do.
    macro_rules! backend {
        ($db:ty) => {
            impl Type<$db> for Emt {
                fn type_info() -> <$db as Database>::TypeInfo {
                    <DateTime<Utc> as Type<$db>>::type_info()
                }
                fn compatible(ty: &<$db as Database>::TypeInfo) -> bool {
                    <DateTime<Utc> as Type<$db>>::compatible(ty)
                        || <NaiveDateTime as Type<$db>>::compatible(ty)
                }
            }

            impl<'q> Encode<'q, $db> for Emt {
                fn encode_by_ref(
                    &self,
                    buf: &mut <$db as Database>::ArgumentBuffer,
                ) -> Result<IsNull, BoxDynError> {
                    // Floor first: the backend would otherwise truncate toward its own epoch.
                    let dt = DateTime::<Utc>::try_from(to_backend_resolution::<$db>(*self))?;
                    <DateTime<Utc> as Encode<'q, $db>>::encode(dt, buf)
                }
            }

            impl<'r> Decode<'r, $db> for Emt {
                fn decode(value: <$db as Database>::ValueRef<'r>) -> Result<Self, BoxDynError> {
                    // A column without a time zone (PostgreSQL TIMESTAMP) is read as UTC.
                    let naive_only = {
                        let ty = value.type_info();
                        !<DateTime<Utc> as Type<$db>>::compatible(&ty)
                    };
                    if naive_only {
                        let naive = <NaiveDateTime as Decode<'r, $db>>::decode(value)?;
                        return Ok(Emt::from(naive.and_utc()));
                    }
                    Ok(Emt::from(<DateTime<Utc> as Decode<'r, $db>>::decode(
                        value,
                    )?))
                }
            }

            impl Type<$db> for UnixNanos {
                fn type_info() -> <$db as Database>::TypeInfo {
                    <i64 as Type<$db>>::type_info()
                }
                fn compatible(ty: &<$db as Database>::TypeInfo) -> bool {
                    <i64 as Type<$db>>::compatible(ty)
                }
            }

            impl<'q> Encode<'q, $db> for UnixNanos {
                fn encode_by_ref(
                    &self,
                    buf: &mut <$db as Database>::ArgumentBuffer,
                ) -> Result<IsNull, BoxDynError> {
                    <i64 as Encode<'q, $db>>::encode(self.to_i64()?, buf)
                }
            }

            impl<'r> Decode<'r, $db> for UnixNanos {
                fn decode(value: <$db as Database>::ValueRef<'r>) -> Result<Self, BoxDynError> {
                    Ok(UnixNanos(Emt::from_unix_nanos_i64(<i64 as Decode<
                        'r,
                        $db,
                    >>::decode(
                        value
                    )?)))
                }
            }
        };
    }

    /// PostgreSQL keeps microseconds; SQLite's text form keeps nanoseconds.
    fn to_backend_resolution<DB: Database>(e: Emt) -> Emt {
        if DB::NAME == "PostgreSQL" {
            floor_to_micros(e)
        } else {
            e
        }
    }

    #[cfg(feature = "sqlx09-postgres")]
    backend!(sqlx::Postgres);
    #[cfg(feature = "sqlx09-postgres")]
    impl sqlx::postgres::PgHasArrayType for Emt {
        fn array_type_info() -> sqlx::postgres::PgTypeInfo {
            <DateTime<Utc> as sqlx::postgres::PgHasArrayType>::array_type_info()
        }
    }

    #[cfg(feature = "sqlx09-sqlite")]
    backend!(sqlx::Sqlite);
}

#[cfg(feature = "diesel-postgres")]
mod diesel_impls {
    use super::*;
    use diesel::deserialize::{self, FromSql};
    use diesel::pg::data_types::PgTimestamp;
    use diesel::pg::{Pg, PgValue};
    use diesel::serialize::{self, Output, ToSql};
    use diesel::sql_types::{BigInt, Timestamp, Timestamptz};

    /// Microseconds from the Unix epoch to PostgreSQL's epoch, 2000-01-01T00:00:00Z.
    const PG_EPOCH_MICROS: i128 = 946_684_800_000_000;

    fn to_pg(e: Emt) -> Result<PgTimestamp, Error> {
        let micros = e.unix_nanos().div_euclid(1_000) - PG_EPOCH_MICROS; // floor, not truncation
        i64::try_from(micros)
            .map(PgTimestamp)
            .map_err(|_| Error::Range)
    }

    fn from_pg(t: PgTimestamp) -> Result<Emt, Error> {
        Emt::from_unix_nanos((i128::from(t.0) + PG_EPOCH_MICROS) * 1_000)
    }

    impl ToSql<Timestamptz, Pg> for Emt {
        fn to_sql<'b>(&'b self, out: &mut Output<'b, '_, Pg>) -> serialize::Result {
            <PgTimestamp as ToSql<Timestamptz, Pg>>::to_sql(&to_pg(*self)?, &mut out.reborrow())
        }
    }

    impl FromSql<Timestamptz, Pg> for Emt {
        fn from_sql(value: PgValue<'_>) -> deserialize::Result<Self> {
            Ok(from_pg(
                <PgTimestamp as FromSql<Timestamptz, Pg>>::from_sql(value)?,
            )?)
        }
    }

    /// `TIMESTAMP` (without time zone) columns are written and read as UTC.
    impl ToSql<Timestamp, Pg> for Emt {
        fn to_sql<'b>(&'b self, out: &mut Output<'b, '_, Pg>) -> serialize::Result {
            <PgTimestamp as ToSql<Timestamp, Pg>>::to_sql(&to_pg(*self)?, &mut out.reborrow())
        }
    }

    impl FromSql<Timestamp, Pg> for Emt {
        fn from_sql(value: PgValue<'_>) -> deserialize::Result<Self> {
            Ok(from_pg(<PgTimestamp as FromSql<Timestamp, Pg>>::from_sql(
                value,
            )?)?)
        }
    }

    impl ToSql<BigInt, Pg> for UnixNanos {
        fn to_sql<'b>(&'b self, out: &mut Output<'b, '_, Pg>) -> serialize::Result {
            <i64 as ToSql<BigInt, Pg>>::to_sql(&self.to_i64()?, &mut out.reborrow())
        }
    }

    impl FromSql<BigInt, Pg> for UnixNanos {
        fn from_sql(value: PgValue<'_>) -> deserialize::Result<Self> {
            Ok(UnixNanos(Emt::from_unix_nanos_i64(<i64 as FromSql<
                BigInt,
                Pg,
            >>::from_sql(
                value
            )?)))
        }
    }
}
