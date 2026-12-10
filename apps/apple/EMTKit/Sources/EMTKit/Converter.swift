// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime
import Foundation

/// The logic behind the converter screens: text typed by a person in, labelled rows out.
public enum EMTConverter {
    /// What a typed string turned out to be.
    public enum InputKind: String, Sendable, Hashable, Codable {
        /// `2026@346.534`
        case stamp
        /// `2026emt346.534`
        case restricted
        /// `2026%40346.534`
        case url
        /// `mjd61384.534`
        case dayCount
        /// `534emt` — a time of day, placed on the current EMT day.
        case timeToday
        /// `the 11th Thursday of Q4 2026`, `Thursday of week 50, 2026`, … — a whole day in words.
        case words
    }

    /// The result of reading a typed string.
    public struct Parsed: Sendable, Hashable {
        public let kind: InputKind
        /// The start of the interval the text names.
        public let instant: EMTInstant
        /// How long that interval is: `2026@346.534` names one milliday, `2026@346` a whole day.
        public let span: EMTDuration
    }

    /// Reads what someone typed into the converter.
    ///
    /// The library's parsers are strict and this does not loosen them: the only allowance,
    /// made here at the user-interface edge, is that surrounding white space (a stray space or
    /// the newline that comes with a paste) is trimmed first. A time alone such as `534emt`
    /// has no date, so it is placed on the EMT day of `now`. A date in words
    /// (`the 11th Thursday of Q4 2026`) is read with the library's strict `parseWords`.
    public static func parse(_ text: String, now: EMTInstant) throws -> Parsed {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let nanos = try? EMTInstant.nanosecondOfDay(parsingTimeAlone: trimmed) {
            let digits = trimmed.prefix { $0 != "e" && $0 != " " }.filter { $0 != "." }.count
            return Parsed(
                kind: .timeToday,
                instant: try EMTInstant(unixDay: now.unixDay, nanosecondOfDay: nanos),
                span: span(fractionDigits: digits))
        }
        if let instant = try? EMTInstant(parsingWords: trimmed) {
            return Parsed(kind: .words, instant: instant, span: .days(1))
        }
        let instant = try EMTInstant(parsingURLForm: trimmed)
        let kind: InputKind
        if trimmed.hasPrefix("mjd") || trimmed.hasPrefix("MJD") {
            kind = .dayCount
        } else if trimmed.contains("%40") {
            kind = .url
        } else if trimmed.contains("emt") {
            kind = .restricted
        } else {
            kind = .stamp
        }
        let fraction = trimmed.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        return Parsed(kind: kind, instant: instant, span: span(fractionDigits: fraction.count == 2 ? fraction[1].count : 0))
    }

    /// The length of the interval a reading with this many fraction digits names, floored to
    /// the nanosecond (and never less than one).
    static func span(fractionDigits: Int) -> EMTDuration {
        var nanos = EMT.nanosecondsPerDay
        for _ in 0..<min(fractionDigits, 18) { nanos /= 10 }
        return EMTDuration(nanoseconds: max(nanos, 1))
    }

    /// A short description of an interval length: `one milliday (86.4 s)`.
    public static func describe(span: EMTDuration) -> String {
        let known: [(EMTDuration, String)] = [
            (.days(1), "one whole day"),
            (.millidays(100), "one deciday (2 h 24 min)"),
            (.millidays(10), "one centiday (14 min 24 s)"),
            (.millidays(1), "one milliday (86.4 s)"),
            (.microdays(100), "100 microdays (8.64 s)"),
            (.microdays(10), "10 microdays (0.864 s)"),
            (.microdays(1), "one microday (86.4 ms)"),
        ]
        return known.first { $0.0 == span }?.1 ?? "less than a microday"
    }

    /// One line of converter output.
    public struct Row: Sendable, Hashable, Identifiable {
        public let id: String
        /// What the line is, in plain words: `Stamp`.
        public let label: String
        /// The value, to be shown verbatim in a monospaced face: `2026@346.534`.
        public let value: String
        /// What VoiceOver should say instead of spelling the value out.
        public let spoken: String
    }

    /// Every written form of an instant, for the "to EMT" side of the converter.
    /// `precision` is the number of fraction digits (3 for everyday use, 5 with a seconds hand).
    public static func emtRows(for instant: EMTInstant, precision: Int = 3) -> [Row] {
        let p = min(max(precision, 0), EMT.maxFractionDigits)
        let l = instant.labels
        return [
            Row(id: "stamp", label: "Stamp", value: instant.stamp(precision: p),
                spoken: EMTSpoken.stamp(instant, fractionDigits: p)),
            Row(id: "time", label: "Time alone", value: instant.timeAlone(precision: max(p, 3)),
                spoken: EMTSpoken.time(instant, fractionDigits: max(p, 3))),
            Row(id: "date", label: "Date", value: instant.dateStamp, spoken: EMTSpoken.date(instant)),
            Row(id: "calendar", label: "Calendar", value: instant.words(.display),
                spoken: "\(l.weekdayName), week \(l.isoWeek), \(EMTNames.spokenQuarter(l))"),
            Row(id: "words", label: "In words", value: instant.words(.quarter), spoken: EMTSpoken.words(instant)),
            Row(id: "mjd", label: "Day count", value: instant.mjdStamp(precision: p),
                spoken: "Modified Julian Date " + String(instant.mjdStamp(precision: p).dropFirst(3))),
            Row(id: "restricted", label: "Where @ is not allowed", value: instant.restrictedStamp(precision: p),
                spoken: "restricted form, " + EMTSpoken.stamp(instant, fractionDigits: p)),
        ]
    }

    /// The old-world equivalents of an instant, for the "from EMT" side of the converter.
    /// The local line uses the given time zone and locale; the others are the same everywhere.
    public static func ordinaryRows(for instant: EMTInstant, timeZone: TimeZone, locale: Locale) -> [Row] {
        let date = instant.date(rounding: .up)
        var style = Date.FormatStyle(date: .complete, time: .standard, locale: locale)
        style.timeZone = timeZone
        let local = date.formatted(style)
        let zone = timeZone.identifier
        let iso = UTCCivilTime(instant).iso8601
        // Whole seconds since the Unix epoch (floor); fits in 64 bits across the supported range.
        let unixSeconds = instant.unixDay * 86_400 + instant.nanosecondOfDay / 1_000_000_000
        return [
            Row(id: "local", label: "Your time (\(zone))", value: local, spoken: local),
            Row(id: "utc", label: "UTC (ISO 8601)", value: iso, spoken: iso),
            Row(id: "unix", label: "Unix seconds", value: String(unixSeconds), spoken: "Unix time \(unixSeconds)"),
        ]
    }
}
