package org.earthmetrictime

/**
 * The 1-based display labels of a day (SPEC §3a). Days count from 0 because a day number is a
 * measurement; weeks, weekdays and quarters are labels and count from 1, as on every calendar.
 * The leap week (days 364–370 of a long year) has no quarter and no week-of-quarter.
 */
public data class EmtLabels(
    /** ISO 8601 week number, 1–53. */
    val isoWeek: Int,
    /** ISO 8601 weekday, 1 = Monday … 7 = Sunday. */
    val isoWeekday: Int,
    /** Quarter 1–4, or null in the leap week. */
    val quarterNumber: Int?,
    /** Week of the quarter 1–13, or null in the leap week. */
    val weekOfQuarter: Int?,
    /** "Monday" … "Sunday". */
    val weekdayName: String,
    /** True on days 364–370 of a long year. */
    val isLeapWeek: Boolean,
    /** Four-week moon 1–13 (draft 7, optional label), or null in the leap week. */
    val moon: Int?,
    /** Day of the moon 1–28, or null in the leap week. Every moon begins on a Monday. */
    val dayOfMoon: Int?,
)

/** The written-out forms of a date (SPEC §3a), with the reference's exact English wording. */
public enum class WordsStyle {
    /** `2026 day 346` — year first, as in the stamp. */
    DAY,

    /** `the 11th Thursday of Q4 2026` (`leap Thursday 2026` in the leap week). */
    QUARTER,

    /** `the 11th Thursday of Fall 2026` — casual; quarters named by northern season. */
    SEASON,

    /** `the 50th Thursday of 2026` — N is the ISO week. */
    YEAR,

    /** `Thursday of week 50, 2026`. */
    WEEK,

    /** `Thursday · week 50 · Q4` (`Thursday · leap week`) — the calendar line on a display. */
    DISPLAY,

    /** `moon 13, day 11, 2026` (`leap Thursday 2026` in the leap week) — four-week moons, draft 7. */
    MOON,
}

/** Dates in words: writing, strict reading, and English ordinals (SPEC §3a). */
public object EmtWords {
    /** English weekday names, Monday first (index = 0-based weekday). */
    public val WEEKDAYS: List<String> =
        listOf("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")

    /** Casual names for quarters 1–4 (northern hemisphere). Not astronomical seasons. */
    public val SEASONS: List<String> = listOf("Winter", "Spring", "Summer", "Fall")

    /** `1st`, `2nd`, `3rd`, `4th`, `11th`, `12th`, `13th`, `21st`, … */
    public fun ordinal(n: Int): String {
        val suffix = if (n.mod(100) in 10..20) "th" else when (n.mod(10)) {
            1 -> "st"
            2 -> "nd"
            3 -> "rd"
            else -> "th"
        }
        return "$n$suffix"
    }

    /** The display labels of [day] of [weekYear]. Throws [EmtRangeException] when there is no such day. */
    public fun labels(weekYear: Int, day: Int): EmtLabels {
        if (day < 0 || day >= EmtCalendar.yearLength(weekYear)) {
            throw EmtRangeException("day $day out of range for week-year $weekYear")
        }
        val leap = day >= 364
        return EmtLabels(
            isoWeek = day / 7 + 1,
            isoWeekday = day % 7 + 1,
            quarterNumber = if (leap) null else day / 91 + 1,
            weekOfQuarter = if (leap) null else (day % 91) / 7 + 1,
            weekdayName = WEEKDAYS[day % 7],
            isLeapWeek = leap,
            moon = if (leap) null else day / 28 + 1,
            dayOfMoon = if (leap) null else day % 28 + 1,
        )
    }

    /** [day] of [weekYear] written out in [style]. Throws [EmtRangeException] when there is no such day. */
    public fun format(weekYear: Int, day: Int, style: WordsStyle = WordsStyle.QUARTER): String {
        val l = labels(weekYear, day)
        val wd = l.weekdayName
        val y = EmtInstant.formatWeekYear(weekYear)
        return when (style) {
            WordsStyle.DAY -> "$y day ${day.toString().padStart(3, '0')}"
            WordsStyle.DISPLAY ->
                if (l.isLeapWeek) "$wd · leap week" else "$wd · week ${l.isoWeek} · Q${l.quarterNumber}"
            WordsStyle.QUARTER ->
                if (l.isLeapWeek) "leap $wd $y" else "the ${ordinal(l.weekOfQuarter!!)} $wd of Q${l.quarterNumber} $y"
            WordsStyle.SEASON ->
                if (l.isLeapWeek) "leap $wd $y"
                else "the ${ordinal(l.weekOfQuarter!!)} $wd of ${SEASONS[l.quarterNumber!! - 1]} $y"
            WordsStyle.YEAR -> "the ${ordinal(l.isoWeek)} $wd of $y"
            WordsStyle.WEEK -> "$wd of week ${l.isoWeek}, $y"
            WordsStyle.MOON ->
                if (l.isLeapWeek) "leap $wd $y" else "moon ${l.moon}, day ${l.dayOfMoon}, $y"
        }
    }

    /**
     * Strict inverse of [format] for the styles `DAY`, `QUARTER`, `SEASON` (also "Autumn"), `YEAR`,
     * `WEEK`, `MOON` and the leap-week form. Exact casing and single spaces; the ordinal suffix must be the
     * correct one for its number; years are written canonically as in a stamp. Returns the start
     * (`.000`) of the day named. Throws [EmtFormatException] or [EmtRangeException]. The `DISPLAY`
     * line carries no year and is not read.
     */
    public fun parse(text: String): EmtInstant {
        val (weekYear, day) = parseDay(text)
        return EmtInstant.of(weekYear, day)
    }

    /** As [parse], returning null instead of throwing. */
    public fun parseOrNull(text: String): EmtInstant? =
        try { parse(text) } catch (_: IllegalArgumentException) { null }

    // ---------- reading ----------

    private const val YEAR = "(-?[0-9]{4,})"
    private val WD = "(" + WEEKDAYS.joinToString("|") + ")"
    private const val ORD = "([1-9][0-9]?)(st|nd|rd|th)"
    private val RX_DAY = Regex("$YEAR day ([0-9]{3})")
    private val RX_QUARTER = Regex("the $ORD $WD of Q([1-4]) $YEAR")
    private val RX_SEASON = Regex("the $ORD $WD of (Winter|Spring|Summer|Fall|Autumn) $YEAR")
    private val RX_YEAR = Regex("the $ORD $WD of $YEAR")
    private val RX_WEEK = Regex("$WD of week ([1-9][0-9]?), $YEAR")
    private val RX_LEAP = Regex("leap $WD $YEAR")
    private val RX_MOON = Regex("moon ([1-9][0-9]?), day ([1-9][0-9]?), $YEAR")

    private fun fail(s: String): Nothing = throw EmtFormatException("not an Earth Metric Time date in words: \"$s\"")

    private fun yearOf(s: String, text: String): Int {
        val digits = s.removePrefix("-")
        if ((s.startsWith("-") && digits.all { it == '0' }) || (digits.length > 4 && digits[0] == '0')) {
            throw EmtFormatException("non-canonical year: \"$text\"")
        }
        if (digits.length > 9) throw EmtRangeException("week-year out of range: \"$text\"")
        return s.toInt()
    }

    private fun ordinalOf(number: String, suffix: String, text: String): Int {
        val n = number.toInt()
        if (ordinal(n) != number + suffix) throw EmtFormatException("wrong ordinal suffix: \"$text\"")
        return n
    }

    internal fun parseDay(text: String): Pair<Int, Int> {
        val (y, d) = run {
            RX_DAY.matchEntire(text)?.let { m ->
                val g = m.groupValues
                return@run yearOf(g[1], text) to g[2].toInt()
            }
            RX_QUARTER.matchEntire(text)?.let { m ->
                val g = m.groupValues
                val n = ordinalOf(g[1], g[2], text)
                if (n > 13) throw EmtRangeException("a quarter has 13 weeks: \"$text\"")
                return@run yearOf(g[5], text) to (g[4].toInt() - 1) * 91 + (n - 1) * 7 + WEEKDAYS.indexOf(g[3])
            }
            RX_SEASON.matchEntire(text)?.let { m ->
                val g = m.groupValues
                val n = ordinalOf(g[1], g[2], text)
                if (n > 13) throw EmtRangeException("a quarter has 13 weeks: \"$text\"")
                val q = if (g[4] == "Autumn") 3 else SEASONS.indexOf(g[4])
                return@run yearOf(g[5], text) to q * 91 + (n - 1) * 7 + WEEKDAYS.indexOf(g[3])
            }
            RX_YEAR.matchEntire(text)?.let { m ->
                val g = m.groupValues
                val n = ordinalOf(g[1], g[2], text)
                return@run yearOf(g[4], text) to (n - 1) * 7 + WEEKDAYS.indexOf(g[3])
            }
            RX_WEEK.matchEntire(text)?.let { m ->
                val g = m.groupValues
                return@run yearOf(g[3], text) to (g[2].toInt() - 1) * 7 + WEEKDAYS.indexOf(g[1])
            }
            RX_LEAP.matchEntire(text)?.let { m ->
                val g = m.groupValues
                return@run yearOf(g[2], text) to 364 + WEEKDAYS.indexOf(g[1])
            }
            RX_MOON.matchEntire(text)?.let { m ->
                val g = m.groupValues
                val moon = g[1].toInt()
                val dayOfMoon = g[2].toInt()
                if (moon > 13 || dayOfMoon > 28) throw EmtRangeException("a year has 13 moons of 28 days: \"$text\"")
                return@run yearOf(g[3], text) to (moon - 1) * 28 + dayOfMoon - 1
            }
            fail(text)
        }
        if (y > EmtCalendar.MAX_WEEK_YEAR || y < -EmtCalendar.MAX_WEEK_YEAR) {
            throw EmtRangeException("week-year out of range: \"$text\"")
        }
        if (d < 0 || d >= EmtCalendar.yearLength(y)) throw EmtRangeException("no such day in that year: \"$text\"")
        return y to d
    }
}
