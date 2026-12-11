// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime

/// Spoken English forms, for accessibility labels and anywhere a reading is read aloud.
///
/// The three-digit time follows SPEC §3 and is checked against all 1 000 `spoken` vectors:
/// the first digit as a word, then the last two digits as a number, then the letters E, M, T.
///
///     534  five thirty-four E M T     500  five hundred E M T
///     505  five oh five E M T         041  zero forty-one E M T
///     005  zero oh five E M T         000  zero hundred E M T
///
/// The rest is this package's own extension of that rule: further decimals are read digit by
/// digit after "point" (`534.12emt` is "five thirty-four point one two E M T"), and a reading
/// of fewer than three digits is read as a decimal fraction ("point five three E M T").
public enum EMTSpoken {
    static let ones = [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
        "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
    ]
    static let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]

    /// 0…99 in words: `thirty-four`.
    static func words(_ n: Int) -> String {
        precondition((0...99).contains(n))
        if n < 20 { return ones[n] }
        return tens[n / 10] + (n % 10 == 0 ? "" : "-" + ones[n % 10])
    }

    /// Three milliday digits in words: `five thirty-four`.
    static func millidays(_ value: Int) -> String {
        precondition((0...999).contains(value))
        let lead = ones[value / 100]
        let rest = value % 100
        if rest == 0 { return lead + " hundred" }
        if rest < 10 { return lead + " oh " + ones[rest] }
        return lead + " " + words(rest)
    }

    static func digitByDigit<S: StringProtocol>(_ digits: S) -> String {
        digits.compactMap { $0.wholeNumberValue }.map { ones[$0] }.joined(separator: " ")
    }

    /// The time of day aloud. Three digits or more: `five thirty-four E M T`. A coarser
    /// reading (a widget that cannot promise three digits) is read as a decimal fraction of the
    /// day: `point five three E M T`. With no digits there is no time to say, and the result is empty.
    public static func time(_ instant: EMTInstant, fractionDigits: Int = 3) -> String {
        guard fractionDigits > 0 else { return "" }
        let digits = instant.clockFace(precision: min(fractionDigits, EMT.maxFractionDigits)).dropFirst()
        guard digits.count >= 3 else { return "point " + digitByDigit(digits) + " E M T" }
        let head = millidays(Int(digits.prefix(3))!)
        let tail = digits.dropFirst(3)
        return head + (tail.isEmpty ? "" : " point " + digitByDigit(tail)) + " E M T"
    }

    /// The time alone for a nanosecond of the day: `five thirty-four E M T`.
    public static func time(nanosecondOfDay: Int64, fractionDigits: Int = 3) -> String {
        guard let instant = try? EMTInstant(unixDay: 0, nanosecondOfDay: nanosecondOfDay) else { return "" }
        return time(instant, fractionDigits: fractionDigits)
    }

    /// The date aloud: `day 346 of 2026`. The number is left as digits for the speech
    /// synthesiser, which reads years and counts correctly in the listener's voice.
    public static func date(_ instant: EMTInstant) -> String {
        let f = instant.fields
        return "day \(f.day) of \(f.weekYear)"
    }

    /// The stamp aloud, following the specification's own gloss ("2026 at day 346.534"):
    /// `2026 at day 346, five thirty-four E M T`.
    public static func stamp(_ instant: EMTInstant, fractionDigits: Int = 3) -> String {
        let f = instant.fields
        let time = time(instant, fractionDigits: fractionDigits)
        return "\(f.weekYear) at day \(f.day)" + (time.isEmpty ? "" : ", " + time)
    }

    /// A whole clock face aloud, with the day also written out (SPEC §3a):
    /// `five thirty-four E M T. Thursday, day 346 of 2026, week 50: the 11th Thursday of the fourth quarter.`
    /// In the leap week: `… Friday, day 368 of 2026, week 53: the Friday of the leap week.`
    public static func face(_ reading: EMTReading) -> String {
        let l = reading.instant.labels
        let time = time(reading.instant, fractionDigits: reading.fractionDigits)
        let inQuarter = l.weekOfQuarter.map { "the \(EMT.ordinal($0)) \(l.weekdayName) of \(EMTNames.spokenQuarter(l))" }
            ?? "the \(l.weekdayName) of the leap week"
        let calendar = "\(l.weekdayName), \(date(reading.instant)), week \(l.isoWeek): \(inQuarter)."
        return time.isEmpty ? calendar : time + ". " + calendar
    }

    /// The day written out, as it should be said (SPEC §3a's quarter form, with the quarter
    /// named in full): `the 11th Thursday of the fourth quarter of 2026`; in the leap week,
    /// the specification's long form `the Friday of the leap week, 2026`.
    public static func words(_ instant: EMTInstant) -> String {
        let l = instant.labels
        let wy = instant.weekYear
        guard let n = l.weekOfQuarter else { return "the \(l.weekdayName) of the leap week, \(wy)" }
        return "the \(EMT.ordinal(n)) \(l.weekdayName) of \(EMTNames.spokenQuarter(l)) of \(wy)"
    }

    /// A duration aloud: `62.5 millidays`, `1 day`, `0.25 days`.
    public static func duration(_ duration: EMTDuration, unit: EMTDuration.Unit = .millidays, precision: Int = 1) -> String {
        var number = duration.formatted(unit, precision: precision)
        number.removeLast(unit.rawValue.count)
        if number.contains(".") {  // "62.0" is said "62"; "62.50" is said "62.5"
            while number.hasSuffix("0") { number.removeLast() }
            if number.hasSuffix(".") { number.removeLast() }
        }
        let name: String
        switch unit {
        case .days: name = "day"
        case .decidays: name = "deciday"
        case .centidays: name = "centiday"
        case .millidays: name = "milliday"
        case .microdays: name = "microday"
        }
        let spoken = number.hasPrefix("-") ? "minus " + number.dropFirst() : number
        return spoken + " " + name + (number == "1" || number == "-1" ? "" : "s")
    }
}
