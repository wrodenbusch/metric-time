// Durations in decimal days.

/// A signed length of time, exact to the nanosecond.
///
/// Stored like `EMTInstant`, as whole days (floor) plus nanoseconds of a day, so the
/// difference of any two supported instants is representable. There is no year-length
/// unit: "N years later" is calendar arithmetic (`EMTInstant.adding(weekYears:)`).
public struct EMTDuration: Sendable, Hashable {
    let wholeDays: Int64  // floor
    let nanos: Int64  // 0 ..< 1 day

    /// The largest magnitude, in days, a duration can have (four trillion days).
    public static let dayLimit: Int64 = 4_000_000_000_000

    init(uncheckedWholeDays wholeDays: Int64, nanos: Int64) {
        self.wholeDays = wholeDays
        self.nanos = nanos
    }

    init(checkedWholeDays wholeDays: Int64, nanos: Int64) {
        precondition(
            wholeDays >= -EMTDuration.dayLimit && wholeDays <= EMTDuration.dayLimit,
            "EMTDuration overflow")
        self.init(uncheckedWholeDays: wholeDays, nanos: nanos)
    }

    /// A duration of a number of nanoseconds.
    public init(nanoseconds: Int64) {
        self.init(
            uncheckedWholeDays: EMT.floorDiv(nanoseconds, EMT.nanosecondsPerDay),
            nanos: EMT.floorMod(nanoseconds, EMT.nanosecondsPerDay))
    }

    public static let zero = EMTDuration(uncheckedWholeDays: 0, nanos: 0)

    /// Whole days. Traps beyond `dayLimit`, as integer overflow does.
    public static func days(_ count: Int64) -> EMTDuration {
        EMTDuration(checkedWholeDays: count, nanos: 0)
    }

    /// Whole weeks (7 days).
    public static func weeks(_ count: Int64) -> EMTDuration {
        let (d, overflow) = count.multipliedReportingOverflow(by: 7)
        precondition(!overflow, "EMTDuration overflow")
        return .days(d)
    }

    /// Millidays: thousandths of a day, 86.4 s each.
    public static func millidays(_ count: Int64) -> EMTDuration {
        EMTDuration(
            checkedWholeDays: EMT.floorDiv(count, 1000),
            nanos: EMT.floorMod(count, 1000) * EMT.nanosecondsPerMilliday)
    }

    /// Microdays: millionths of a day, 86.4 ms each.
    public static func microdays(_ count: Int64) -> EMTDuration {
        EMTDuration(
            checkedWholeDays: EMT.floorDiv(count, 1_000_000),
            nanos: EMT.floorMod(count, 1_000_000) * EMT.nanosecondsPerMicroday)
    }

    /// The duration in nanoseconds, or nil if that does not fit in 64 bits (beyond ~292 years).
    public var nanoseconds: Int64? {
        // For a negative duration, borrow a day so that days and nanoseconds share a sign:
        // then the product overflows only when the whole value does (down to Int64.min).
        var days = wholeDays, rest = nanos
        if days < 0 && rest > 0 {
            days += 1
            rest -= EMT.nanosecondsPerDay
        }
        let (product, o1) = days.multipliedReportingOverflow(by: EMT.nanosecondsPerDay)
        let (sum, o2) = product.addingReportingOverflow(rest)
        return (o1 || o2) ? nil : sum
    }

    /// The duration in nanoseconds as a decimal string (always representable).
    public var nanosecondsString: String { Wide.decimalString(days: wholeDays, nanos: nanos) }

    /// A duration from a canonical decimal string of nanoseconds (`-?[0-9]+`).
    public init(nanosecondsString string: String) throws {
        guard let (days, nanos) = Wide.parseDecimal(string, dayLimit: EMTDuration.dayLimit) else {
            throw EMTError.invalidFormat(string)
        }
        guard days >= -EMTDuration.dayLimit && days <= EMTDuration.dayLimit else {
            throw EMTError.outOfSupportedRange
        }
        self.init(uncheckedWholeDays: days, nanos: nanos)
    }

    public var isNegative: Bool { wholeDays < 0 }

    /// The absolute value.
    public var magnitude: EMTDuration { isNegative ? -self : self }

    // MARK: Written form (SPEC §3, "Duration")

    /// The units a duration is written in.
    public enum Unit: String, Sendable, Hashable, Codable, CaseIterable {
        /// Decimal days, `0.0625d`.
        case days = "d"
        /// Millidays, `62.5md`.
        case millidays = "md"
        /// Microdays, `10ud`. (`µd` is the same unit; it is always written `ud` on output.)
        case microdays = "ud"

        /// The unit for a written suffix: `d`, `md`, `ud`, or `µd` (with the micro sign U+00B5,
        /// as in the specification), which is the same unit as `ud`.
        public init?(symbol: String) {
            switch symbol {
            case "d": self = .days
            case "md": self = .millidays
            case "ud", "\u{00B5}d": self = .microdays
            default: return nil
            }
        }

        var perDay: UInt64 {
            switch self {
            case .days: return 1
            case .millidays: return 1_000
            case .microdays: return 1_000_000
            }
        }

        /// The most fraction digits this unit can be formatted with (18, 15 and 12).
        public var maxPrecision: Int {
            switch self {
            case .days: return 18
            case .millidays: return 15
            case .microdays: return 12
            }
        }
    }

    /// `0.062d`, `62.500md`, `62500ud`. The value is **truncated toward zero**, never rounded
    /// (and `EMTDuration(parsing:)` reads the result back as the same text);
    /// a negative duration that truncates to zero is written without a sign.
    /// - Precondition: `0 ≤ precision ≤ unit.maxPrecision`.
    public func formatted(_ unit: Unit = .days, precision: Int = 3) -> String {
        precondition(precision >= 0 && precision <= unit.maxPrecision, "precision out of range for unit")
        // |self| as whole days and nanoseconds
        let m = magnitudeParts
        let scale = Wide.pow10[precision]
        // units = |ns| · perDay · 10^p / 1 day = days · perDay · 10^p + floor(nanos · perDay · 10^p / 1 day)
        let q = Wide.mulDiv(UInt64(m.nanos), unit.perDay * scale, UInt64(EMT.nanosecondsPerDay)).quotient
        let whole = UInt64(m.days) * unit.perDay + q / scale
        let fraction = q % scale
        let sign = (isNegative && (whole != 0 || fraction != 0)) ? "-" : ""
        return sign + String(whole) + (precision > 0 ? "." + Wide.padded(fraction, width: precision) : "")
            + unit.rawValue
    }

    var magnitudeParts: (days: Int64, nanos: Int64) {
        if wholeDays >= 0 { return (wholeDays, nanos) }
        return nanos == 0 ? (-wholeDays, 0) : (-wholeDays - 1, EMT.nanosecondsPerDay - nanos)
    }
}

extension EMTDuration: Comparable {
    public static func < (lhs: EMTDuration, rhs: EMTDuration) -> Bool {
        lhs.wholeDays != rhs.wholeDays ? lhs.wholeDays < rhs.wholeDays : lhs.nanos < rhs.nanos
    }
}

/// Addition and subtraction trap beyond `dayLimit`, as integer overflow does.
extension EMTDuration: AdditiveArithmetic {
    public static func + (lhs: EMTDuration, rhs: EMTDuration) -> EMTDuration {
        let nanos = lhs.nanos + rhs.nanos
        let carry: Int64 = nanos >= EMT.nanosecondsPerDay ? 1 : 0
        return EMTDuration(
            checkedWholeDays: lhs.wholeDays + rhs.wholeDays + carry,
            nanos: nanos - carry * EMT.nanosecondsPerDay)
    }

    public static func - (lhs: EMTDuration, rhs: EMTDuration) -> EMTDuration { lhs + (-rhs) }

    public static prefix func - (value: EMTDuration) -> EMTDuration {
        value.nanos == 0
            ? EMTDuration(checkedWholeDays: -value.wholeDays, nanos: 0)
            : EMTDuration(checkedWholeDays: -value.wholeDays - 1, nanos: EMT.nanosecondsPerDay - value.nanos)
    }
}

/// Encoded as a single string: decimal days with 14 fraction digits, `"0.06250000000000d"`,
/// which is the fewest digits that carry a nanosecond duration exactly (SPEC §3).
///
/// Decoding accepts any written duration the parser accepts, and also a decimal string or
/// plain integer of nanoseconds.
extension EMTDuration: Codable {
    /// Decimal days with 14 fraction digits, which `EMTDuration(parsing:)` reads back exactly.
    public var losslessString: String { formatted(.days, precision: 14) }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            if let duration = try? EMTDuration(parsing: string) {
                self = duration
            } else if let duration = try? EMTDuration(nanosecondsString: string) {
                self = duration
            } else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "neither a written duration nor a count of nanoseconds, or out of range")
            }
        } else {
            self.init(nanoseconds: try container.decode(Int64.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(losslessString)
    }
}

/// `description` is decimal days with five fraction digits, `0.06250d`.
extension EMTDuration: CustomStringConvertible {
    public var description: String { formatted(.days, precision: 5) }
}
