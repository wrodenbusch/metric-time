// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime

/// The words a widget shows, by how much its timeline entry may claim (see
/// `EMTWidgetTimelinePlanner`). Kept out of the views so that "a widget never shows a digit
/// it cannot vouch for" is something a test can check.
public enum EMTWidgetText {
    /// What every family shows once the timeline has run out.
    public static let expiredLine = "Open to refresh"

    /// The large text: `534`, `53` or `5`; `@346` when only the date is known; `EMT` when expired.
    public static func headline(_ entry: EMTTimelineEntry) -> String {
        if entry.isExpired { return "EMT" }
        return entry.reading.digits.isEmpty ? "@" + entry.reading.dayNumber : entry.reading.digits
    }

    /// Whether the headline is a fraction of the day, and so takes the point in front.
    public static func showsPoint(_ entry: EMTTimelineEntry) -> Bool {
        !entry.isExpired && !entry.reading.digits.isEmpty
    }

    /// The line under the headline: the date, `2026@346`.
    public static func dateLine(_ entry: EMTTimelineEntry) -> String {
        entry.isExpired ? expiredLine : entry.reading.dateStamp
    }

    /// The full stamp at the entry's precision: `2026@346.534`, `2026@346.53`, … `2026@346`.
    public static func stampLine(_ entry: EMTTimelineEntry) -> String {
        entry.isExpired ? expiredLine : entry.reading.stamp
    }

    /// `2026@346 · Thu`
    public static func dateAndWeekdayLine(_ entry: EMTTimelineEntry) -> String {
        entry.isExpired ? expiredLine : entry.reading.dateStamp + " · " + entry.reading.shortWeekdayName
    }

    /// One line for the inline family: `.534 · 2026@346`.
    public static func inline(_ entry: EMTTimelineEntry) -> String {
        if entry.isExpired { return "EMT · open to refresh" }
        guard let face = entry.reading.clockFace else { return entry.reading.dateStamp }
        return face + " · " + entry.reading.dateStamp
    }

    /// The accessibility label for the whole widget.
    public static func spoken(_ entry: EMTTimelineEntry) -> String {
        entry.isExpired ? "Earth Metric Time. Open the app to refresh." : entry.reading.spokenFace
    }

    /// Every string the widget can show for an entry (used by the tests).
    static func everything(_ entry: EMTTimelineEntry) -> [String] {
        [headline(entry), dateLine(entry), stampLine(entry), dateAndWeekdayLine(entry), inline(entry), spoken(entry)]
    }
}
