package com.earthmetrictime;

/**
 * What {@link EmtInstant#plusYears(long, YearOverflow)} does when a leap-week day (364-370) lands
 * in a short week-year, which has no such day.
 */
public enum YearOverflow {
    /** Use day 363, the last day of the short year. The default. */
    CLAMP,
    /** Throw {@link java.time.DateTimeException}. */
    ERROR
}
