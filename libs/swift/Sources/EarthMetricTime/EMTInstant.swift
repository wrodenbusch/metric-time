// SPDX-License-Identifier: MIT OR Apache-2.0
// The Earth Metric Time instant: an exact count of nanoseconds of POSIX time.

/// An instant, to the nanosecond, as Earth Metric Time sees it.
///
/// The value is an integer count of nanoseconds since 1970-01-01T00:00:00Z in POSIX time
/// (every day exactly 86 400 s). It is stored as two integers — the Unix day and the
/// nanosecond of that day — rather than as one 64-bit count, because a 64-bit nanosecond
/// count only reaches the years 1677–2262 while the specification's vectors span
/// −5000…20000, and `Int128` is not available before iOS 18 / macOS 15. The pair is always
/// normalised (`0 ≤ nanosecondOfDay < 86 400 000 000 000`), so equality, hashing and ordering
/// are those of the single integer.
///
/// There is deliberately no property called `year`: the year number of Earth Metric Time is
/// the ISO 8601 week-numbering year, which differs from the Gregorian year on a few days
/// around most New Years. It is called `weekYear` everywhere.
public struct EMTInstant: Sendable, Hashable {
    /// Whole days since 1970-01-01 (floor). Negative before 1970.
    public let unixDay: Int64
    /// Nanoseconds since the start of the day, `0 ..< 86_400_000_000_000`.
    public let nanosecondOfDay: Int64

    init(uncheckedUnixDay unixDay: Int64, nanosecondOfDay: Int64) {
        self.unixDay = unixDay
        self.nanosecondOfDay = nanosecondOfDay
    }

    /// An instant from a Unix day number and the nanosecond within that day.
    public init(unixDay: Int64, nanosecondOfDay: Int64 = 0) throws {
        guard nanosecondOfDay >= 0 && nanosecondOfDay < EMT.nanosecondsPerDay else {
            throw EMTError.timeOfDayOutOfRange
        }
        guard unixDay >= EMT.minUnixDay && unixDay <= EMT.maxUnixDay else {
            throw EMTError.outOfSupportedRange
        }
        self.init(uncheckedUnixDay: unixDay, nanosecondOfDay: nanosecondOfDay)
    }

    /// An instant from nanoseconds since the Unix epoch. Every `Int64` is in range (1677–2262).
    public init(unixNanoseconds: Int64) {
        self.init(
            uncheckedUnixDay: EMT.floorDiv(unixNanoseconds, EMT.nanosecondsPerDay),
            nanosecondOfDay: EMT.floorMod(unixNanoseconds, EMT.nanosecondsPerDay))
    }

    /// An instant from EMT fields. Days count from 0.
    /// - Throws: `EMTError.noSuchDay` if the week-year has no such day,
    ///   `timeOfDayOutOfRange`, or `outOfSupportedRange`.
    public init(weekYear: Int, day: Int, nanosecondOfDay: Int64 = 0) throws {
        let y = Int64(weekYear)
        guard EMT.isSupported(weekYear: y) else { throw EMTError.outOfSupportedRange }
        guard day >= 0 && Int64(day) < EMT.yearLength(y) else {
            throw EMTError.noSuchDay(weekYear: weekYear, day: day)
        }
        guard nanosecondOfDay >= 0 && nanosecondOfDay < EMT.nanosecondsPerDay else {
            throw EMTError.timeOfDayOutOfRange
        }
        self.init(uncheckedUnixDay: EMT.yearStart(y) + Int64(day), nanosecondOfDay: nanosecondOfDay)
    }

    /// The Unix epoch, `1970@003.00000`.
    public static let unixEpoch = EMTInstant(uncheckedUnixDay: 0, nanosecondOfDay: 0)

    /// The earliest and latest supported instants.
    public static let distantPast = EMTInstant(uncheckedUnixDay: EMT.minUnixDay, nanosecondOfDay: 0)
    public static let distantFuture = EMTInstant(
        uncheckedUnixDay: EMT.maxUnixDay, nanosecondOfDay: EMT.nanosecondsPerDay - 1)

    // MARK: The canonical integer

    /// Nanoseconds since the Unix epoch, or nil if that does not fit in 64 bits
    /// (outside roughly 1677–2262). Use `unixNanosecondsString` for the full range.
    public var unixNanoseconds: Int64? {
        let (product, o1) = unixDay.multipliedReportingOverflow(by: EMT.nanosecondsPerDay)
        let (sum, o2) = product.addingReportingOverflow(nanosecondOfDay)
        return (o1 || o2) ? nil : sum
    }

    /// Nanoseconds since the Unix epoch as a decimal string — the form `vectors.json` uses.
    public var unixNanosecondsString: String {
        Wide.decimalString(days: unixDay, nanos: nanosecondOfDay)
    }

    /// An instant from a decimal string of nanoseconds since the Unix epoch
    /// (`-?[0-9]+`, canonical: no leading zeros, no `+`, no `-0`).
    public init(unixNanosecondsString string: String) throws {
        guard let (days, nanos) = Wide.parseDecimal(string, dayLimit: EMT.maxUnixDay + 1 - EMT.minUnixDay) else {
            throw EMTError.invalidFormat(string)
        }
        try self.init(unixDay: days, nanosecondOfDay: nanos)
    }

    // MARK: Fields (SPEC §2)

    /// Day of the week, **0 = Monday … 6 = Sunday**. ISO weekday is `weekday + 1`.
    public var weekday: Int { Int(EMT.weekday64(unixDay)) }

    /// The ISO 8601 week-numbering year. **Not the Gregorian year**: 1 January 2027 is `2026@368`.
    public var weekYear: Int { Int(weekYear64) }

    var weekYear64: Int64 {
        EMT.civilYear(unixDay - EMT.weekday64(unixDay) + 3)  // the year of this week's Thursday
    }

    /// Day of the week-year, counting from 0: 0…363, or 0…370 in a long year.
    public var day: Int { Int(unixDay - EMT.yearStart(weekYear64)) }

    /// Week of the week-year, counting from 0. ISO week number is `week + 1`.
    public var week: Int { day / 7 }

    /// Quarter 0…3 (91 days each); **4 means the leap week**, which belongs to no quarter.
    public var quarter: Int { day / 91 }

    /// Whether the instant is in the leap week (days 364–370 of a long year).
    public var isLeapWeek: Bool { day >= 364 }

    /// Whether the instant's week-year has 371 days.
    public var isLongYear: Bool { EMT.yearLength(weekYear64) == 371 }

    /// The whole part of the Modified Julian Date (floor).
    public var mjdDay: Int64 { unixDay + EMT.mjdOfUnixEpoch }

    /// All fields at once (cheaper than asking for each in turn).
    public var fields: EMTFields {
        let wd = EMT.weekday64(unixDay)
        let wy = EMT.civilYear(unixDay - wd + 3)
        let start = EMT.yearStart(wy)
        let day = Int(unixDay - start)
        return EMTFields(
            weekYear: Int(wy), day: day, nanosecondOfDay: nanosecondOfDay, weekday: Int(wd),
            week: day / 7, quarter: day / 91, isLeapWeek: day >= 364,
            isLongYear: EMT.yearStart(wy + 1) - start == 371, mjdDay: unixDay + EMT.mjdOfUnixEpoch)
    }

    // MARK: Arithmetic

    /// The start of the instant's day (`.000…`).
    public var startOfDay: EMTInstant { EMTInstant(uncheckedUnixDay: unixDay, nanosecondOfDay: 0) }

    /// The start of the instant's week (a Monday).
    public var startOfWeek: EMTInstant {
        EMTInstant(uncheckedUnixDay: unixDay - EMT.weekday64(unixDay), nanosecondOfDay: 0)
    }

    /// Day 0 of the instant's week-year.
    public var startOfWeekYear: EMTInstant {
        EMTInstant(uncheckedUnixDay: EMT.yearStart(weekYear64), nanosecondOfDay: 0)
    }

    /// This instant moved by a duration.
    /// - Throws: `EMTError.outOfSupportedRange` if the result leaves the supported range.
    public func adding(_ duration: EMTDuration) throws -> EMTInstant {
        let nanos = nanosecondOfDay + duration.nanos  // both < 1 day: cannot overflow
        let carry: Int64 = nanos >= EMT.nanosecondsPerDay ? 1 : 0
        let (d1, o1) = unixDay.addingReportingOverflow(duration.wholeDays)
        let (d2, o2) = d1.addingReportingOverflow(carry)
        guard !o1 && !o2 else { throw EMTError.outOfSupportedRange }
        return try EMTInstant(unixDay: d2, nanosecondOfDay: nanos - carry * EMT.nanosecondsPerDay)
    }

    /// The same time of day a number of days later (or earlier). Plain addition on the instant.
    public func adding(days: Int64) throws -> EMTInstant {
        let (d, overflow) = unixDay.addingReportingOverflow(days)
        guard !overflow else { throw EMTError.outOfSupportedRange }
        return try EMTInstant(unixDay: d, nanosecondOfDay: nanosecondOfDay)
    }

    /// The same weekday and time of day a number of weeks later (or earlier).
    public func adding(weeks: Int64) throws -> EMTInstant {
        let (d, overflow) = weeks.multipliedReportingOverflow(by: 7)
        guard !overflow else { throw EMTError.outOfSupportedRange }
        return try adding(days: d)
    }

    /// "N years later": the same day number and time of day in another week-year.
    /// A leap-week day that lands in a short year clamps to day 363 unless `overflow` is `.reject`.
    public func adding(weekYears years: Int, overflow: EMT.YearOverflow = .clamp) throws -> EMTInstant {
        let target = try EMT.plusYears(weekYear: weekYear, day: day, years: years, overflow: overflow)
        return try EMTInstant(weekYear: target.weekYear, day: target.day, nanosecondOfDay: nanosecondOfDay)
    }

    /// The duration from this instant to another (positive if `other` is later). The same as
    /// `other - self`. (Named `distance` because `duration(to:)` is the standard library's
    /// `InstantProtocol` requirement and returns a Swift `Duration`.)
    public func distance(to other: EMTInstant) -> EMTDuration {
        // Supported instants are at most ~7.4e11 days apart, far inside EMTDuration's range.
        var days = other.unixDay - unixDay
        var nanos = other.nanosecondOfDay - nanosecondOfDay
        if nanos < 0 {
            nanos += EMT.nanosecondsPerDay
            days -= 1
        }
        return EMTDuration(uncheckedWholeDays: days, nanos: nanos)
    }

    /// Moves an instant by a duration. Traps if the result leaves the supported range
    /// (as integer overflow does); use `adding(_:)` to get an error instead.
    public static func + (lhs: EMTInstant, rhs: EMTDuration) -> EMTInstant {
        guard let result = try? lhs.adding(rhs) else {
            preconditionFailure("EMTInstant arithmetic left the supported range")
        }
        return result
    }

    public static func - (lhs: EMTInstant, rhs: EMTDuration) -> EMTInstant { lhs + (-rhs) }

    /// The duration between two instants.
    public static func - (lhs: EMTInstant, rhs: EMTInstant) -> EMTDuration { rhs.distance(to: lhs) }

    // MARK: Reading intervals

    /// The instant that a reading of this one with `fractionDigits` digits parses back to:
    /// exactly `parse(format(self, fractionDigits))`, the earliest nanosecond of the interval
    /// the reading names. With 3 digits, the start of the milliday; with 14 or more, `self`.
    public func truncated(toFractionDigits fractionDigits: Int) -> EMTInstant {
        precondition((0...EMT.maxFractionDigits).contains(fractionDigits), "0…18 fraction digits")
        guard fractionDigits > 0 else { return startOfDay }
        let perDay = UInt64(EMT.nanosecondsPerDay)
        let scale = Wide.pow10[fractionDigits]
        let reading = Wide.mulDiv(UInt64(nanosecondOfDay), scale, perDay).quotient
        let start = Wide.earliest(units: reading, scale: scale).nanos
        return EMTInstant(uncheckedUnixDay: unixDay, nanosecondOfDay: start)
    }

    /// The first instant at which a reading with `fractionDigits` digits shows a different
    /// value: the next milliday for 3, the next day for 0. Always later than `self`.
    /// - Throws: `EMTError.outOfSupportedRange` at the very end of the supported range.
    public func nextBoundary(fractionDigits: Int) throws -> EMTInstant {
        precondition((0...EMT.maxFractionDigits).contains(fractionDigits), "0…18 fraction digits")
        let perDay = UInt64(EMT.nanosecondsPerDay)
        let scale = Wide.pow10[fractionDigits]
        let reading = fractionDigits == 0 ? 0 : Wide.mulDiv(UInt64(nanosecondOfDay), scale, perDay).quotient
        if reading + 1 == scale {
            return try EMTInstant(unixDay: unixDay + 1, nanosecondOfDay: 0)
        }
        let (q, r) = Wide.mulDiv(reading + 1, perDay, scale)
        return EMTInstant(uncheckedUnixDay: unixDay, nanosecondOfDay: Int64(q) + (r == 0 ? 0 : 1))
    }
}

extension EMTInstant: Comparable {
    public static func < (lhs: EMTInstant, rhs: EMTInstant) -> Bool {
        lhs.unixDay != rhs.unixDay ? lhs.unixDay < rhs.unixDay : lhs.nanosecondOfDay < rhs.nanosecondOfDay
    }
}

/// Encoded as a single string: the canonical stamp with 14 fraction digits,
/// `"2026@346.53400000000000"`. Fourteen digits are the fewest that carry a nanosecond
/// instant exactly (SPEC §3), so the encoding is lossless and still readable as a date.
///
/// Decoding accepts any stamp, restricted form or day count the parser accepts (a shorter
/// stamp decodes to the first instant of the interval it names), and also a decimal string or
/// plain integer of nanoseconds since the Unix epoch, the convention of `vectors.json`.
extension EMTInstant: Codable {
    /// The number of fraction digits `Codable` writes: the fewest that are lossless.
    public static let losslessFractionDigits = 14

    /// The stamp with 14 fraction digits, which `EMTInstant(parsing:)` reads back exactly.
    public var losslessStamp: String { stamp(precision: EMTInstant.losslessFractionDigits) }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            if let instant = try? EMTInstant(parsing: string) {
                self = instant
            } else if let instant = try? EMTInstant(unixNanosecondsString: string) {
                self = instant
            } else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "neither an Earth Metric Time stamp nor a count of Unix nanoseconds, or out of range")
            }
        } else {
            self.init(unixNanoseconds: try container.decode(Int64.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(losslessStamp)
    }
}

/// `description` is the canonical stamp with five fraction digits, `2026@346.53412`.
extension EMTInstant: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { stamp() }
    public var debugDescription: String { "EMTInstant(\(stamp(precision: 9)), unix_ns: \(unixNanosecondsString))" }
}

/// The fields of an instant (SPEC §5.1). Days, weeks, weekdays and quarters count from 0.
public struct EMTFields: Sendable, Hashable, Codable {
    /// The ISO 8601 week-numbering year. Not the Gregorian year.
    public let weekYear: Int
    /// Day of the week-year, from 0.
    public let day: Int
    /// Nanoseconds since the start of the day.
    public let nanosecondOfDay: Int64
    /// 0 = Monday … 6 = Sunday.
    public let weekday: Int
    /// Week of the week-year, from 0.
    public let week: Int
    /// 0…3, or 4 for the leap week.
    public let quarter: Int
    public let isLeapWeek: Bool
    public let isLongYear: Bool
    /// Whole part of the Modified Julian Date.
    public let mjdDay: Int64
}

#if compiler(>=6.0)
@available(macOS 15.0, iOS 18.0, watchOS 11.0, tvOS 18.0, visionOS 2.0, *)
extension EMTInstant {
    /// Nanoseconds since the Unix epoch as a 128-bit integer (always representable).
    public var unixNanoseconds128: Int128 {
        Int128(unixDay) * Int128(EMT.nanosecondsPerDay) + Int128(nanosecondOfDay)
    }

    /// An instant from a 128-bit count of nanoseconds since the Unix epoch.
    public init(unixNanoseconds128 value: Int128) throws {
        let perDay = Int128(EMT.nanosecondsPerDay)
        var day = value / perDay
        var nanos = value % perDay
        if nanos < 0 {  // floor, not truncate
            nanos += perDay
            day -= 1
        }
        guard let day64 = Int64(exactly: day) else { throw EMTError.outOfSupportedRange }
        try self.init(unixDay: day64, nanosecondOfDay: Int64(nanos))
    }
}
#endif
