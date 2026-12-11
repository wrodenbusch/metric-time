// SPDX-License-Identifier: MIT OR Apache-2.0
// Earth Metric Time — calendar arithmetic. Pure integer code, standard library only.
//
// This file is a port of `reference/emt_ref.py`. Every division is a FLOOR division
// (toward minus infinity); Swift's `/` and `%` truncate toward zero, so nothing here
// uses them on a value that can be negative without going through `floorDiv`/`floorMod`.
// All arithmetic is done in `Int64` explicitly, because `Int` is 32 bits wide on
// Apple Watch (arm64_32).

/// Constants and week-year arithmetic of Earth Metric Time (SPEC §1–2).
public enum EMT {
    /// Every EMT day is exactly 86 400 SI seconds.
    public static let nanosecondsPerDay: Int64 = 86_400_000_000_000
    /// One deciday (`dd`, "deci") is exactly 2 h 24 min.
    public static let nanosecondsPerDeciday: Int64 = 8_640_000_000_000
    /// One centiday (`cd`, "centi") is exactly 14 min 24 s.
    public static let nanosecondsPerCentiday: Int64 = 864_000_000_000
    /// One milliday (the unit of the three-digit clock reading) is exactly 86.4 s.
    public static let nanosecondsPerMilliday: Int64 = 86_400_000_000
    /// One microday is exactly 86.4 ms.
    public static let nanosecondsPerMicroday: Int64 = 86_400_000
    /// The Modified Julian Date of 1970-01-01.
    public static let mjdOfUnixEpoch: Int64 = 40_587
    /// The largest number of fraction digits any written form carries.
    public static let maxFractionDigits = 18

    /// The week-years this library supports: one billion either side of zero.
    ///
    /// The specification's test vectors span −5000…20000. The limit exists so that no
    /// intermediate product can overflow 64 bits and so that a week-year always fits in
    /// a 32-bit `Int`.
    public static let supportedWeekYears: ClosedRange<Int> = -1_000_000_000...1_000_000_000

    /// Unix day of the first supported day (day 0 of the first supported week-year).
    public static let minUnixDay: Int64 = yearStart(Int64(supportedWeekYears.lowerBound))
    /// Unix day of the last supported day.
    public static let maxUnixDay: Int64 = yearStart(Int64(supportedWeekYears.upperBound) + 1) - 1

    // MARK: Floor division

    static func floorDiv(_ a: Int64, _ b: Int64) -> Int64 {
        let q = a / b
        return (a % b != 0 && ((a < 0) != (b < 0))) ? q - 1 : q
    }

    static func floorMod(_ a: Int64, _ b: Int64) -> Int64 {
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? r + b : r
    }

    // MARK: Proleptic Gregorian helpers (used only to locate week-years)

    /// Days since 1970-01-01 of a proleptic Gregorian date.
    static func daysFromCivil(_ year: Int64, _ m: Int64, _ d: Int64) -> Int64 {
        let y = m <= 2 ? year - 1 : year
        let era = floorDiv(y, 400)
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// Proleptic Gregorian year containing a Unix day.
    static func civilYear(_ unixDay: Int64) -> Int64 {
        let z = unixDay + 719_468
        let era = floorDiv(z, 146_097)
        let doe = z - era * 146_097  // 0 ..< 146 097, so the plain divisions below are safe
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let m = mp + (mp < 10 ? 3 : -9)
        return yoe + era * 400 + (m <= 2 ? 1 : 0)
    }

    static func weekday64(_ unixDay: Int64) -> Int64 {
        floorMod(unixDay + 3, 7)  // 0 = Monday; 1970-01-01 was a Thursday
    }

    /// Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
    static func yearStart(_ weekYear: Int64) -> Int64 {
        let jan4 = daysFromCivil(weekYear, 1, 4)
        return jan4 - weekday64(jan4)
    }

    static func yearLength(_ weekYear: Int64) -> Int64 {
        yearStart(weekYear + 1) - yearStart(weekYear)  // 364 or 371
    }

    static func isSupported(weekYear: Int64) -> Bool {
        weekYear >= Int64(supportedWeekYears.lowerBound) && weekYear <= Int64(supportedWeekYears.upperBound)
    }

    // MARK: Public week-year arithmetic

    /// The weekday of a Unix day number: **0 = Monday … 6 = Sunday**.
    public static func weekday(ofUnixDay unixDay: Int64) -> Int {
        Int(weekday64(unixDay))
    }

    /// The Unix day (days since 1970-01-01) on which a week-year begins. Always a Monday.
    /// - Throws: `EMTError.outOfSupportedRange` outside `supportedWeekYears`.
    public static func startUnixDay(ofWeekYear weekYear: Int) throws -> Int64 {
        guard isSupported(weekYear: Int64(weekYear)) else { throw EMTError.outOfSupportedRange }
        return yearStart(Int64(weekYear))
    }

    /// The number of days in a week-year: 364, or 371 in a long year.
    /// - Throws: `EMTError.outOfSupportedRange` outside `supportedWeekYears`.
    public static func length(ofWeekYear weekYear: Int) throws -> Int {
        guard isSupported(weekYear: Int64(weekYear)) else { throw EMTError.outOfSupportedRange }
        return Int(yearLength(Int64(weekYear)))
    }

    /// Whether a week-year has a leap week (371 days). 71 years in every 400 do.
    /// - Throws: `EMTError.outOfSupportedRange` outside `supportedWeekYears`.
    public static func isLongYear(_ weekYear: Int) throws -> Bool {
        try length(ofWeekYear: weekYear) == 371
    }

    /// What to do when year arithmetic lands a leap-week day (364–370) in a short year.
    public enum YearOverflow: Sendable, Hashable {
        /// Use day 363, the last day of the short year. The default.
        case clamp
        /// Throw `EMTError.noSuchDay`.
        case reject
    }

    /// "N years later": the same day number in another week-year (SPEC §2, year arithmetic).
    public static func plusYears(
        weekYear: Int, day: Int, years: Int, overflow: YearOverflow = .clamp
    ) throws -> (weekYear: Int, day: Int) {
        let (target, wrapped) = Int64(weekYear).addingReportingOverflow(Int64(years))
        guard !wrapped, isSupported(weekYear: target) else { throw EMTError.outOfSupportedRange }
        if Int64(day) >= yearLength(target) {
            guard overflow == .clamp else { throw EMTError.noSuchDay(weekYear: Int(target), day: day) }
            return (Int(target), 363)
        }
        return (Int(target), day)
    }
}

/// Everything that can go wrong in this library.
public enum EMTError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The string is not in one of the written forms of SPEC §3. Parsing is strict.
    case invalidFormat(String)
    /// The day number does not exist in that week-year (for example `2025@364`).
    case noSuchDay(weekYear: Int, day: Int)
    /// A time of day outside `0 ..< 86 400 000 000 000` nanoseconds.
    case timeOfDayOutOfRange
    /// Outside `EMT.supportedWeekYears`, or too large for the requested integer type.
    case outOfSupportedRange

    public var description: String {
        switch self {
        case .invalidFormat(let s): return "not an Earth Metric Time string: \(String(reflecting: s))"
        case .noSuchDay(let y, let d): return "week-year \(y) has no day \(d)"
        case .timeOfDayOutOfRange: return "time of day out of range"
        case .outOfSupportedRange: return "outside the supported range of Earth Metric Time values"
        }
    }
}
