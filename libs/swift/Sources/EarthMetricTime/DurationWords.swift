// SPDX-License-Identifier: MIT OR Apache-2.0
// Durations in words (SPEC §3b, draft 7). A port of `duration_words` and
// `parse_duration_words` in `reference/emt_ref.py`.

extension EMTDuration {
    /// How a duration's unit is named in words.
    public enum WordsStyle: String, Sendable, Hashable, Codable, CaseIterable {
        /// The everyday names, with no plural except for days: `2 centi`, `1 deci`, `3 days`.
        case short
        /// The formal names: `2 centidays`, `1 deciday`, `3 days`.
        case formal
    }

    /// The duration in words: `2 centi` (short) or `2 centidays` (formal).
    ///
    /// The number is exactly the one `formatted(unit, precision:)` writes (truncated toward
    /// zero); the name is singular only when that number is exactly `1` or `-1` (`1.0 days`,
    /// `0.5 days`). With `unit` nil ("auto"), the unit is the largest of which the duration
    /// holds at least one whole (`d`, `dd`, `cd`, `md`, else `ud`): 30 minutes is `2 centi`,
    /// 3 hours `1 deci`, 36 hours `1 day`.
    /// - Precondition: `0 ≤ precision ≤ 18`.
    public func words(_ unit: Unit? = nil, style: WordsStyle = .short, precision: Int = 0) -> String {
        let unit = unit ?? automaticUnit
        let text = formatted(unit, precision: precision)
        let number = String(text.dropLast(unit.rawValue.count))
        let names = EMTDuration.unitNames(unit, style)
        let isOne = number == "1" || number == "-1"
        return number + " " + (isOne ? names.singular : names.plural)
    }

    /// The largest unit of which the magnitude holds at least one whole; microdays below that.
    public var automaticUnit: Unit {
        let m = magnitudeParts
        for unit in Unit.allCases where m.days > 0 || m.nanos >= unit.nanoseconds {
            return unit
        }
        return .microdays
    }

    static func unitNames(_ unit: Unit, _ style: WordsStyle) -> (singular: String, plural: String) {
        switch (unit, style) {
        case (.days, _): return ("day", "days")
        case (.decidays, .short): return ("deci", "deci")
        case (.centidays, .short): return ("centi", "centi")
        case (.millidays, .short): return ("milli", "milli")
        case (.microdays, .short): return ("micro", "micro")
        case (.decidays, .formal): return ("deciday", "decidays")
        case (.centidays, .formal): return ("centiday", "centidays")
        case (.millidays, .formal): return ("milliday", "millidays")
        case (.microdays, .formal): return ("microday", "microdays")
        }
    }

    /// Strictly reads a duration in words, either style: `2 centi`, `1 deciday`, `0.5 days`,
    /// `-2 centi`. One space, lower case; a singular name only with the number exactly `1` or
    /// `-1`, a plural name never with them (short names have one form). The number obeys
    /// `EMTDuration(parsing:)`'s rules and the result is the same: the earliest nanosecond of
    /// the interval it names.
    /// - Throws: `EMTError.invalidFormat`, or `outOfSupportedRange` beyond `dayLimit`.
    public init(parsingWords string: String) throws {
        let parts = string.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 2 else { throw EMTError.invalidFormat(string) }
        let number = String(parts[0]), word = String(parts[1])
        // -?[0-9]+(\.[0-9]{1,18})?
        var body = Substring(number)
        if body.first == "-" { body = body.dropFirst() }
        let pieces = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let isDigits: (Substring) -> Bool = { !$0.isEmpty && $0.utf8.allSatisfy { $0 >= 48 && $0 <= 57 } }
        guard isDigits(pieces[0]), pieces.count == 1 || (isDigits(pieces[1]) && pieces[1].count <= 18) else {
            throw EMTError.invalidFormat(string)
        }
        let isOne = number == "1" || number == "-1"
        for unit in Unit.allCases {
            for style in WordsStyle.allCases {
                let names = EMTDuration.unitNames(unit, style)
                let singularOK = word == names.singular && (isOne || names.singular == names.plural)
                let pluralOK = word == names.plural && (!isOne || names.singular == names.plural)
                if singularOK || pluralOK {
                    self = try EMTDuration(parsing: number + unit.rawValue)
                    return
                }
            }
        }
        throw EMTError.invalidFormat(string)
    }
}
