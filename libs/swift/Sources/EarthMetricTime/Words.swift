// SPDX-License-Identifier: MIT OR Apache-2.0
// Weeks, quarters and dates in words (SPEC §3a, draft 6). A port of `labels`, `ordinal`,
// `words`, `parse_words`, `nth_weekday_of_quarter`, `nth_weekday_of_year` and
// `next_quarterly` in `reference/emt_ref.py`.
//
// Days count from 0 because a day number is a measurement. Weeks, weekdays and quarters are
// labels and, like every calendar's labels, count from 1 when shown. The 0-based `week`,
// `weekday` and `quarter` fields stay for arithmetic; the labels here are for display.

/// The 1-based display labels of a day (SPEC §3a). The leap week (days 364–370) has no
/// quarter number and no week of the quarter: it is "the leap week".
public struct EMTLabels: Sendable, Hashable, Codable {
    /// Week of the week-year, 1…53: the ISO 8601 week number.
    public let isoWeek: Int
    /// 1 = Monday … 7 = Sunday (ISO 8601).
    public let isoWeekday: Int
    /// 1…4, or nil in the leap week.
    public let quarterNumber: Int?
    /// 1…13, or nil in the leap week.
    public let weekOfQuarter: Int?
    /// `Monday` … `Sunday` (English).
    public let weekdayName: String
    /// Whether the day is in the leap week.
    public let isLeapWeek: Bool
    /// The four-week moon, 1…13, or nil in the leap week (draft 7, optional label).
    public let moon: Int?
    /// Day of the moon, 1…28, or nil in the leap week. Every moon begins on a Monday.
    public let dayOfMoon: Int?

    init(day: Int) {
        let leap = day >= 364
        isoWeek = day / 7 + 1
        isoWeekday = day % 7 + 1
        quarterNumber = leap ? nil : day / 91 + 1
        weekOfQuarter = leap ? nil : (day % 91) / 7 + 1
        weekdayName = EMT.weekdayNames[day % 7]
        isLeapWeek = leap
        moon = leap ? nil : day / 28 + 1
        dayOfMoon = leap ? nil : day % 28 + 1
    }
}

extension EMT {
    /// English weekday names, index 0 = Monday (the 0-based `weekday` field).
    public static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    /// Casual names for the quarters, index 0 = Q1: Winter, Spring, Summer, Fall. They name
    /// quarters, not astronomical seasons, and follow the northern hemisphere. "Autumn" is
    /// accepted when reading.
    public static let seasonNames = ["Winter", "Spring", "Summer", "Fall"]

    /// The 1-based display labels of a day of a week-year.
    /// - Throws: `EMTError.noSuchDay` or `outOfSupportedRange`.
    public static func labels(weekYear: Int, day: Int) throws -> EMTLabels {
        try checkDay(weekYear: weekYear, day: day)
        return EMTLabels(day: day)
    }

    /// An English ordinal: `1st`, `2nd`, `3rd`, `4th`, `11th`, `12th`, `13th`, `21st`.
    public static func ordinal(_ n: Int) -> String {
        let r100 = ((n % 100) + 100) % 100
        let r10 = r100 % 10
        let suffix: String
        if (10...20).contains(r100) {
            suffix = "th"
        } else {
            switch r10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(n)\(suffix)"
    }

    /// The written-out forms of SPEC §3a, shown for `2026@346`.
    public enum WordsStyle: String, Sendable, Hashable, Codable, CaseIterable {
        /// `2026 day 346` — the day number, year first as in the stamp.
        case day
        /// `the 11th Thursday of Q4 2026` — the nth weekday of the quarter (n is 1…13).
        /// In the leap week: `leap Thursday 2026`.
        case quarter
        /// `the 11th Thursday of Fall 2026` — casual; the quarter called by its season name.
        /// In the leap week: `leap Thursday 2026`.
        case season
        /// `the 50th Thursday of 2026` — the nth weekday of the week-year (n is the ISO week).
        /// Raw value `"year"`, the reference's name for the style; the case is not called plain
        /// `year` because nothing in this package is (see `weekYear`).
        case ofYear = "year"
        /// `Thursday of week 50, 2026`.
        case week
        /// `Thursday · week 50 · Q4`, or `Monday · leap week` — the display line.
        case display
        /// `moon 13, day 10, 2026` — the four-week moon and its day (draft 7). In the leap
        /// week: `leap Thursday 2026`.
        case moon
    }

    /// A day of a week-year written out in English, with exactly the reference's wording.
    /// - Throws: `EMTError.noSuchDay` or `outOfSupportedRange`.
    public static func words(weekYear: Int, day: Int, style: WordsStyle = .quarter) throws -> String {
        try checkDay(weekYear: weekYear, day: day)
        return words(labels: EMTLabels(day: day), weekYear: weekYear, day: day, style: style)
    }

    static func words(labels l: EMTLabels, weekYear: Int, day: Int, style: WordsStyle) -> String {
        let wd = l.weekdayName
        let y = EMTInstant.formatWeekYear(Int64(weekYear))
        switch style {
        case .day:
            return "\(y) day \(Wide.padded(UInt64(day), width: 3))"
        case .display:
            guard let q = l.quarterNumber else { return "\(wd) · leap week" }
            return "\(wd) · week \(l.isoWeek) · Q\(q)"
        case .quarter, .season:
            guard let q = l.quarterNumber, let n = l.weekOfQuarter else { return "leap \(wd) \(y)" }
            let name = style == .quarter ? "Q\(q)" : seasonNames[q - 1]
            return "the \(ordinal(n)) \(wd) of \(name) \(y)"
        case .ofYear:
            return "the \(ordinal(l.isoWeek)) \(wd) of \(y)"
        case .week:
            return "\(wd) of week \(l.isoWeek), \(y)"
        case .moon:
            guard let moon = l.moon, let dayOfMoon = l.dayOfMoon else { return "leap \(wd) \(y)" }
            return "moon \(moon), day \(dayOfMoon), \(y)"
        }
    }

    /// Strict inverse of `words`: reads exactly the forms it writes (any style but `display`,
    /// including the moon form `moon 13, day 10, 2026`)
    /// and returns the week-year and day. Casing and spacing must be exact and the ordinal
    /// suffix must be the right one for its number; "Autumn" is read as well as "Fall".
    /// Free-form natural language is out of scope.
    /// - Throws: `EMTError.invalidFormat`, `noSuchDay` or `outOfSupportedRange`.
    public static func parseWords(_ string: String) throws -> (weekYear: Int, day: Int) {
        let bytes = Array(string.utf8)
        for pattern in WordsPattern.allCases {
            guard let m = pattern.match(bytes) else { continue }
            let weekYear = try weekYearValue(m.weekYearText, string)
            let day: Int
            switch pattern {
            case .day:
                day = m.number
            case .leap:
                day = 364 + m.weekday
            case .week:
                day = (m.number - 1) * 7 + m.weekday
            case .moon:
                // a year has 13 moons of 28 days
                guard (1...13).contains(m.number), (1...28).contains(m.second) else { throw EMTError.invalidFormat(string) }
                day = (m.number - 1) * 28 + m.second - 1
            case .ofYear, .quarter, .season:
                guard ordinal(m.number) == "\(m.number)\(m.suffix)" else { throw EMTError.invalidFormat(string) }
                if pattern == .ofYear {
                    day = (m.number - 1) * 7 + m.weekday
                } else {
                    guard m.number <= 13 else { throw EMTError.invalidFormat(string) }  // a quarter has 13 weeks
                    day = m.quarterIndex * 91 + (m.number - 1) * 7 + m.weekday
                }
            }
            try checkDay(weekYear: weekYear, day: day)
            return (weekYear, day)
        }
        throw EMTError.invalidFormat(string)
    }

    // MARK: Recurrences

    /// The day number of the nth given weekday of a quarter: n = 1…13, or −1…−13 counting
    /// from the end ("last" is −1, the 13th). `isoWeekday` is 1 = Monday … 7 = Sunday.
    /// Every year gives the same day numbers.
    /// - Throws: `EMTError.outOfSupportedRange` for an argument out of range.
    public static func nthWeekdayOfQuarter(weekYear: Int, quarterNumber: Int, n: Int, isoWeekday: Int) throws -> Int {
        guard isSupported(weekYear: Int64(weekYear)), (1...4).contains(quarterNumber), (1...7).contains(isoWeekday),
            n != 0, (-13...13).contains(n)
        else { throw EMTError.outOfSupportedRange }
        let week = n > 0 ? n - 1 : 13 + n
        return (quarterNumber - 1) * 91 + week * 7 + isoWeekday - 1
    }

    /// The day number of the nth given weekday of a week-year: n = 1…52 (53 in a long year),
    /// or negative counting from the end. The nth weekday of the year is in ISO week n.
    /// - Throws: `EMTError.outOfSupportedRange` for an argument out of range.
    public static func nthWeekdayOfYear(weekYear: Int, n: Int, isoWeekday: Int) throws -> Int {
        let weeks = try length(ofWeekYear: weekYear) / 7
        guard (1...7).contains(isoWeekday), n != 0, (-weeks...weeks).contains(n) else {
            throw EMTError.outOfSupportedRange
        }
        let week = n > 0 ? n - 1 : weeks + n
        return week * 7 + isoWeekday - 1
    }

    /// The start (`.000`, 00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an
    /// instant: "every third Monday of the quarter" is `nextQuarterly(after: now, n: 3, isoWeekday: 1)`.
    /// - Throws: `EMTError.outOfSupportedRange` for an argument out of range, or at the end of
    ///   the supported range.
    public static func nextQuarterly(after instant: EMTInstant, n: Int, isoWeekday: Int) throws -> EMTInstant {
        let y = instant.weekYear
        for yy in [y, y + 1] {
            for q in 1...4 {
                let t = try EMTInstant(
                    weekYear: yy, day: try nthWeekdayOfQuarter(weekYear: yy, quarterNumber: q, n: n, isoWeekday: isoWeekday))
                if t > instant { return t }
            }
        }
        preconditionFailure("unreachable: every week-year has four quarters")
    }

    // MARK: Helpers

    static func checkDay(weekYear: Int, day: Int) throws {
        let y = Int64(weekYear)
        guard isSupported(weekYear: y) else { throw EMTError.outOfSupportedRange }
        guard day >= 0 && Int64(day) < yearLength(y) else { throw EMTError.noSuchDay(weekYear: weekYear, day: day) }
    }

    /// `-?[0-9]{4,}`, canonical: no `-0000`, no leading zero beyond four digits.
    private static func weekYearValue(_ text: ArraySlice<UInt8>, _ string: String) throws -> Int {
        let negative = text.first == UInt8(ascii: "-")
        let digits = negative ? text.dropFirst() : text
        if digits.count > 4 && digits.first == UInt8(ascii: "0") { throw EMTError.invalidFormat(string) }
        var value: Int64 = 0
        for c in digits {
            value = value * 10 + Int64(c - 48)
            if value > Int64(supportedWeekYears.upperBound) + 1 { throw EMTError.outOfSupportedRange }
        }
        if negative && value == 0 { throw EMTError.invalidFormat(string) }
        let signed = negative ? -value : value
        guard isSupported(weekYear: signed) else { throw EMTError.outOfSupportedRange }
        return Int(signed)
    }
}

extension EMTInstant {
    /// The 1-based display labels of the instant's day (SPEC §3a).
    public var labels: EMTLabels { EMTLabels(day: day) }

    /// Week of the week-year, 1…53: the ISO 8601 week number. (`week` counts from 0.)
    public var isoWeek: Int { day / 7 + 1 }

    /// 1 = Monday … 7 = Sunday. (`weekday` counts from 0.)
    public var isoWeekday: Int { weekday + 1 }

    /// 1…4, or nil in the leap week. (`quarter` counts from 0 and is 4 in the leap week.)
    public var quarterNumber: Int? { labels.quarterNumber }

    /// Week of the quarter, 1…13, or nil in the leap week.
    public var weekOfQuarter: Int? { labels.weekOfQuarter }

    /// `Monday` … `Sunday` (English).
    public var weekdayName: String { EMT.weekdayNames[weekday] }

    /// The four-week moon, 1…13, or nil in the leap week.
    public var moon: Int? { labels.moon }

    /// Day of the moon, 1…28, or nil in the leap week.
    public var dayOfMoon: Int? { labels.dayOfMoon }

    /// The instant's day written out in English: `the 11th Thursday of Q4 2026` (SPEC §3a).
    public func words(_ style: EMT.WordsStyle = .quarter) -> String {
        let f = fields
        return EMT.words(labels: EMTLabels(day: f.day), weekYear: f.weekYear, day: f.day, style: style)
    }

    /// The start (`.000`) of a day written out in words, read strictly (`EMT.parseWords`).
    public init(parsingWords string: String) throws {
        let (weekYear, day) = try EMT.parseWords(string)
        try self.init(weekYear: weekYear, day: day)
    }

    /// The start of the next nth-weekday-of-the-quarter strictly after this instant.
    public func nextQuarterly(n: Int, isoWeekday: Int) throws -> EMTInstant {
        try EMT.nextQuarterly(after: self, n: n, isoWeekday: isoWeekday)
    }
}

extension EMTFields {
    /// The 1-based display labels of this day (SPEC §3a).
    public var labels: EMTLabels { EMTLabels(day: day) }
    /// 1…53, the ISO 8601 week number.
    public var isoWeek: Int { week + 1 }
    /// 1 = Monday … 7 = Sunday.
    public var isoWeekday: Int { weekday + 1 }
    /// 1…4, or nil in the leap week.
    public var quarterNumber: Int? { isLeapWeek ? nil : quarter + 1 }
    /// 1…13, or nil in the leap week.
    public var weekOfQuarter: Int? { isLeapWeek ? nil : (day % 91) / 7 + 1 }
    /// `Monday` … `Sunday` (English).
    public var weekdayName: String { EMT.weekdayNames[weekday] }
    /// 1…13, or nil in the leap week.
    public var moon: Int? { isLeapWeek ? nil : day / 28 + 1 }
    /// 1…28, or nil in the leap week.
    public var dayOfMoon: Int? { isLeapWeek ? nil : day % 28 + 1 }
}

// MARK: - Matching the written forms

/// The seven written forms, tried in the reference's order. Matching works on UTF-8 bytes,
/// so "ASCII digits only" and exact casing come for free.
private enum WordsPattern: CaseIterable {
    case day, quarter, season, ofYear, week, leap, moon

    struct Match {
        var weekYearText: ArraySlice<UInt8> = []
        var number = 0  // the ordinal, the week, or the day number
        var suffix = ""
        var weekday = 0  // 0 = Monday
        var quarterIndex = 0  // 0 = Q1
        var second = 0  // the day of the moon
    }

    func match(_ bytes: [UInt8]) -> Match? {
        var c = Cursor(bytes: bytes)
        var m = Match()
        switch self {
        case .day:
            // Y day DDD
            guard let y = c.weekYearDigits(), c.eat(" day "), let d = c.digits(exactly: 3) else { return nil }
            m.weekYearText = y
            m.number = d
        case .quarter, .season, .ofYear:
            // the ORD WD of (Q[1-4] |SEASON |)Y
            guard c.eat("the "), let n = c.smallNumber(), let suf = c.suffix(), c.eat(" "),
                let wd = c.weekday(), c.eat(" of ")
            else { return nil }
            m.number = n
            m.suffix = suf
            m.weekday = wd
            if self == .quarter {
                guard c.eat("Q"), let q = c.digits(exactly: 1), (1...4).contains(q), c.eat(" ") else { return nil }
                m.quarterIndex = q - 1
            } else if self == .season {
                guard let s = c.season(), c.eat(" ") else { return nil }
                m.quarterIndex = s
            }
            guard let y = c.weekYearDigits() else { return nil }
            m.weekYearText = y
        case .week:
            // WD of week N, Y
            guard let wd = c.weekday(), c.eat(" of week "), let n = c.smallNumber(), c.eat(", "), let y = c.weekYearDigits()
            else { return nil }
            m.weekday = wd
            m.number = n
            m.weekYearText = y
        case .moon:
            // moon N, day N, Y
            guard c.eat("moon "), let n = c.smallNumber(), c.eat(", day "), let d = c.smallNumber(), c.eat(", "),
                let y = c.weekYearDigits()
            else { return nil }
            m.number = n
            m.second = d
            m.weekYearText = y
        case .leap:
            // leap WD Y
            guard c.eat("leap "), let wd = c.weekday(), c.eat(" "), let y = c.weekYearDigits() else { return nil }
            m.weekday = wd
            m.weekYearText = y
        }
        return c.atEnd ? m : nil
    }

    private struct Cursor {
        let bytes: [UInt8]
        var index = 0

        var atEnd: Bool { index == bytes.count }

        func isDigit(_ i: Int) -> Bool { i < bytes.count && bytes[i] >= 48 && bytes[i] <= 57 }

        mutating func eat(_ literal: String) -> Bool {
            let wanted = Array(literal.utf8)
            guard bytes.count - index >= wanted.count, bytes[index..<index + wanted.count].elementsEqual(wanted)
            else { return false }
            index += wanted.count
            return true
        }

        /// `-?[0-9]{4,}` (greedy).
        mutating func weekYearDigits() -> ArraySlice<UInt8>? {
            let start = index
            if index < bytes.count && bytes[index] == UInt8(ascii: "-") { index += 1 }
            let digitStart = index
            while isDigit(index) { index += 1 }
            guard index - digitStart >= 4 else {
                index = start
                return nil
            }
            return bytes[start..<index]
        }

        /// Exactly `count` ASCII digits, not followed by another digit.
        mutating func digits(exactly count: Int) -> Int? {
            var value = 0
            for i in 0..<count {
                guard isDigit(index + i) else { return nil }
                value = value * 10 + Int(bytes[index + i] - 48)
            }
            guard !isDigit(index + count) else { return nil }
            index += count
            return value
        }

        /// `[1-9][0-9]?`, not followed by another digit.
        mutating func smallNumber() -> Int? {
            guard isDigit(index), bytes[index] != 48 else { return nil }
            var value = Int(bytes[index] - 48)
            var length = 1
            if isDigit(index + 1) {
                value = value * 10 + Int(bytes[index + 1] - 48)
                length = 2
            }
            guard !isDigit(index + length) else { return nil }
            index += length
            return value
        }

        mutating func suffix() -> String? {
            for s in ["st", "nd", "rd", "th"] where eat(s) { return s }
            return nil
        }

        mutating func weekday() -> Int? {
            for (i, name) in EMT.weekdayNames.enumerated() where eat(name) { return i }
            return nil
        }

        mutating func season() -> Int? {
            for (i, name) in (EMT.seasonNames + ["Autumn"]).enumerated() where eat(name) { return min(i, 3) }
            return nil
        }
    }
}
