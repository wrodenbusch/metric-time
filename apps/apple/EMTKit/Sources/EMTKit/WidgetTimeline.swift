// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime
import Foundation

/// One entry of a widget timeline: what to show from `date` until the next entry's date.
public struct EMTTimelineEntry: Sendable, Hashable, Codable {
    /// When the system should start showing this entry.
    public let date: Date
    /// The reading to draw. Its `fractionDigits` say how much the entry claims: 3, 2, 1 or 0.
    public let reading: EMTReading
    /// True for the last entry only: the timeline has run out and nothing time-dependent may
    /// be shown at all. The view draws a neutral face that asks to be opened.
    public let isExpired: Bool

    public init(date: Date, reading: EMTReading, isExpired: Bool = false) {
        self.date = date
        self.reading = reading
        self.isExpired = isExpired
    }
}

/// A complete widget timeline and when to ask for the next one.
public struct EMTTimelinePlan: Sendable, Hashable {
    public let entries: [EMTTimelineEntry]
    /// Hand this to `Timeline(entries:policy: .after(reloadAfter))`.
    public let reloadAfter: Date
}

/// Decides which entries a widget timeline contains.
///
/// The problem: the three-digit face changes every 86.4 s, a widget is not running code
/// between refreshes, and the system — not the widget — decides when a refresh happens
/// (WidgetKit budgets them, and stops them altogether in some power states). A widget that
/// keeps showing `.534` after its timeline has run out is showing a wrong time.
///
/// The plan therefore never lets an entry outlive its truth. It is a ladder of decreasing
/// precision, every rung of which is exactly right for as long as it is on screen:
///
/// 1. one entry per **milliday** for `preciseMillidays` (default 240, about 5 h 46 min);
/// 2. then one entry per **centiday**, showing two digits (`.53`), until one day after the start;
/// 3. then one entry per **deciday**, showing one digit (`.5`), until `decidayDays` days after the start;
/// 4. then one entry per **day**, showing the date only, until `dateOnlyDays` days after the start;
/// 5. then a final **expired** entry, which shows no time-dependent text at all.
///
/// A reload is requested after `reloadAfterMillidays` (default 160, about 3 h 50 min — six or
/// seven reloads a day, against a documented budget of 40 to 70), so in normal use only rung 1
/// is ever seen and the remaining 80 millidays of it are slack for a late reload. The lower
/// rungs are what the widget degrades to if reloads stop: it gets vaguer, never wrong.
///
/// Because a reading is truncated, never rounded, a shorter reading names a longer interval
/// that still contains the instant. That is what makes the ladder honest rather than approximate.
///
/// **A caveat that belongs with the code.** Apple's guidance ("Keeping a widget up to date")
/// says a provider "should create timeline entries that are at least about 5 minutes apart".
/// Rung 1 is 86.4 s apart, which is outside that guidance; clock widgets with one entry a
/// minute are common and work in practice, but nothing here can prove how a given OS release
/// treats them. `finestDigits: 2` (the `calm` plan) starts the ladder at rung 2 — one entry
/// per centiday, 14 min 24 s apart — and is entirely inside the guidance.
public struct EMTWidgetTimelinePlanner: Sendable, Hashable {
    /// The number of digits on the top rung: 3 (millidays) or 2 (centidays).
    public var finestDigits: Int
    public var preciseMillidays: Int
    public var reloadAfterMillidays: Int
    public var decidayDays: Int
    public var dateOnlyDays: Int

    public init(
        finestDigits: Int = 3, preciseMillidays: Int = 240, reloadAfterMillidays: Int = 160, decidayDays: Int = 3,
        dateOnlyDays: Int = 10
    ) {
        self.finestDigits = min(max(finestDigits, 2), 3)
        self.preciseMillidays = max(1, preciseMillidays)
        // The reload must come while the top rung is still on screen.
        let topRung = self.finestDigits == 3 ? self.preciseMillidays : 1000
        self.reloadAfterMillidays = min(max(1, reloadAfterMillidays), topRung)
        self.decidayDays = max(1, decidayDays)
        self.dateOnlyDays = max(self.decidayDays, dateOnlyDays)
    }

    /// The default plan for iPhone, iPad and Mac widgets: about 350 entries.
    public static let standard = EMTWidgetTimelinePlanner()

    /// A lighter plan for watch complications, where timelines are reloaded on a tighter
    /// budget and memory is scarcer: 120 precise entries, reload after 80.
    public static let watch = EMTWidgetTimelinePlanner(preciseMillidays: 120, reloadAfterMillidays: 80)

    /// Two digits, one entry per centiday (14 min 24 s), reloaded twice a day: entirely
    /// within Apple's stated guidance for timeline entries. About 130 entries.
    public static let calm = EMTWidgetTimelinePlanner(finestDigits: 2, reloadAfterMillidays: 500)

    public func plan(now: Date) -> EMTTimelinePlan {
        plan(now: EMTInstant(now))
    }

    public func plan(now: EMTInstant) -> EMTTimelinePlan {
        let start = now.truncated(toFractionDigits: finestDigits)
        // Rung limits, measured from the start of the current milliday. If the far future is
        // out of range (it is not, short of the year one billion), the ladder simply ends early.
        func limit(_ duration: EMTDuration) -> EMTInstant { (try? start.adding(duration)) ?? .distantFuture }
        let rungs: [(fractionDigits: Int, until: EMTInstant)] = [
            (3, finestDigits >= 3 ? limit(.millidays(Int64(preciseMillidays))) : start),
            (2, limit(.days(1))),
            (1, limit(.days(Int64(decidayDays)))),
            (0, limit(.days(Int64(dateOnlyDays)))),
        ]
        var entries: [EMTTimelineEntry] = []
        var cursor = start
        ladder: for rung in rungs {
            while cursor < rung.until {
                entries.append(
                    EMTTimelineEntry(
                        date: cursor.date(rounding: .up),
                        reading: EMTReading(cursor, fractionDigits: rung.fractionDigits)))
                guard let next = try? cursor.nextBoundary(fractionDigits: rung.fractionDigits) else { break ladder }
                cursor = next
            }
        }
        entries.append(
            EMTTimelineEntry(date: cursor.date(rounding: .up), reading: EMTReading(cursor, fractionDigits: 0), isExpired: true))
        return EMTTimelinePlan(
            entries: entries,
            reloadAfter: limit(.millidays(Int64(reloadAfterMillidays))).date(rounding: .up))
    }

    /// A single entry for "right now", for widget previews, placeholders and snapshots.
    public func snapshot(at date: Date) -> EMTTimelineEntry {
        let instant = EMTInstant(date)
        return EMTTimelineEntry(
            date: date, reading: EMTReading(instant.truncated(toFractionDigits: finestDigits), fractionDigits: finestDigits))
    }

    /// A fixed, recognisable entry for the widget gallery: `2026@346.534`.
    public var sample: EMTTimelineEntry {
        let instant = (try? EMTInstant(parsing: "2026@346.534")) ?? .unixEpoch
        return EMTTimelineEntry(date: instant.date(rounding: .up), reading: EMTReading(instant, fractionDigits: finestDigits))
    }
}
