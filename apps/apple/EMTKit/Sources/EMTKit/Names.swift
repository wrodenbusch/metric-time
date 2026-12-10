// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime

/// English names for the parts of the calendar. Weekday indexes count from 0 = Monday (the
/// library's `weekday` field); everything shown counts weeks and quarters from 1 (SPEC §3a).
public enum EMTNames {
    public static let weekdays = EMT.weekdayNames
    public static let shortWeekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let ordinalWords = ["first", "second", "third", "fourth"]

    public static func weekday(_ index: Int) -> String { weekdays[((index % 7) + 7) % 7] }
    public static func shortWeekday(_ index: Int) -> String { shortWeekdays[((index % 7) + 7) % 7] }

    /// `Q4`, or `leap week` (days 364–370 belong to no quarter).
    public static func quarter(_ labels: EMTLabels) -> String {
        labels.quarterNumber.map { "Q\($0)" } ?? "leap week"
    }

    /// `Q4`, or `LW` for the leap week.
    public static func shortQuarter(_ labels: EMTLabels) -> String {
        labels.quarterNumber.map { "Q\($0)" } ?? "LW"
    }

    /// The quarter as it is said: `the fourth quarter`, or `the leap week`.
    public static func spokenQuarter(_ labels: EMTLabels) -> String {
        labels.quarterNumber.map { "the \(ordinalWords[$0 - 1]) quarter" } ?? "the leap week"
    }
}
