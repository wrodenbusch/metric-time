// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime
import Foundation

/// Everything a clock face shows for one instant, as ready-made strings.
///
/// Views take a reading and lay it out; they never do calendar arithmetic themselves, so
/// the same strings appear in the app, the widgets, the watch and the menu bar — and can be
/// tested without a user interface.
///
/// `fractionDigits` is how much of the time of day the reading claims to know: 3 is the
/// ordinary `.534` face. Widgets fall back to 2, 1 and 0 digits when they cannot be sure of
/// being refreshed (see `EMTWidgetTimelinePlanner`); a shorter reading is still *true*,
/// because a reading names the interval that contains the instant.
public struct EMTReading: Sendable, Hashable, Codable {
    public let instant: EMTInstant
    public let fractionDigits: Int

    public init(_ instant: EMTInstant, fractionDigits: Int = 3) {
        self.instant = instant
        self.fractionDigits = min(max(fractionDigits, 0), EMT.maxFractionDigits)
    }

    private var fields: EMTFields { instant.fields }

    /// The digits of the clock face without the point: `534`. Empty at 0 digits.
    public var digits: String {
        fractionDigits == 0 ? "" : String(instant.clockFace(precision: fractionDigits).dropFirst())
    }

    /// The clock face, `.534`; nil at 0 digits (a face with no digits shows only the date).
    public var clockFace: String? {
        fractionDigits == 0 ? nil : instant.clockFace(precision: fractionDigits)
    }

    /// The full stamp at this precision: `2026@346.534`, or `2026@346` at 0 digits.
    public var stamp: String { instant.stamp(precision: fractionDigits) }

    /// The date alone, `2026@346`.
    public var dateStamp: String { instant.dateStamp }

    /// The display-only short stamp, `@346.534`.
    public var shortStamp: String { instant.shortStamp(precision: fractionDigits) }

    /// The day number, zero-padded: `346`.
    public var dayNumber: String { String(instant.dateStamp.suffix(3)) }

    /// `Thursday`.
    public var weekdayName: String { EMTNames.weekday(fields.weekday) }

    /// `Thu`.
    public var shortWeekdayName: String { EMTNames.shortWeekday(fields.weekday) }

    /// The 1-based display labels: ISO week, quarter number, week of the quarter (SPEC §3a).
    public var labels: EMTLabels { instant.labels }

    /// `week 50` — the ISO week, counted from 1.
    public var weekLabel: String { "week \(labels.isoWeek)" }

    /// `Q4`, or `leap week`.
    public var quarterLabel: String { EMTNames.quarter(labels) }

    /// `Thursday · week 50 · Q4`, or `Friday · leap week` — the specification's display line.
    public var calendarLine: String { instant.words(.display) }

    /// `Thu · W50 · Q4`, or `Fri · W53 · LW`
    public var shortCalendarLine: String {
        let l = labels
        return "\(EMTNames.shortWeekday(fields.weekday)) · W\(l.isoWeek) · \(EMTNames.shortQuarter(l))"
    }

    /// The day written out: `the 11th Thursday of Q4 2026`, or `leap Friday 2026`.
    public var wordsLine: String { instant.words(.quarter) }

    /// The day written out, as it should be said: `the 11th Thursday of the fourth quarter of 2026`,
    /// or `the Friday of the leap week, 2026`.
    public var spokenWords: String { EMTSpoken.words(instant) }

    /// The fraction of the day elapsed, 0 ..< 1. **For drawing only** (the position of the
    /// fill on the day line); never show, store or compare this number.
    public var dayFractionForDrawing: Double {
        Double(instant.nanosecondOfDay) / Double(EMT.nanosecondsPerDay)
    }

    /// The first moment of this day and of the next, as `Date`s: the range a system-animated
    /// progress view runs over (`ProgressView(timerInterval: reading.dayInterval)`).
    public var dayInterval: ClosedRange<Date> {
        let start = instant.startOfDay
        let end = (try? start.adding(days: 1)) ?? start
        return start.date(rounding: .up)...max(start.date(rounding: .up), end.date(rounding: .up))
    }

    /// What VoiceOver should say for the time: `five thirty-four E M T`.
    public var spokenTime: String { EMTSpoken.time(instant, fractionDigits: fractionDigits) }

    /// What VoiceOver should say for the whole face:
    /// `five thirty-four E M T. Thursday, day 346 of 2026, week 50: the 11th Thursday of the fourth quarter.`
    public var spokenFace: String { EMTSpoken.face(self) }
}
