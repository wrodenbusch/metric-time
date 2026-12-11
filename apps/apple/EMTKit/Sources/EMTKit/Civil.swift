// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime

/// An ordinary (proleptic Gregorian, UTC) date and time of day, derived from an instant.
///
/// Earth Metric Time has no Gregorian months (only optional four-week moons); this exists only for talking to the old world — the ISO
/// 8601 line in the converter and the argument of the `date` command. It always goes through
/// the instant: the Gregorian year here is **not** the week-year (1 January 2027 is `2026@368`).
public struct UTCCivilTime: Sendable, Hashable {
    public let gregorianYear: Int
    public let month: Int
    public let dayOfMonth: Int
    public let hour: Int
    public let minute: Int
    public let second: Int
    public let nanosecond: Int

    public init(_ instant: EMTInstant) {
        // Days to civil date, integer arithmetic with floor division (Howard Hinnant's algorithm,
        // the inverse of the reference implementation's `days_from_civil`).
        let z = instant.unixDay + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let month = mp + (mp < 10 ? 3 : -9)
        gregorianYear = Int(yoe + era * 400 + (month <= 2 ? 1 : 0))
        self.month = Int(month)
        dayOfMonth = Int(doy - (153 * mp + 2) / 5 + 1)
        let ns = instant.nanosecondOfDay
        hour = Int(ns / 3_600_000_000_000)
        minute = Int(ns / 60_000_000_000 % 60)
        second = Int(ns / 1_000_000_000 % 60)
        nanosecond = Int(ns % 1_000_000_000)
    }

    static func pad(_ value: Int, _ width: Int) -> String {
        let s = String(value.magnitude)
        return String(repeating: "0", count: max(0, width - s.count)) + s
    }

    /// ISO 8601 in UTC, truncated to the second: `2026-12-10T12:48:57Z`. Years outside
    /// 0000–9999 use the expanded form with a sign.
    public var iso8601: String {
        let y: String
        if (0...9999).contains(gregorianYear) {
            y = UTCCivilTime.pad(gregorianYear, 4)
        } else {
            y = (gregorianYear < 0 ? "-" : "+") + UTCCivilTime.pad(gregorianYear, 6)
        }
        return "\(y)-\(UTCCivilTime.pad(month, 2))-\(UTCCivilTime.pad(dayOfMonth, 2))T\(UTCCivilTime.pad(hour, 2)):\(UTCCivilTime.pad(minute, 2)):\(UTCCivilTime.pad(second, 2))Z"
    }
}
