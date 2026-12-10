// SPDX-License-Identifier: MIT OR Apache-2.0
// Exact wide-integer helpers. The instant range of the specification (week-years −5000…20000
// at nanosecond resolution) does not fit in 64 bits, and `Int128` needs iOS 18 / macOS 15,
// so the few places that need more than 64 bits use the standard library's full-width
// multiply and divide. No floating point anywhere.

enum Wide {
    /// Powers of ten 10^0 … 10^19.
    static let pow10: [UInt64] = {
        var table: [UInt64] = [1]
        for _ in 1...19 { table.append(table[table.count - 1] * 10) }
        return table
    }()

    /// floor(a·b / c) and the remainder. Requires the quotient to fit in 64 bits.
    static func mulDiv(_ a: UInt64, _ b: UInt64, _ c: UInt64) -> (quotient: UInt64, remainder: UInt64) {
        let product = a.multipliedFullWidth(by: b)
        precondition(product.high < c, "mulDiv quotient overflow")
        return c.dividingFullWidth(product)
    }

    /// The decimal digits of `value`, left-padded with zeros to `width`.
    static func padded(_ value: UInt64, width: Int) -> String {
        let s = String(value)
        return s.count >= width ? s : String(repeating: "0", count: width - s.count) + s
    }

    /// The first `precision` decimal digits of `nanosecondOfDay / 1 day`, TRUNCATED.
    static func fractionDigits(_ nanosecondOfDay: Int64, _ precision: Int) -> String {
        guard precision > 0 else { return "" }
        let q = mulDiv(UInt64(nanosecondOfDay), pow10[precision], UInt64(EMT.nanosecondsPerDay)).quotient
        return padded(q, width: precision)
    }

    /// SPEC §3: a written value with `scale = 10^p` names the interval
    /// `[units, units + 1) / scale` of a day. This returns the EARLIEST whole nanosecond inside
    /// that interval; only if the interval is narrower than a nanosecond and contains none does
    /// it return the floor of the interval's start. (`_earliest` in the reference, for
    /// `0 ≤ units < scale`.) The second value says which case applied.
    ///
    /// `whole` is the number of nanoseconds in one unit of the written value: a day for
    /// instants, and a day, milliday or microday for durations.
    static func earliest(
        units: UInt64, scale: UInt64, whole perDay: UInt64 = UInt64(EMT.nanosecondsPerDay)
    ) -> (nanos: Int64, roundedUp: Bool) {
        let (q, r) = mulDiv(units, perDay, scale)  // floor of the interval start, and what is left over
        if r == 0 { return (Int64(q), false) }
        // The ceiling, q + 1, is inside the interval iff (q + 1)·scale < (units + 1)·perDay,
        // which simplifies to scale − r < perDay.
        return scale - r < perDay ? (Int64(q) + 1, true) : (Int64(q), false)
    }

    static func value<S: Collection>(_ digits: S) -> UInt64 where S.Element == UInt8 {
        var value: UInt64 = 0
        for c in digits { value = value * 10 + UInt64(c - 48) }
        return value
    }

    /// ASCII decimal digits (at most 18) as a fraction of a day: the earliest nanosecond in
    /// the interval they name.
    static func fractionToNanoseconds<S: Collection>(_ digits: S) -> Int64 where S.Element == UInt8 {
        guard !digits.isEmpty else { return 0 }
        return earliest(units: value(digits), scale: pow10[digits.count]).nanos
    }

    /// For a NEGATIVE day count −(n + f): how many nanoseconds beyond n whole days the earliest
    /// instant of the named interval lies below zero. The interval start is −(n·day + f·day/scale);
    /// its ceiling drops the leftover, and is inside the interval iff the leftover is under a day's
    /// worth of scale units; otherwise the floor (one nanosecond further from zero) is used.
    static func fractionToNanosecondsBelowZero<S: Collection>(_ digits: S) -> Int64 where S.Element == UInt8 {
        guard !digits.isEmpty else { return 0 }
        let perDay = UInt64(EMT.nanosecondsPerDay)
        let (q, r) = mulDiv(value(digits), perDay, pow10[digits.count])
        return Int64(q) + (r < perDay ? 0 : 1)
    }

    /// Decimal string of `days · 86 400 000 000 000 + nanos`, where `0 ≤ nanos < 1 day`
    /// and |days| < 2^62.
    static func decimalString(days: Int64, nanos: Int64) -> String {
        let perDay = UInt64(EMT.nanosecondsPerDay)
        var high: UInt64
        var low: UInt64
        let negative = days < 0
        if !negative {
            (high, low) = UInt64(days).multipliedFullWidth(by: perDay)
            let (sum, carry) = low.addingReportingOverflow(UInt64(nanos))
            low = sum
            if carry { high += 1 }
        } else {
            // magnitude = (−days)·perDay − nanos, which is positive because nanos < perDay
            (high, low) = UInt64(-days).multipliedFullWidth(by: perDay)
            let (difference, borrow) = low.subtractingReportingOverflow(UInt64(nanos))
            low = difference
            if borrow { high -= 1 }
        }
        let chunk = pow10[18]
        precondition(high < chunk)
        let (q, r) = chunk.dividingFullWidth((high, low))
        let magnitude = q == 0 ? String(r) : String(q) + padded(r, width: 18)
        return (negative ? "-" : "") + magnitude
    }

    /// Inverse of `decimalString`: a canonical decimal integer (`-?[0-9]+`, no leading zeros,
    /// no `-0`) split by FLOOR division into whole days and nanoseconds of the day.
    /// Returns nil if the string is not canonical or the day count overflows `limit`.
    static func parseDecimal(_ s: String, dayLimit limit: Int64) -> (days: Int64, nanos: Int64)? {
        var bytes = Array(s.utf8)[...]
        let negative = bytes.first == 45  // "-"
        if negative { bytes = bytes.dropFirst() }
        guard let first = bytes.first, bytes.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return nil }
        if first == 48 && (bytes.count > 1 || negative) { return nil }
        let perDay = EMT.nanosecondsPerDay
        var quotient: Int64 = 0
        var remainder: Int64 = 0
        for c in bytes {  // long division by one day, a digit at a time
            remainder = remainder * 10 + Int64(c - 48)
            let digit = remainder / perDay
            remainder -= digit * perDay
            let (scaled, o1) = quotient.multipliedReportingOverflow(by: 10)
            let (next, o2) = scaled.addingReportingOverflow(digit)
            if o1 || o2 || next > limit { return nil }
            quotient = next
        }
        if !negative { return (quotient, remainder) }
        return remainder == 0 ? (-quotient, 0) : (-quotient - 1, perDay - remainder)
    }
}
