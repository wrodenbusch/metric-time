//! `serde` support (feature `serde`).
//!
//! [`Emt`] serializes as its stamp with all 18 fraction digits,
//! `"2026@346.534000000000000000"`, and deserializes with the strict parser (stamp,
//! restricted or MJD form).
//!
//! **A stamp is a reading, not a lossless encoding.** Fractions of a day are truncated
//! when written and floored when read, and a day is not a power of ten nanoseconds, so
//! a value read back is either the original or one nanosecond earlier. Where exact round
//! trips matter, use [`unix_nanos`] for the field and carry the stamp alongside it:
//!
//! ```
//! use earthmetrictime::Emt;
//!
//! #[derive(serde::Serialize, serde::Deserialize)]
//! struct Event {
//!     at: Emt,                                            // "2026@346.534000000000000000"
//!     #[serde(with = "earthmetrictime::serde::unix_nanos")]
//!     exact: Emt,                                         // "1796906937600000000"
//! }
//! # let t = Emt::parse("2026@346.534").unwrap();
//! # let json = serde_json::to_string(&Event { at: t, exact: t }).unwrap();
//! # assert_eq!(json, r#"{"at":"2026@346.534000000000000000","exact":"1796906937600000000"}"#);
//! # let back: Event = serde_json::from_str(&json).unwrap();
//! # assert_eq!((back.at, back.exact), (t, t));
//! ```

use crate::{Duration, Emt};
use core::fmt;
use serde::{de, Deserializer, Serialize, Serializer};

impl Serialize for Emt {
    fn serialize<S: Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(self.stamp(crate::MAX_PRECISION).as_str())
    }
}

struct StampVisitor;

impl de::Visitor<'_> for StampVisitor {
    type Value = Emt;

    fn expecting(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("an Earth Metric Time stamp such as \"2026@346.534\"")
    }

    fn visit_str<E: de::Error>(self, v: &str) -> Result<Emt, E> {
        Emt::parse(v).map_err(E::custom)
    }
}

impl<'de> de::Deserialize<'de> for Emt {
    fn deserialize<D: Deserializer<'de>>(d: D) -> Result<Emt, D::Error> {
        d.deserialize_str(StampVisitor)
    }
}

/// A [`Duration`] serializes as its nanosecond count in a decimal string (exact).
impl Serialize for Duration {
    fn serialize<S: Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
        s.collect_str(&self.as_nanos())
    }
}

struct NanosVisitor;

impl de::Visitor<'_> for NanosVisitor {
    type Value = i128;

    fn expecting(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("an integer number of nanoseconds as a decimal string")
    }

    fn visit_str<E: de::Error>(self, v: &str) -> Result<i128, E> {
        // Canonical decimal only: an optional '-', then digits with no leading zero.
        let digits = v.strip_prefix('-').unwrap_or(v);
        let canonical = !digits.is_empty()
            && digits.bytes().all(|c| c.is_ascii_digit())
            && (digits.len() == 1 || !digits.starts_with('0'))
            && v != "-0";
        match (canonical, v.parse()) {
            (true, Ok(n)) => Ok(n),
            _ => Err(E::invalid_value(de::Unexpected::Str(v), &self)),
        }
    }
}

impl<'de> de::Deserialize<'de> for Duration {
    fn deserialize<D: Deserializer<'de>>(d: D) -> Result<Duration, D::Error> {
        d.deserialize_str(NanosVisitor).map(Duration::from_nanos)
    }
}

/// Exact (de)serialization of an [`Emt`] as Unix nanoseconds in a decimal string, for
/// `#[serde(with = "earthmetrictime::serde::unix_nanos")]`. A string rather than a
/// number because JSON numbers are binary floating point in most readers.
pub mod unix_nanos {
    use super::*;

    /// Writes `"1796906937600000000"`.
    pub fn serialize<S: Serializer>(e: &Emt, s: S) -> Result<S::Ok, S::Error> {
        s.collect_str(&e.unix_nanos())
    }

    /// Reads a decimal string of nanoseconds since the Unix epoch.
    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Emt, D::Error> {
        let ns = d.deserialize_str(NanosVisitor)?;
        Emt::from_unix_nanos(ns).map_err(de::Error::custom)
    }
}
