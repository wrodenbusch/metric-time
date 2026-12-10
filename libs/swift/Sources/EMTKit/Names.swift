import EarthMetricTime

/// English names for the parts of the calendar. Weekdays count from 0 = Monday.
public enum EMTNames {
    public static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    public static let shortWeekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    public static func weekday(_ index: Int) -> String { weekdays[((index % 7) + 7) % 7] }
    public static func shortWeekday(_ index: Int) -> String { shortWeekdays[((index % 7) + 7) % 7] }
}
