package org.earthmetrictime;

import java.time.DateTimeException;
import java.time.format.DateTimeParseException;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Dates written out in English words (SPEC section 3a): "2026 day 346", "the 11th Thursday of Q4
 * 2026", "the 11th Thursday of Fall 2026", "the 50th Thursday of 2026", "Thursday of week 50, 2026",
 * "leap Thursday 2026", "moon 13, day 11, 2026", and the display line "Thursday · week 50 · Q4".
 *
 * <p>Weeks, weekdays and quarters are written counted from 1, as labels; the day number stays
 * counted from 0. The wording is exactly the reference implementation's. Reading is strict: exact
 * casing and spacing, and the ordinal suffix must be the right one for its number ("11th", never
 * "11st"). "Autumn" is read as well as "Fall".
 */
public final class EmtWords {

    /** The written-out forms. */
    public enum Style {
        /** {@code 2026 day 346}: the day number, year first as in the stamp. */
        DAY,
        /** {@code the 11th Thursday of Q4 2026}; in the leap week, {@code leap Thursday 2026}. */
        QUARTER,
        /**
         * {@code the 11th Thursday of Fall 2026}: quarters by their casual season names (northern
         * hemisphere; Q1 Winter, Q2 Spring, Q3 Summer, Q4 Fall). In the leap week, {@code leap Thursday 2026}.
         */
        SEASON,
        /** {@code the 50th Thursday of 2026}: the number is the ISO week. */
        YEAR,
        /** {@code Thursday of week 50, 2026}. */
        WEEK,
        /** {@code Thursday · week 50 · Q4}, or {@code Thursday · leap week}: for displays, not for parsing. */
        DISPLAY,
        /**
         * {@code moon 13, day 11, 2026}: the optional four-week moons (13 of 28 days). In the leap
         * week, which belongs to no moon, {@code leap Thursday 2026}.
         */
        MOON
    }

    private static final String[] WEEKDAYS =
            {"Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"};
    private static final String[] SEASONS = {"Winter", "Spring", "Summer", "Fall"};

    private EmtWords() {
    }

    /** English ordinal of a positive number: 1st, 2nd, 3rd, 4th, 11th, 12th, 13th, 21st, 111th. */
    public static String ordinal(int n) {
        int m100 = Math.floorMod(n, 100);
        String suffix;
        if (m100 >= 10 && m100 <= 20) {
            suffix = "th";
        } else {
            switch (Math.floorMod(n, 10)) {
                case 1: suffix = "st"; break;
                case 2: suffix = "nd"; break;
                case 3: suffix = "rd"; break;
                default: suffix = "th"; break;
            }
        }
        return n + suffix;
    }

    /**
     * English name of an ISO weekday.
     *
     * @param isoWeekday 1 = Monday ... 7 = Sunday
     */
    public static String weekdayName(int isoWeekday) {
        if (isoWeekday < 1 || isoWeekday > 7) {
            throw new DateTimeException("ISO weekday out of range (1-7): " + isoWeekday);
        }
        return WEEKDAYS[isoWeekday - 1];
    }

    /**
     * Writes a day of a week-year in words.
     *
     * @param weekYear the week-year (ISO 8601 week-numbering year)
     * @param day day of the week-year counted from 0
     * @throws DateTimeException if the day does not exist in that week-year
     */
    public static String format(long weekYear, int day, Style style) {
        if (style == null) {
            throw new NullPointerException("style");
        }
        if (day < 0 || day >= EmtCalendar.yearLength(weekYear)) {
            throw new DateTimeException("day out of range for year: " + weekYear + " day " + day);
        }
        boolean leap = day >= 364;
        String weekday = WEEKDAYS[day % 7];
        int isoWeek = day / 7 + 1;
        StringBuilder y = new StringBuilder(8);
        EmtFormat.appendYear(y, weekYear);
        switch (style) {
            case DAY: {
                StringBuilder sb = new StringBuilder(16).append(y).append(" day ");
                EmtFormat.appendPadded(sb, day, 3);
                return sb.toString();
            }
            case DISPLAY:
                return leap ? weekday + " · leap week"
                        : weekday + " · week " + isoWeek + " · Q" + (day / 91 + 1);
            case MOON:
                if (leap) {
                    return "leap " + weekday + " " + y;
                }
                return "moon " + (day / 28 + 1) + ", day " + (day % 28 + 1) + ", " + y;
            case QUARTER:
            case SEASON:
                if (leap) {
                    return "leap " + weekday + " " + y;
                }
                String q = style == Style.QUARTER ? "Q" + (day / 91 + 1) : SEASONS[day / 91];
                return "the " + ordinal(day % 91 / 7 + 1) + " " + weekday + " of " + q + " " + y;
            case YEAR:
                return "the " + ordinal(isoWeek) + " " + weekday + " of " + y;
            case WEEK:
                return weekday + " of week " + isoWeek + ", " + y;
            default:
                throw new IllegalArgumentException("unknown style: " + style);
        }
    }

    // ---------- reading ----------

    private static final String YEAR = "(-?[0-9]{4,})";
    private static final String WD = "(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)";
    private static final String ORD = "([1-9][0-9]?)(st|nd|rd|th)";
    private static final Pattern P_DAY = Pattern.compile(YEAR + " day ([0-9]{3})");
    private static final Pattern P_QUARTER = Pattern.compile("the " + ORD + " " + WD + " of Q([1-4]) " + YEAR);
    private static final Pattern P_SEASON =
            Pattern.compile("the " + ORD + " " + WD + " of (Winter|Spring|Summer|Fall|Autumn) " + YEAR);
    private static final Pattern P_YEAR = Pattern.compile("the " + ORD + " " + WD + " of " + YEAR);
    private static final Pattern P_WEEK = Pattern.compile(WD + " of week ([1-9][0-9]?), " + YEAR);
    private static final Pattern P_LEAP = Pattern.compile("leap " + WD + " " + YEAR);
    private static final Pattern P_MOON = Pattern.compile("moon ([1-9][0-9]?), day ([1-9][0-9]?), " + YEAR);

    /** The longest text any written-out form can have; longer input is refused before matching. */
    private static final int MAX_LENGTH = 64;

    /**
     * Strictly reads any form {@link #format} writes except {@link Style#DISPLAY}, and returns the
     * start (00:00 UTC) of the day it names.
     *
     * @throws DateTimeParseException if the text is not exactly one of those forms, or names a day
     *     that does not exist ("leap Thursday 2025", "the 53rd Monday of 2025")
     */
    public static EmtInstant parse(CharSequence text) {
        long[] yd = parseDay(text);
        try {
            return EmtInstant.ofUnixDay(EmtCalendar.yearStart(yd[0]) + yd[1], 0);
        } catch (DateTimeException e) {
            throw bad("date out of range", text);
        }
    }

    /** As {@link #parse}, but returns {weekYear, day}. */
    static long[] parseDay(CharSequence text) {
        if (text == null) {
            throw new NullPointerException("text");
        }
        if (text.length() > MAX_LENGTH) {
            throw new DateTimeParseException("not an Earth Metric Time date in words (too long)", text, 0);
        }
        long y;
        int d;
        Matcher m;
        if ((m = P_DAY.matcher(text)).matches()) {
            y = year(m.group(1), text);
            d = Integer.parseInt(m.group(2));
        } else if ((m = P_LEAP.matcher(text)).matches()) {
            y = year(m.group(2), text);
            d = 364 + weekdayIndex(m.group(1));
        } else if ((m = P_MOON.matcher(text)).matches()) {
            int moon = Integer.parseInt(m.group(1));
            int dayOfMoon = Integer.parseInt(m.group(2));
            if (moon > 13 || dayOfMoon > 28) {
                throw bad("a year has 13 moons of 28 days", text);
            }
            y = year(m.group(3), text);
            d = (moon - 1) * 28 + dayOfMoon - 1;
        } else if ((m = P_WEEK.matcher(text)).matches()) {
            y = year(m.group(3), text);
            d = (Integer.parseInt(m.group(2)) - 1) * 7 + weekdayIndex(m.group(1));
        } else if ((m = P_YEAR.matcher(text)).matches()) {
            int n = ordinalNumber(m, text);
            y = year(m.group(4), text);
            d = (n - 1) * 7 + weekdayIndex(m.group(3));
        } else {
            boolean quarter = (m = P_QUARTER.matcher(text)).matches();
            if (!quarter && !(m = P_SEASON.matcher(text)).matches()) {
                throw bad("not an Earth Metric Time date in words", text);
            }
            int n = ordinalNumber(m, text);
            int q = quarter ? Integer.parseInt(m.group(4)) - 1 : seasonIndex(m.group(4));
            y = year(m.group(5), text);
            if (n > 13) {
                throw bad("a quarter has 13 weeks", text);
            }
            d = q * 91 + (n - 1) * 7 + weekdayIndex(m.group(3));
        }
        int length;
        try {
            length = EmtCalendar.yearLength(y);
        } catch (DateTimeException e) {
            throw bad("year out of range", text);
        }
        if (d >= length) {
            throw bad("no such day in that year", text);
        }
        return new long[] {y, d};
    }

    private static int ordinalNumber(Matcher m, CharSequence text) {
        int n = Integer.parseInt(m.group(1));
        if (!ordinal(n).equals(m.group(1) + m.group(2))) {
            throw bad("wrong ordinal suffix", text);
        }
        return n;
    }

    private static long year(String s, CharSequence text) {
        boolean negative = s.charAt(0) == '-';
        String digits = negative ? s.substring(1) : s;
        if (digits.length() > 4 && digits.charAt(0) == '0') {
            throw bad("non-canonical year", text);
        }
        if (digits.length() > 10) {
            throw bad("year out of range", text);
        }
        long y = Long.parseLong(digits);
        if (negative && y == 0) {
            throw bad("non-canonical year", text);
        }
        return negative ? -y : y;
    }

    private static int weekdayIndex(String name) {
        for (int i = 0; i < 7; i++) {
            if (WEEKDAYS[i].equals(name)) {
                return i;
            }
        }
        throw new AssertionError(name);
    }

    private static int seasonIndex(String name) {
        switch (name) {
            case "Winter": return 0;
            case "Spring": return 1;
            case "Summer": return 2;
            default: return 3; // Fall or Autumn
        }
    }

    private static DateTimeParseException bad(String message, CharSequence text) {
        return new DateTimeParseException(String.format(Locale.ROOT, "%s: \"%s\"", message, text), text, 0);
    }
}
