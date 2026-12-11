package org.earthmetrictime

/** Nanoseconds in one EMT day. Every day is exactly 86 400 SI seconds (SPEC §1). */
public const val NS_PER_DAY: Long = 86_400_000_000_000L

/** Modified Julian Date of 1970-01-01. */
public const val MJD_UNIX_EPOCH: Long = 40_587L

/** The version of the specification and test vectors this library implements. */
public const val SPEC_VERSION: String = "1.0-draft7"

/** The most fraction digits a stamp may carry. */
public const val MAX_FRACTION_DIGITS: Int = 18

/**
 * Week-year calendar arithmetic (SPEC §2). Every division here is a floor division.
 *
 * A *unix day* is a count of whole days since 1970-01-01 (UTC); a *week-year* is the ISO 8601
 * week-numbering year, which is **not** the Gregorian year on a few days around most New Years.
 */
public object EmtCalendar {
    /** Largest magnitude of week-year this library accepts. */
    public const val MAX_WEEK_YEAR: Int = 999_999_999

    /** Last unix day of week-year [MAX_WEEK_YEAR], so every accepted instant formats as a parseable stamp. */
    internal val MAX_UNIX_DAY: Long = yearStart(MAX_WEEK_YEAR + 1) - 1

    /** Day 0 of week-year −[MAX_WEEK_YEAR]. */
    internal val MIN_UNIX_DAY: Long = yearStart(-MAX_WEEK_YEAR)

    /** Days since 1970-01-01 of a proleptic Gregorian date. */
    public fun daysFromCivil(gregorianYear: Long, month: Int, dayOfMonth: Int): Long {
        val y = if (month <= 2) gregorianYear - 1 else gregorianYear
        val era = y.floorDiv(400L)
        val yoe = y - era * 400
        val doy = (153 * (month + (if (month > 2) -3 else 9)) + 2) / 5 + dayOfMonth - 1
        val doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /** Proleptic Gregorian year containing a unix day. */
    public fun civilYearOfUnixDay(unixDay: Long): Long {
        val z = unixDay + 719_468
        val era = z.floorDiv(146_097L)
        val doe = z - era * 146_097
        val yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        val doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        val mp = (5 * doy + 2) / 153
        val m = mp + (if (mp < 10) 3 else -9)
        return yoe + era * 400 + (if (m <= 2) 1 else 0)
    }

    /** 0 = Monday … 6 = Sunday. */
    public fun weekdayOfUnixDay(unixDay: Long): Int = (unixDay + 3).mod(7L).toInt()

    /** Unix day of day 0 of a week-year: the Monday of the week containing 4 January. */
    public fun yearStart(weekYear: Int): Long {
        val jan4 = daysFromCivil(weekYear.toLong(), 1, 4)
        return jan4 - weekdayOfUnixDay(jan4)
    }

    /** 364, or 371 in a long year. */
    public fun yearLength(weekYear: Int): Int =
        (yearStart(weekYear + 1) - yearStart(weekYear)).toInt()

    /** True when the week-year has a leap week (371 days). */
    public fun isLongYear(weekYear: Int): Boolean = yearLength(weekYear) == 371

    /**
     * Day number of the [n]th weekday [isoWeekday] (1 = Monday … 7 = Sunday) of quarter
     * [quarterNumber] (1–4) of [weekYear]. [n] is 1–13, or −1…−13 counting from the end of the
     * quarter (−1 is the last, which is the 13th). "Every third Monday of the quarter" falls on
     * days 014, 105, 196 and 287 in every week-year. Throws [EmtRangeException] out of range.
     */
    public fun nthWeekdayOfQuarter(weekYear: Int, quarterNumber: Int, n: Int, isoWeekday: Int): Int {
        if (quarterNumber !in 1..4 || isoWeekday !in 1..7 || n == 0 || n !in -13..13) {
            throw EmtRangeException("out of range")
        }
        val week = if (n > 0) n - 1 else 13 + n
        return (quarterNumber - 1) * 91 + week * 7 + isoWeekday - 1
    }

    /**
     * Day number of the [n]th weekday [isoWeekday] (1 = Monday) of [weekYear]. [n] is 1…52 (53 in a
     * long year), or negative counting from the end. For n > 0 it equals the ISO week number.
     * Throws [EmtRangeException] out of range.
     */
    public fun nthWeekdayOfYear(weekYear: Int, n: Int, isoWeekday: Int): Int {
        val weeks = yearLength(weekYear) / 7
        if (isoWeekday !in 1..7 || n == 0 || n !in -weeks..weeks) throw EmtRangeException("out of range")
        val week = if (n > 0) n - 1 else weeks + n
        return week * 7 + isoWeekday - 1
    }

    /** The week-year that contains a unix day. */
    public fun weekYearOfUnixDay(unixDay: Long): Int {
        val wd = weekdayOfUnixDay(unixDay)
        return civilYearOfUnixDay(unixDay - wd + 3).toInt() // the year of this week's Thursday
    }
}

/** What [EmtInstant.plusYears] does when a leap-week day lands in a short year. */
public enum class YearOverflow {
    /** Clamp to day 363, the last day of the short year (the default). */
    CLAMP,

    /** Throw [EmtRangeException]. */
    THROW,
}

/** A string is not a valid Earth Metric Time form. */
public class EmtFormatException(message: String) : IllegalArgumentException(message)

/** A field is out of range (no such day in that week-year, value outside the supported span, …). */
public class EmtRangeException(message: String) : IllegalArgumentException(message)
