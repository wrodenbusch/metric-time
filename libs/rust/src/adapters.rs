//! Conversions to and from other instant types. All of them go through the instant
//! (nanoseconds since the Unix epoch), never through a calendar date or a year number.

#[allow(unused_imports)]
use crate::{Emt, Error};

#[cfg(feature = "std")]
mod system_time {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    /// Fails with [`Error::Range`] only for a clock beyond the EMT range.
    impl TryFrom<SystemTime> for Emt {
        type Error = Error;
        fn try_from(t: SystemTime) -> Result<Emt, Error> {
            let ns = match t.duration_since(UNIX_EPOCH) {
                Ok(after) => after.as_nanos() as i128,
                Err(before) => -(before.duration().as_nanos() as i128),
            };
            Emt::from_unix_nanos(ns)
        }
    }

    /// Fails with [`Error::Range`] if the platform's `SystemTime` cannot hold the instant.
    impl TryFrom<Emt> for SystemTime {
        type Error = Error;
        fn try_from(e: Emt) -> Result<SystemTime, Error> {
            let d: core::time::Duration = e
                .duration_since(Emt::UNIX_EPOCH)
                .abs()
                .try_into()
                .map_err(|_| Error::Range)?;
            let t = if e >= Emt::UNIX_EPOCH {
                UNIX_EPOCH.checked_add(d)
            } else {
                UNIX_EPOCH.checked_sub(d)
            };
            t.ok_or(Error::Range)
        }
    }
}

#[cfg(feature = "chrono")]
mod chrono_impls {
    use super::*;
    use chrono::{DateTime, TimeZone, Utc};

    /// Exact. The time zone is irrelevant: only the instant is used. (A chrono leap
    /// second, which POSIX time cannot represent, lands in the following second.)
    impl<Tz: TimeZone> From<DateTime<Tz>> for Emt {
        fn from(t: DateTime<Tz>) -> Emt {
            let ns = t.timestamp() as i128 * 1_000_000_000 + t.timestamp_subsec_nanos() as i128;
            Emt::from_unix_nanos(ns).expect("every chrono DateTime is within the EMT range")
        }
    }

    /// Fails with [`Error::Range`] outside chrono's range (about ±262,000 years).
    impl TryFrom<Emt> for DateTime<Utc> {
        type Error = Error;
        fn try_from(e: Emt) -> Result<DateTime<Utc>, Error> {
            let ns = e.unix_nanos();
            let secs = i64::try_from(ns.div_euclid(1_000_000_000)).map_err(|_| Error::Range)?;
            DateTime::from_timestamp(secs, ns.rem_euclid(1_000_000_000) as u32).ok_or(Error::Range)
        }
    }
}

#[cfg(feature = "time")]
mod time_impls {
    use super::*;
    use time::OffsetDateTime;

    /// Exact. The offset is irrelevant: only the instant is used.
    impl From<OffsetDateTime> for Emt {
        fn from(t: OffsetDateTime) -> Emt {
            Emt::from_unix_nanos(t.unix_timestamp_nanos())
                .expect("every OffsetDateTime is within the EMT range")
        }
    }

    /// The result is in UTC. Fails with [`Error::Range`] outside the `time` crate's range
    /// (years ±9999, or ±999,999 with its `large-dates` feature).
    impl TryFrom<Emt> for OffsetDateTime {
        type Error = Error;
        fn try_from(e: Emt) -> Result<OffsetDateTime, Error> {
            OffsetDateTime::from_unix_timestamp_nanos(e.unix_nanos()).map_err(|_| Error::Range)
        }
    }
}

#[cfg(feature = "jiff")]
mod jiff_impls {
    use super::*;
    use jiff::Timestamp;

    /// Exact.
    impl From<Timestamp> for Emt {
        fn from(t: Timestamp) -> Emt {
            Emt::from_unix_nanos(t.as_nanosecond())
                .expect("every jiff Timestamp is within the EMT range")
        }
    }

    /// Fails with [`Error::Range`] outside jiff's range (years -9999 to 9999).
    impl TryFrom<Emt> for Timestamp {
        type Error = Error;
        fn try_from(e: Emt) -> Result<Timestamp, Error> {
            Timestamp::from_nanosecond(e.unix_nanos()).map_err(|_| Error::Range)
        }
    }
}
