// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime
import Foundation

/// A moment of an ordinary day, by the local wall clock: "wake up, 07:00".
public struct DayAnchor: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var title: String
    /// Minutes after local midnight, 0 ..< 1440.
    public var minuteOfDay: Int

    public init(id: String, title: String, hour: Int, minute: Int = 0) {
        self.id = id
        self.title = title
        self.minuteOfDay = min(max(hour * 60 + minute, 0), 1439)
    }

    public var hour: Int { minuteOfDay / 60 }
    public var minute: Int { minuteOfDay % 60 }

    /// A starting set that most people recognise their day in.
    public static let defaults: [DayAnchor] = [
        DayAnchor(id: "wake", title: "Wake up", hour: 7),
        DayAnchor(id: "start", title: "Start work", hour: 9),
        DayAnchor(id: "lunch", title: "Lunch", hour: 12, minute: 30),
        DayAnchor(id: "finish", title: "Finish work", hour: 17, minute: 30),
        DayAnchor(id: "dinner", title: "Dinner", hour: 19),
        DayAnchor(id: "sleep", title: "Go to bed", hour: 23),
    ]

    /// The most anchors a day may have, and the longest a title may be.
    public static let maximumCount = 12
    public static let maximumTitleLength = 40

    /// The list with one more anchor, at noon, with an id no other anchor has.
    /// Unchanged if the list is already full.
    public static func adding(to anchors: [DayAnchor], title: String = "New time", hour: Int = 12, minute: Int = 0) -> [DayAnchor] {
        guard anchors.count < maximumCount else { return anchors }
        var number = 1
        while anchors.contains(where: { $0.id == "custom-\(number)" }) { number += 1 }
        return anchors + [DayAnchor(id: "custom-\(number)", title: cleaned(title), hour: hour, minute: minute)]
    }

    /// The list without the anchor with this id.
    public static func removing(id: String, from anchors: [DayAnchor]) -> [DayAnchor] {
        anchors.filter { $0.id != id }
    }

    /// The list with one anchor changed. A title is trimmed and cut to `maximumTitleLength`;
    /// a time is clamped to the day. Unknown ids change nothing.
    public static func updating(id: String, in anchors: [DayAnchor], title: String? = nil, minuteOfDay: Int? = nil) -> [DayAnchor] {
        anchors.map { anchor in
            guard anchor.id == id else { return anchor }
            var changed = anchor
            if let title { changed.title = String(title.prefix(maximumTitleLength)) }
            if let minuteOfDay { changed.minuteOfDay = min(max(minuteOfDay, 0), 1439) }
            return changed
        }
    }

    static func cleaned(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return String((trimmed.isEmpty ? "New time" : trimmed).prefix(maximumTitleLength))
    }

    /// JSON for `UserDefaults` / `@AppStorage`.
    public static func encode(_ anchors: [DayAnchor]) -> String {
        (try? JSONEncoder().encode(anchors)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    public static func decode(_ json: String) -> [DayAnchor]? {
        try? JSONDecoder().decode([DayAnchor].self, from: Data(json.utf8))
    }
}

/// "My day in EMT": where the fixed points of someone's local day fall on the one world clock.
public enum MyDay {
    /// One anchor, placed.
    public struct Row: Sendable, Hashable, Identifiable {
        public let anchor: DayAnchor
        /// The moment itself (format it with the user's locale for the "ordinary time" column).
        public let date: Date
        public let instant: EMTInstant
        /// `.542`
        public let clockFace: String
        /// `542emt`
        public let timeAlone: String
        /// The EMT date it falls on, `2026@346`.
        public let dateStamp: String
        /// EMT days from the EMT date of local noon: −1 if this anchor is on the previous EMT
        /// day, +1 if on the next. Where the local day straddles 00:00 UTC, some anchors are.
        public let dayOffset: Int
        public var id: String { anchor.id }

        /// `five forty-two E M T`, plus `, the next E M T day` where that applies.
        public var spoken: String {
            EMTSpoken.time(instant) + (dayOffset == 0 ? "" : dayOffset > 0 ? ", the next E M T day" : ", the previous E M T day")
        }
    }

    static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Places each anchor on the local calendar day that contains `day` in `timeZone`.
    ///
    /// The mapping is computed for that particular day, so it follows daylight-saving changes:
    /// 07:00 is a different EMT reading in July than in January wherever clocks are moved.
    /// (A wall-clock time that does not exist on a spring-forward day resolves to the first
    /// moment after the gap, as Foundation does.)
    public static func rows(for anchors: [DayAnchor], on day: Date, timeZone: TimeZone) -> [Row] {
        let calendar = calendar(timeZone)
        let ymd = calendar.dateComponents([.year, .month, .day], from: day)
        func moment(_ minuteOfDay: Int) -> Date? {
            var components = ymd
            components.hour = minuteOfDay / 60
            components.minute = minuteOfDay % 60
            components.second = 0
            return calendar.date(from: components)
        }
        guard let noon = moment(720) else { return [] }
        let referenceDay = EMTInstant(noon).unixDay
        return anchors.compactMap { anchor in
            guard let date = moment(anchor.minuteOfDay) else { return nil }
            let instant = EMTInstant(date)
            return Row(
                anchor: anchor, date: date, instant: instant, clockFace: instant.clockFace(),
                timeAlone: instant.timeAlone(), dateStamp: instant.dateStamp,
                dayOffset: Int(instant.unixDay - referenceDay))
        }
    }

    /// When the EMT date changes, as a moment of the local day containing `day`: the instant
    /// of `.000` that falls within that local day. (`nil` only on a local day that contains no
    /// 00:00 UTC, which can happen on a day shortened by a zone change.)
    public static func dateChange(on day: Date, timeZone: TimeZone) -> Date? {
        let calendar = calendar(timeZone)
        let startOfDay = calendar.startOfDay(for: day)
        guard let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else { return nil }
        let first = EMTInstant(startOfDay)
        let turnover = first.nanosecondOfDay == 0 ? first : (try? first.nextBoundary(fractionDigits: 0)) ?? first
        let date = turnover.date(rounding: .up)
        return date < endOfDay ? date : nil
    }

    /// A stretch of the EMT day line, as fractions of the day (0 = `.000`, 1 = the next `.000`).
    public struct Band: Sendable, Hashable {
        public let start: Double
        public let end: Double

        public init(start: Double, end: Double) {
            self.start = start
            self.end = end
        }
    }

    /// The stretch between two anchors (say, waking and going to bed) drawn on the day line.
    /// It comes back as two pieces when it wraps past `.000`. **For drawing only.**
    public static func bands(from: Row, to: Row) -> [Band] {
        func fraction(_ row: Row) -> Double {
            Double(row.instant.nanosecondOfDay) / Double(EMT.nanosecondsPerDay)
        }
        let a = fraction(from)
        let b = fraction(to)
        if from.instant >= to.instant { return [] }
        if (to.instant - from.instant) >= .days(1) { return [Band(start: 0, end: 1)] }
        return a <= b ? [Band(start: a, end: b)] : [Band(start: a, end: 1), Band(start: 0, end: b)]
    }

    /// The stretch from the earliest anchor of the day to the latest, whatever order the list
    /// is in: for most people, their waking hours. Empty with fewer than two anchors.
    public static func span(of rows: [Row]) -> [Band] {
        guard rows.count >= 2, let first = rows.min(by: { $0.instant < $1.instant }),
            let last = rows.max(by: { $0.instant < $1.instant })
        else { return [] }
        return bands(from: first, to: last)
    }

    /// One sentence that says how this time zone sits against the world day, e.g.
    /// `Where you are, the EMT date changes at 6:00 PM.` Pass the already-formatted local time.
    public static func dateChangeSentence(localTime: String?) -> String {
        guard let localTime else { return "Where you are, the EMT date does not change today." }
        return "Where you are, the EMT date changes at \(localTime)."
    }
}
