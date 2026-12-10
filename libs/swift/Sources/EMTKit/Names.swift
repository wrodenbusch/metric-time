import EarthMetricTime

/// English names for the parts of the calendar. Weekdays count from 0 = Monday.
public enum EMTNames {
    public static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    public static let shortWeekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    public static func weekday(_ index: Int) -> String { weekdays[((index % 7) + 7) % 7] }
    public static func shortWeekday(_ index: Int) -> String { shortWeekdays[((index % 7) + 7) % 7] }

    /// `quarter 3`, or `leap week` for the value 4 (days 364–370, which belong to no quarter).
    public static func quarter(_ quarter: Int) -> String {
        quarter >= 4 ? "leap week" : "quarter \(quarter)"
    }

    /// `Q3`, or `LW` for the leap week.
    public static func shortQuarter(_ quarter: Int) -> String {
        quarter >= 4 ? "LW" : "Q\(quarter)"
    }
}
