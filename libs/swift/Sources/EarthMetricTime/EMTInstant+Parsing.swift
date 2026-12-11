// SPDX-License-Identifier: MIT OR Apache-2.0
// Strict parsing (SPEC §3). The whole string must match: no surrounding whitespace, no other
// separators, ASCII digits only, canonical years, and the day must exist in its year.
// A written value names an interval; a parsed value is the EARLIEST nanosecond inside it
// (and, only if the interval is narrower than a nanosecond and holds none, the floor of its
// start). So format(parse(s), p) == s always, and 14 or more digits round-trip exactly.

/// A cursor over the UTF-8 bytes of a candidate string. Working on bytes makes "ASCII digits
/// only" automatic: a full-width `＠` or a Devanagari digit is simply not the expected byte.
private struct ByteCursor {
    let bytes: [UInt8]
    var index = 0

    init(_ string: String) { bytes = Array(string.utf8) }

    var atEnd: Bool { index == bytes.count }

    mutating func eat(_ byte: UInt8) -> Bool {
        guard index < bytes.count, bytes[index] == byte else { return false }
        index += 1
        return true
    }

    mutating func eat(_ literal: String) -> Bool {
        let wanted = Array(literal.utf8)
        guard bytes.count - index >= wanted.count, bytes[index..<index + wanted.count].elementsEqual(wanted)
        else { return false }
        index += wanted.count
        return true
    }

    /// The longest run of ASCII digits at the cursor.
    mutating func digits() -> ArraySlice<UInt8> {
        let start = index
        while index < bytes.count, bytes[index] >= 48, bytes[index] <= 57 { index += 1 }
        return bytes[start..<index]
    }
}

/// The integer value of ASCII digits, or nil on 64-bit overflow.
private func integer(_ digits: ArraySlice<UInt8>) -> Int64? {
    var value: Int64 = 0
    for c in digits {
        let (scaled, o1) = value.multipliedReportingOverflow(by: 10)
        let (next, o2) = scaled.addingReportingOverflow(Int64(c - 48))
        if o1 || o2 { return nil }
        value = next
    }
    return value
}

extension EMTInstant {
    /// Parses a stamp (`2026@346.534`), the restricted form (`2026emt346.534`) or a day count
    /// (`mjd61384.534`, `MJD 61384.534`). The result is the earliest nanosecond inside the
    /// interval the text names — for up to 11 fraction digits, simply its start.
    ///
    /// Strict: the display-only forms (`@346.534`, `.534`), a time alone (`534emt`), the URL
    /// spelling, surrounding whitespace, non-ASCII digits and days that do not exist
    /// (`2025@364`) are all errors.
    public init(parsing string: String) throws {
        if let instant = try EMTInstant.parseStamp(string) ?? EMTInstant.parseDayCount(string) {
            self = instant
        } else {
            throw EMTError.invalidFormat(string)
        }
    }

    /// As `init(parsing:)`, and also accepts the URL spelling `2026%40346.534`.
    public init(parsingURLForm string: String) throws {
        // Mirrors the reference: the first "%40" is read as "@".
        var bytes = Array(string.utf8)
        let escape = Array("%40".utf8)
        if bytes.count >= 3, let at = (0...(bytes.count - 3)).first(where: { bytes[$0..<$0 + 3].elementsEqual(escape) }) {
            bytes.replaceSubrange(at..<at + 3, with: [64])  // "@"
        }
        let decoded = String(decoding: bytes, as: UTF8.self)
        do { try self.init(parsing: decoded) } catch EMTError.invalidFormat {
            throw EMTError.invalidFormat(string)
        }
    }

    /// Parses a time alone — `534emt`, `534.12emt`, or the prose form `534 EMT` — into the
    /// nanosecond of the day. A time alone is not an instant: it has no date.
    public static func nanosecondOfDay(parsingTimeAlone string: String) throws -> Int64 {
        var cursor = ByteCursor(string)
        let millidays = cursor.digits()
        guard millidays.count == 3 else { throw EMTError.invalidFormat(string) }
        var decimals: ArraySlice<UInt8> = []
        if cursor.eat(46) {  // "."
            decimals = cursor.digits()
            guard (1...15).contains(decimals.count) else { throw EMTError.invalidFormat(string) }
        }
        guard cursor.eat("emt") || cursor.eat(" EMT"), cursor.atEnd else {
            throw EMTError.invalidFormat(string)
        }
        return Wide.fractionToNanoseconds(Array(millidays) + Array(decimals))
    }

    /// `-?[0-9]{4,}(@|emt)[0-9]{3}(\.[0-9]{1,18})?` — nil if the shape does not match.
    private static func parseStamp(_ string: String) throws -> EMTInstant? {
        var cursor = ByteCursor(string)
        let negative = cursor.eat(45)  // "-"
        let yearDigits = cursor.digits()
        guard yearDigits.count >= 4 else { return nil }
        guard cursor.eat(64) || cursor.eat("emt") else { return nil }  // "@"
        let dayDigits = cursor.digits()
        guard dayDigits.count == 3 else { return nil }
        var fraction: ArraySlice<UInt8> = []
        if cursor.eat(46) {  // "."
            fraction = cursor.digits()
            guard (1...EMT.maxFractionDigits).contains(fraction.count) else { return nil }
        }
        guard cursor.atEnd else { return nil }

        // Canonical year: exactly four digits up to 9999, no leading zeros beyond, no "-0000".
        if yearDigits.count > 4 && yearDigits.first == 48 { throw EMTError.invalidFormat(string) }
        guard let magnitude = integer(yearDigits) else { throw EMTError.outOfSupportedRange }
        if negative && magnitude == 0 { throw EMTError.invalidFormat(string) }
        let weekYear = negative ? -magnitude : magnitude
        guard EMT.isSupported(weekYear: weekYear) else { throw EMTError.outOfSupportedRange }
        return try EMTInstant(
            weekYear: Int(weekYear), day: Int(integer(dayDigits)!),
            nanosecondOfDay: Wide.fractionToNanoseconds(fraction))
    }

    /// `(mjd|MJD ?)-?[0-9]+(\.[0-9]{1,18})?` — nil if the shape does not match.
    private static func parseDayCount(_ string: String) throws -> EMTInstant? {
        var cursor = ByteCursor(string)
        if cursor.eat("mjd") {
        } else if cursor.eat("MJD") {
            _ = cursor.eat(32)  // one optional space
        } else {
            return nil
        }
        let negative = cursor.eat(45)
        let whole = cursor.digits()
        guard !whole.isEmpty else { return nil }
        var fraction: ArraySlice<UInt8> = []
        if cursor.eat(46) {
            fraction = cursor.digits()
            guard (1...EMT.maxFractionDigits).contains(fraction.count) else { return nil }
        }
        guard cursor.atEnd else { return nil }

        if whole.count > 1 && whole.first == 48 { throw EMTError.invalidFormat(string) }
        guard let days = integer(whole), days <= EMTDuration.dayLimit else { throw EMTError.outOfSupportedRange }
        if !negative {
            return try EMTInstant(
                unixDay: days - EMT.mjdOfUnixEpoch, nanosecondOfDay: Wide.fractionToNanoseconds(fraction))
        }
        if days == 0 && fraction.allSatisfy({ $0 == 48 }) { throw EMTError.invalidFormat(string) }  // negative zero
        // The earliest nanosecond of the interval that −(days + f) names.
        let below = Wide.fractionToNanosecondsBelowZero(fraction)  // 0 … 1 day inclusive
        if below == 0 {
            return try EMTInstant(unixDay: -days - EMT.mjdOfUnixEpoch, nanosecondOfDay: 0)
        }
        return try EMTInstant(
            unixDay: -days - 1 - EMT.mjdOfUnixEpoch, nanosecondOfDay: EMT.nanosecondsPerDay - below)
    }
}

extension EMTDuration {
    /// Parses a written duration: `0.0625d`, `1dd`, `2cd`, `62.5md`, `10ud`, `-1.5d` (and
    /// `10µd`, with the micro sign U+00B5, which is the same unit as `ud`).
    ///
    /// Strict, as SPEC §3 requires: `-?DIGITS[.DIGITS](d|dd|cd|md|ud|µd)` with no white space, no
    /// `+`, no leading zeros beyond a single `0`, and at most 18 fraction digits.
    ///
    /// The result follows the same rule as for instants, applied to the magnitude: the
    /// smallest whole number of nanoseconds inside the interval the text names, and only if
    /// there is none, the value truncated toward zero. So `formatted` output parses back to
    /// the same text, and 14 fraction digits of a day carry a nanosecond duration exactly.
    /// - Throws: `EMTError.invalidFormat`, or `outOfSupportedRange` beyond `dayLimit`.
    public init(parsing string: String) throws {
        var cursor = ByteCursor(string)
        let negative = cursor.eat(45)  // "-"
        let whole = cursor.digits()
        guard !whole.isEmpty else { throw EMTError.invalidFormat(string) }
        var fraction: ArraySlice<UInt8> = []
        if cursor.eat(46) {  // "."
            fraction = cursor.digits()
            guard (1...EMT.maxFractionDigits).contains(fraction.count) else { throw EMTError.invalidFormat(string) }
        }
        let unit: Unit
        if cursor.eat("md") {
            unit = .millidays
        } else if cursor.eat("ud") || cursor.eat("\u{00B5}d") {
            unit = .microdays
        } else if cursor.eat("dd") {
            unit = .decidays
        } else if cursor.eat("cd") {
            unit = .centidays
        } else if cursor.eat("d") {
            unit = .days
        } else {
            throw EMTError.invalidFormat(string)
        }
        guard cursor.atEnd else { throw EMTError.invalidFormat(string) }
        if whole.count > 1 && whole.first == 48 { throw EMTError.invalidFormat(string) }
        guard let count = integer(whole) else { throw EMTError.outOfSupportedRange }

        // One unit is a whole number of nanoseconds (86.4e12, 86.4e9 or 86.4e6), so
        // |value| = count · unit + (fraction · unit), and only the second term needs the
        // earliest-in-interval rule.
        let unitNanos = UInt64(EMT.nanosecondsPerDay) / unit.perDay
        let perDay = Int64(unit.perDay)
        let days = count / perDay
        guard days <= EMTDuration.dayLimit else { throw EMTError.outOfSupportedRange }
        var nanos = (count % perDay) * Int64(unitNanos)
        if !fraction.isEmpty {
            nanos += Wide.earliest(
                units: Wide.value(fraction), scale: Wide.pow10[fraction.count], whole: unitNanos
            ).nanos
        }
        // Symmetric range: a magnitude above dayLimit days could not be negated (it trapped).
        guard EMTDuration.inRange(wholeDays: days, nanos: nanos) else { throw EMTError.outOfSupportedRange }
        let magnitude = EMTDuration(uncheckedWholeDays: days, nanos: nanos)
        self = negative ? -magnitude : magnitude
    }
}
