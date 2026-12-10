package com.earthmetrictime;

import java.time.DateTimeException;

/**
 * The calendar arithmetic of Earth Metric Time (SPEC section 2). Pure integer arithmetic; every
 * division is a floor division.
 *
 * <p>The year of this calendar is the ISO 8601 week-numbering year, always called the
 * <em>week-year</em>. It is not the Gregorian year: 1 January 2027 is {@code 2026@368}.
 */
public final class EmtCalendar {

    /** Nanoseconds in a day. Every day is exactly 86 400 SI seconds (POSIX time). */
    public static final long NS_PER_DAY = 86_400_000_000_000L;
    /** The Modified Julian Date of 1970-01-01. */
    public static final long MJD_UNIX_EPOCH = 40_587L;
    /** The largest number of fraction digits that can be written or parsed. */
    public static final int MAX_FRACTION_DIGITS = 18;

    /** Week-years beyond this magnitude cannot be held by {@link java.time.Instant}. */
    static final long MAX_ABS_WEEK_YEAR = 1_000_000_010L;

    private EmtCalendar() {
    }

    /** Days since 1970-01-01 of a proleptic Gregorian date. */
    static long daysFromCivil(long y, int m, int d) {
        if (m <= 2) {
            y -= 1;
        }
        long era = Math.floorDiv(y, 400L);
        long yoe = y - era * 400;
        long doy = (153L * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
        long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        return era * 146097 + doe - 719468;
    }

    /** Proleptic Gregorian year containing a day (days since 1970-01-01). */
    static long civilYear(long unixDay) {
        long z = unixDay + 719468;
        long era = Math.floorDiv(z, 146097L);
        long doe = z - era * 146097;
        long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
        long doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
        long mp = (5 * doy + 2) / 153;
        long m = mp + (mp < 10 ? 3 : -9);
        return yoe + era * 400 + (m <= 2 ? 1 : 0);
    }

    /**
     * Weekday of a Unix day: 0 = Monday ... 6 = Sunday.
     *
     * @param unixDay days since 1970-01-01 (which was a Thursday)
     */
    public static int weekdayOfUnixDay(long unixDay) {
        return (int) Math.floorMod(unixDay + 3, 7L);
    }

    /** The week-year (ISO 8601 week-numbering year) containing a Unix day. */
    public static long weekYearOfUnixDay(long unixDay) {
        return civilYear(unixDay - weekdayOfUnixDay(unixDay) + 3); // the year of this week's Thursday
    }

    /**
     * Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
     *
     * @throws DateTimeException if the week-year is beyond the supported range
     */
    public static long yearStart(long weekYear) {
        checkWeekYear(weekYear);
        return yearStartUnchecked(weekYear);
    }

    private static long yearStartUnchecked(long weekYear) {
        long jan4 = daysFromCivil(weekYear, 1, 4);
        return jan4 - weekdayOfUnixDay(jan4);
    }

    /** Number of days in a week-year: 364 or 371. */
    public static int yearLength(long weekYear) {
        checkWeekYear(weekYear);
        // the next year's start may lie past the range check (for the last supported week-year)
        return (int) (yearStartUnchecked(weekYear + 1) - yearStartUnchecked(weekYear));
    }

    /** Whether a week-year has a leap week (371 days). 71 years in every 400 do. */
    public static boolean isLongYear(long weekYear) {
        return yearLength(weekYear) == 371;
    }

    private static void checkWeekYear(long weekYear) {
        if (weekYear > MAX_ABS_WEEK_YEAR || weekYear < -MAX_ABS_WEEK_YEAR) {
            throw new DateTimeException("week-year out of range: " + weekYear);
        }
    }
}
