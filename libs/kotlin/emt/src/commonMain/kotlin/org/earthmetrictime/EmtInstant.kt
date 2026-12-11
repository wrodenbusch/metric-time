package org.earthmetrictime

import kotlin.jvm.JvmStatic
import kotlin.time.Duration
import kotlin.time.DurationUnit
import kotlin.time.toDuration

/**
 * An instant on the Earth Metric Time scale: one clock and one date for the whole Earth.
 *
 * The value is exact: a count of whole days since 1970-01-01T00:00Z ([unixDay]) and the
 * nanoseconds elapsed in that day ([nsOfDay]). Together they are the integer `unix_ns` of the
 * specification without the 64-bit limit, so years far outside 1677–2262 work.
 * No floating point is used anywhere.
 *
 * The year number is the ISO 8601 **week-year** ([weekYear]); it is deliberately never called
 * plain "year", because it differs from the Gregorian year on a few days around most New Years
 * (1 January 2027 is `2026@368`). Days, weeks, weekdays and quarters count from 0.
 */
public class EmtInstant private constructor(
    /** Whole days since 1970-01-01 (UTC), floored. */
    public val unixDay: Long,
    /** Nanoseconds since the start of the UTC day, `0 until 86_400_000_000_000`. */
    public val nsOfDay: Long,
) : Comparable<EmtInstant> {

    // ---------- fields ----------

    /** ISO 8601 week-numbering year. **Not** the Gregorian year. */
    public val weekYear: Int get() = EmtCalendar.weekYearOfUnixDay(unixDay)

    /** Day of the week-year, from 0. 0–363, or 0–370 in a long year. */
    public val day: Int get() = (unixDay - EmtCalendar.yearStart(weekYear)).toInt()

    /** 0 = Monday … 6 = Sunday. */
    public val weekday: Int get() = EmtCalendar.weekdayOfUnixDay(unixDay)

    /** Week of the week-year, from 0 (ISO week number minus one). */
    public val week: Int get() = day / 7

    /** Quarter 0–3; the value 4 means the leap week, which belongs to no quarter. */
    public val quarter: Int get() = day / 91

    /** True on days 364–370 of a long year. */
    public val isLeapWeek: Boolean get() = day >= 364

    /** True when [weekYear] has 371 days. */
    public val isLongYear: Boolean get() = EmtCalendar.isLongYear(weekYear)

    /** Whole-day part of the Modified Julian Date. */
    public val mjdDay: Long get() = unixDay + MJD_UNIX_EPOCH

    // ---------- 1-based display labels (SPEC §3a); the 0-based fields above are for arithmetic ----------

    /** ISO 8601 week number, 1–53 — the week as people count it. */
    public val isoWeek: Int get() = week + 1

    /** ISO 8601 weekday, 1 = Monday … 7 = Sunday. */
    public val isoWeekday: Int get() = weekday + 1

    /** Quarter 1–4, or null in the leap week (which belongs to no quarter). */
    public val quarterNumber: Int? get() = day.let { if (it >= 364) null else it / 91 + 1 }

    /** Week of the quarter 1–13, or null in the leap week. */
    public val weekOfQuarter: Int? get() = day.let { if (it >= 364) null else (it % 91) / 7 + 1 }

    /** Four-week moon 1–13 (an optional label, SPEC §3a), or null in the leap week. */
    public val moon: Int? get() = day.let { if (it >= 364) null else it / 28 + 1 }

    /** Day of the moon 1–28, or null in the leap week. */
    public val dayOfMoon: Int? get() = day.let { if (it >= 364) null else it % 28 + 1 }

    /** "Monday" … "Sunday". */
    public val weekdayName: String get() = EmtWords.WEEKDAYS[weekday]

    /** All the display labels of this instant's day at once. */
    public fun labels(): EmtLabels = EmtWords.labels(weekYear, day)

    /**
     * This instant's day written out (SPEC §3a): `the 11th Thursday of Q4 2026` by default, or
     * `2026 day 346`, `the 11th Thursday of Fall 2026`, `the 50th Thursday of 2026`,
     * `Thursday of week 50, 2026`, or the display line `Thursday · week 50 · Q4`.
     */
    public fun words(style: WordsStyle = WordsStyle.QUARTER): String = EmtWords.format(weekYear, day, style)

    /**
     * Start (`.000`, 00:00 UTC) of the next [n]th weekday [isoWeekday] of a quarter strictly after
     * this instant: the next occurrence of "every third Monday of the quarter" is
     * `nextQuarterly(3, 1)`. [n] is 1–13 or −1…−13.
     */
    public fun nextQuarterly(n: Int, isoWeekday: Int): EmtInstant {
        val y = weekYear
        for (yy in intArrayOf(y, Exact.addExactInt(y, 1))) {
            for (q in 1..4) {
                val t = of(yy, EmtCalendar.nthWeekdayOfQuarter(yy, q, n, isoWeekday))
                if (t > this) return t
            }
        }
        throw IllegalStateException("unreachable")
    }

    /** Spoken English for this instant's three-digit time: "five thirty-four E M T". */
    public fun spokenTime(): String = Spoken.time(millidays)

    /** The three digits of an everyday reading: thousandths of the day elapsed, 0–999, truncated. */
    public val millidays: Int get() = (nsOfDay / NS_PER_MILLIDAY).toInt()

    // ---------- the instant as plain numbers ----------

    /** Whole seconds since the Unix epoch, floored. */
    public val epochSeconds: Long get() = unixDay * 86_400L + nsOfDay / 1_000_000_000L

    /** Nanoseconds within [epochSeconds], 0–999 999 999. */
    public val nanoOfSecond: Int get() = (nsOfDay % 1_000_000_000L).toInt()

    /** Nanoseconds since the Unix epoch, or null when that does not fit in 64 bits (outside 1677–2262). */
    public fun toUnixNanosOrNull(): Long? {
        if (unixDay >= 0) {
            if (unixDay > MAX_NS_DAY) return null
            val base = unixDay * NS_PER_DAY
            return if (nsOfDay > Long.MAX_VALUE - base) null else base + nsOfDay
        }
        // Work from the following midnight so the intermediate product cannot overflow early.
        if (unixDay < MIN_NS_DAY) return null
        val base = (unixDay + 1) * NS_PER_DAY
        val back = nsOfDay - NS_PER_DAY
        return if (back < Long.MIN_VALUE - base) null else base + back
    }

    /** Nanoseconds since the Unix epoch. Throws [EmtRangeException] outside the 64-bit span. */
    public fun toUnixNanos(): Long =
        toUnixNanosOrNull() ?: throw EmtRangeException("instant does not fit in 64-bit nanoseconds")

    /** Milliseconds since the Unix epoch, floored. Throws [EmtRangeException] outside 64 bits. */
    public fun toEpochMillis(): Long {
        var days = unixDay
        var ms = nsOfDay / 1_000_000L
        // borrow a day before 1970 so the product overflows only when the whole value does
        if (days < 0 && ms > 0) {
            days += 1
            ms -= 86_400_000L
        }
        return Exact.addExact(Exact.mulExact(days, 86_400_000L), ms)
    }

    /** `unix_ns` as a decimal string, exact for every representable instant. */
    public fun toUnixNanosString(): String = Decimal.nanosToString(epochSeconds, nanoOfSecond.toLong())

    // ---------- written forms (SPEC §3): fractions are truncated, never rounded ----------

    /** `2026@346.53412`. Precision 0 gives the date alone, `2026@346`. */
    public fun formatStamp(precision: Int = 5): String = stamp(precision, "@")

    /** `2026@346` — the whole day. */
    public fun formatDate(): String = stamp(0, "@")

    /** `2026emt346.53412` — the only fallback where `@` is not allowed. */
    public fun formatRestricted(precision: Int = 5): String = stamp(precision, "emt")

    /** `2026%40346.53412` — for use inside a URL path or query. */
    public fun formatUrl(precision: Int = 5): String = stamp(precision, "%40")

    /** `@346.534` — DISPLAY ONLY (the year is implied). Never stored, exchanged or parsed. */
    public fun formatShort(precision: Int = 3): String =
        "@" + pad3(day) + fraction(precision)

    /** `534emt` or `534.12emt`: millidays, then decimals of a milliday. Precision is at least 3. */
    public fun formatTime(precision: Int = 3): String = formatTimeOfDay(nsOfDay, precision)

    /** `.534` — clock faces only. Precision is at least 1. */
    public fun formatClock(precision: Int = 3): String = formatClockOfDay(nsOfDay, precision)

    /** `mjd61384.53412` — the Modified Julian Date, truncated toward minus infinity. */
    public fun formatMjd(precision: Int = 5): String {
        checkPrecision(precision, 0)
        val m = mjdDay
        if (m >= 0) return "mjd" + m + fraction(precision)
        // Negative real number: -(M - f) where M = -m and f is the fraction of the day elapsed.
        val t = Decimal.fracDigits(nsOfDay, precision)
        val tIsZero = t.all { it == '0' }
        val whole = if (tIsZero) -m else -m - 1
        if (precision == 0) return "mjd-$whole"
        val frac = if (tIsZero) t else complement(t)
        return "mjd-$whole.$frac"
    }

    /**
     * The canonical stamp with 14 fraction digits, e.g. `2026@346.53412000000000` — the fewest that
     * resolve every nanosecond, so `parse(toString()) == this` always holds.
     */
    override fun toString(): String = formatStamp(14)

    // ---------- arithmetic ----------

    /** Plain addition on the instant. */
    public fun plusDays(days: Long): EmtInstant = ofUnixDay(Exact.addExact(unixDay, days), nsOfDay)

    /** Plain addition on the instant: seven days per week. */
    public fun plusWeeks(weeks: Long): EmtInstant = plusDays(Exact.mulExact(weeks, 7L))

    /** Adds (or, when negative, subtracts) nanoseconds. */
    public fun plusNanos(nanos: Long): EmtInstant {
        val days = nanos.floorDiv(NS_PER_DAY)
        var ns = nsOfDay + nanos.mod(NS_PER_DAY)
        var d = Exact.addExact(unixDay, days)
        if (ns >= NS_PER_DAY) {
            ns -= NS_PER_DAY
            d = Exact.addExact(d, 1L)
        }
        return ofUnixDay(d, ns)
    }

    /** Adds millidays (thousandths of a day, 86.4 s each). */
    public fun plusMillidays(millidays: Long): EmtInstant {
        val days = millidays.floorDiv(1000L)
        return plusDays(days).plusNanos(millidays.mod(1000L) * NS_PER_MILLIDAY)
    }

    /** Adds a [kotlin.time.Duration]. Throws [EmtRangeException] for an infinite duration. */
    public operator fun plus(duration: Duration): EmtInstant {
        if (duration.isInfinite()) throw EmtRangeException("infinite duration")
        return duration.toComponents { seconds, nanoseconds ->
            val days = seconds.floorDiv(86_400L)
            val secOfDay = seconds.mod(86_400L)
            plusDays(days).plusNanos(secOfDay * 1_000_000_000L + nanoseconds)
        }
    }

    public operator fun minus(duration: Duration): EmtInstant = plus(-duration)

    /** The exact time from [other] to this instant (as on [kotlin.time.Instant]); see also [nanosUntil]. */
    public operator fun minus(other: EmtInstant): Duration {
        val dd = Exact.subExact(unixDay, other.unixDay)
        return dd.toDuration(DurationUnit.DAYS) + (nsOfDay - other.nsOfDay).toDuration(DurationUnit.NANOSECONDS)
    }

    /**
     * The same day number [years] week-years on. A leap-week day (364–370) that lands in a short
     * year clamps to day 363, or throws [EmtRangeException] with [YearOverflow.THROW].
     * The time of day is kept.
     */
    public fun plusYears(years: Int, overflow: YearOverflow = YearOverflow.CLAMP): EmtInstant {
        val target = Exact.addExactInt(weekYear, years)
        var d = day
        if (d >= EmtCalendar.yearLength(target)) {
            if (overflow != YearOverflow.CLAMP) {
                throw EmtRangeException("no day $d in week-year $target")
            }
            d = 363
        }
        return of(target, d, nsOfDay)
    }

    /** Nanoseconds from this instant to [other]; negative when [other] is earlier. Throws on 64-bit overflow. */
    public fun nanosUntil(other: EmtInstant): Long {
        val dd = Exact.subExact(other.unixDay, unixDay)
        val dn = other.nsOfDay - nsOfDay
        // (dd * NS + dn), computed so that in-range answers never overflow part-way.
        return if (dd > 0 && dn < 0) Exact.addExact(Exact.mulExact(dd - 1, NS_PER_DAY), dn + NS_PER_DAY)
        else if (dd < 0 && dn > 0) Exact.addExact(Exact.mulExact(dd + 1, NS_PER_DAY), dn - NS_PER_DAY)
        else Exact.addExact(Exact.mulExact(dd, NS_PER_DAY), dn)
    }

    /** Whole days from this instant's day to [other]'s day (date difference, ignoring time of day). */
    public fun daysUntil(other: EmtInstant): Long = Exact.subExact(other.unixDay, unixDay)

    /** The start of this instant's day (`.000`). */
    public fun atStartOfDay(): EmtInstant = if (nsOfDay == 0L) this else EmtInstant(unixDay, 0L)

    /** The same day with another time of day. */
    public fun withNsOfDay(nsOfDay: Long): EmtInstant = ofUnixDay(unixDay, nsOfDay)

    /**
     * `parse(formatStamp(precision))`: the earliest nanosecond of the interval that a reading with
     * [precision] fraction digits names. With 14 or more digits that is this instant itself.
     */
    public fun truncatedTo(precision: Int): EmtInstant {
        checkPrecision(precision, 0)
        if (precision == 0) return atStartOfDay()
        return EmtInstant(unixDay, Decimal.fracToNs(Decimal.fracDigits(nsOfDay, precision)))
    }

    /**
     * The first instant at which a reading with [precision] fraction digits differs from this
     * one's — when a clock showing that many digits must next change. With 3 digits this is at
     * most 86.4 s away.
     */
    public fun nextReadingChange(precision: Int): EmtInstant {
        checkPrecision(precision, 0)
        if (precision == 0) return EmtInstant(checkDay(unixDay + 1), 0L)
        val digits = Decimal.fracDigits(nsOfDay, precision)
        if (digits.all { it == '9' }) return EmtInstant(checkDay(unixDay + 1), 0L)
        // The reading changes at the first whole nanosecond at or after the start of the next interval.
        val next = Decimal.fracToNs(increment(digits), Decimal.Pick.CEILING)
        return if (next >= NS_PER_DAY) EmtInstant(checkDay(unixDay + 1), 0L) else EmtInstant(unixDay, next)
    }

    // ---------- comparison ----------

    override fun compareTo(other: EmtInstant): Int {
        val c = unixDay.compareTo(other.unixDay)
        return if (c != 0) c else nsOfDay.compareTo(other.nsOfDay)
    }

    override fun equals(other: Any?): Boolean =
        other is EmtInstant && other.unixDay == unixDay && other.nsOfDay == nsOfDay

    override fun hashCode(): Int = unixDay.hashCode() * 31 + nsOfDay.hashCode()

    // ---------- private ----------

    private fun stamp(precision: Int, sep: String): String {
        checkPrecision(precision, 0)
        return formatWeekYear(weekYear) + sep + pad3(day) + fraction(precision)
    }

    private fun fraction(precision: Int): String {
        checkPrecision(precision, 0)
        return if (precision == 0) "" else "." + Decimal.fracDigits(nsOfDay, precision)
    }

    public companion object {
        /** Nanoseconds in a milliday (86.4 s), the unit of the three-digit clock. */
        public const val NS_PER_MILLIDAY: Long = NS_PER_DAY / 1000

        private const val MAX_NS_DAY = Long.MAX_VALUE / NS_PER_DAY          // 106 751
        private const val MIN_NS_DAY = -(Long.MAX_VALUE / NS_PER_DAY) - 1   // -106 752

        /** 1970-01-01T00:00Z, which is `1970@003.000`. */
        public val UNIX_EPOCH: EmtInstant = EmtInstant(0L, 0L)

        /** From a whole unix day and the nanoseconds elapsed in it. */
        @JvmStatic
        public fun ofUnixDay(unixDay: Long, nsOfDay: Long = 0L): EmtInstant {
            if (nsOfDay < 0 || nsOfDay >= NS_PER_DAY) throw EmtRangeException("time of day out of range")
            return EmtInstant(checkDay(unixDay), nsOfDay)
        }

        /** From nanoseconds since the Unix epoch (may be negative). */
        @JvmStatic
        public fun ofUnixNanos(unixNanos: Long): EmtInstant =
            EmtInstant(unixNanos.floorDiv(NS_PER_DAY), unixNanos.mod(NS_PER_DAY))

        /** From seconds since the Unix epoch plus a nanosecond adjustment of either sign. */
        @JvmStatic
        public fun ofEpochSeconds(epochSeconds: Long, nanoAdjustment: Long = 0L): EmtInstant {
            val sec = Exact.addExact(epochSeconds, nanoAdjustment.floorDiv(1_000_000_000L))
            val nano = nanoAdjustment.mod(1_000_000_000L)
            return ofUnixDay(sec.floorDiv(86_400L), sec.mod(86_400L) * 1_000_000_000L + nano)
        }

        /** From milliseconds since the Unix epoch. */
        @JvmStatic
        public fun ofEpochMillis(epochMillis: Long): EmtInstant =
            EmtInstant(epochMillis.floorDiv(86_400_000L), epochMillis.mod(86_400_000L) * 1_000_000L)

        /** From `unix_ns` written as a decimal integer of any size (as in `vectors.json`). */
        @JvmStatic
        public fun ofUnixNanosString(unixNanos: String): EmtInstant {
            val neg = unixNanos.startsWith("-")
            val digits = if (neg) unixNanos.substring(1) else unixNanos
            if (digits.isEmpty() || digits.length > 30 || !Decimal.allAsciiDigits(digits)) {
                throw EmtFormatException("not a decimal integer: \"$unixNanos\"")
            }
            val cut = maxOf(0, digits.length - 9)
            val sec = if (cut == 0) 0L else digits.substring(0, cut).toLongOrNull()
                ?: throw EmtRangeException("instant out of range")
            val nano = digits.substring(cut).toLong()
            return if (!neg) ofEpochSeconds(sec, nano)
            else if (nano == 0L) ofEpochSeconds(-sec, 0L)
            else ofEpochSeconds(-sec - 1, 1_000_000_000L - nano)
        }

        /**
         * From EMT fields. Throws [EmtRangeException] when the day does not exist in that
         * week-year (`2025@364`: 2025 is a short year) or the time of day is out of range.
         */
        @JvmStatic
        public fun of(weekYear: Int, day: Int, nsOfDay: Long = 0L): EmtInstant {
            if (weekYear > EmtCalendar.MAX_WEEK_YEAR || weekYear < -EmtCalendar.MAX_WEEK_YEAR) {
                throw EmtRangeException("week-year out of range")
            }
            if (day < 0 || day >= EmtCalendar.yearLength(weekYear)) {
                throw EmtRangeException("day $day out of range for week-year $weekYear")
            }
            if (nsOfDay < 0 || nsOfDay >= NS_PER_DAY) throw EmtRangeException("time of day out of range")
            return EmtInstant(EmtCalendar.yearStart(weekYear) + day, nsOfDay)
        }

        /** Reads a date in words (`the 11th Thursday of Q4 2026`, …); see [EmtWords.parse]. */
        @JvmStatic
        public fun parseWords(text: String): EmtInstant = EmtWords.parse(text)

        /** The current instant, from the system clock. */
        @JvmStatic
        public fun now(): EmtInstant {
            val now = kotlin.time.Clock.System.now()
            return ofEpochSeconds(now.epochSeconds, now.nanosecondsOfSecond.toLong())
        }

        // ----- time of day alone (a time alone is not an instant) -----

        /** `534emt` / `534.12emt` for a number of nanoseconds into the day. */
        @JvmStatic
        public fun formatTimeOfDay(nsOfDay: Long, precision: Int = 3): String {
            checkPrecision(precision, 3, "a time alone has at least three digits")
            checkNsOfDay(nsOfDay)
            val d = Decimal.fracDigits(nsOfDay, precision)
            return d.substring(0, 3) + (if (precision > 3) "." + d.substring(3) else "") + "emt"
        }

        /** `.534` for a number of nanoseconds into the day — clock faces only. */
        @JvmStatic
        public fun formatClockOfDay(nsOfDay: Long, precision: Int = 3): String {
            checkPrecision(precision, 1, "precision must be at least 1")
            checkNsOfDay(nsOfDay)
            return "." + Decimal.fracDigits(nsOfDay, precision)
        }

        // ----- parsing (strict) -----

        /**
         * Parses a stamp (`2026@346.534`), the restricted form (`2026emt346.534`) or a day count
         * (`mjd61384.534`, `MJD 61384.534`) to the **earliest nanosecond inside the interval it
         * names** (SPEC §3), so `parse(s).format(p) == s`, and 14 or more digits carry a nanosecond
         * exactly. The whole string must match. Throws [EmtFormatException] or [EmtRangeException]
         * (both are [IllegalArgumentException]).
         */
        @JvmStatic
        public fun parse(text: String): EmtInstant = Parser.parse(text)

        /** As [parse], returning null instead of throwing. */
        @JvmStatic
        public fun parseOrNull(text: String): EmtInstant? =
            try { Parser.parse(text) } catch (_: IllegalArgumentException) { null }

        /**
         * As [parse], also accepting the `%40` spelling used inside URLs (the first `%40` is read as
         * `@`). A raw `@` is accepted too, as in the reference, since some clients decode the path first.
         */
        @JvmStatic
        public fun parseUrl(text: String): EmtInstant = Parser.parse(text.replaceFirst("%40", "@"))

        /** `534emt`, `534.12emt`, `534 EMT` → nanoseconds into the day. */
        @JvmStatic
        public fun parseTimeOfDay(text: String): Long = Parser.parseTime(text)

        /** As [parseTimeOfDay], returning null instead of throwing. */
        @JvmStatic
        public fun parseTimeOfDayOrNull(text: String): Long? =
            try { Parser.parseTime(text) } catch (_: IllegalArgumentException) { null }

        /**
         * Spoken English for a three-digit time (SPEC §3): 534 → "five thirty-four E M T".
         * [millidays] is 0–999.
         */
        @JvmStatic
        public fun spokenTime(millidays: Int): String = Spoken.time(millidays)

        // ----- shared private helpers -----

        internal fun formatWeekYear(weekYear: Int): String {
            val abs = if (weekYear < 0) -weekYear.toLong() else weekYear.toLong()
            return (if (weekYear < 0) "-" else "") + abs.toString().padStart(4, '0')
        }

        private fun pad3(n: Int): String = n.toString().padStart(3, '0')

        private fun checkPrecision(precision: Int, min: Int, message: String? = null) {
            if (precision < min || precision > MAX_FRACTION_DIGITS) {
                throw EmtRangeException(message ?: "precision must be $min..$MAX_FRACTION_DIGITS")
            }
        }

        private fun checkNsOfDay(nsOfDay: Long) {
            if (nsOfDay < 0 || nsOfDay >= NS_PER_DAY) throw EmtRangeException("time of day out of range")
        }

        private fun checkDay(unixDay: Long): Long {
            if (unixDay > EmtCalendar.MAX_UNIX_DAY || unixDay < EmtCalendar.MIN_UNIX_DAY) {
                throw EmtRangeException("instant out of range")
            }
            return unixDay
        }

        /** 10^n − t for an n-digit decimal string t that is not all zeros. */
        private fun complement(t: String): String {
            val out = CharArray(t.length)
            var borrowed = false // becomes true once we have passed the last non-zero digit
            for (i in t.indices.reversed()) {
                val d = t[i] - '0'
                out[i] = when {
                    borrowed -> '0' + (9 - d)
                    d == 0 -> '0'
                    else -> { borrowed = true; '0' + (10 - d) }
                }
            }
            return out.concatToString()
        }

        /** t + 1 for a decimal string that is not all nines, same width. */
        private fun increment(t: String): String {
            val out = t.toCharArray()
            var i = out.size - 1
            while (out[i] == '9') { out[i] = '0'; i-- }
            out[i] = out[i] + 1
            return out.concatToString()
        }
    }
}

/** Overflow-checked integer arithmetic, available on every Kotlin target. */
internal object Exact {
    fun addExact(a: Long, b: Long): Long {
        val r = a + b
        if (((a xor r) and (b xor r)) < 0) throw EmtRangeException("arithmetic overflow")
        return r
    }

    fun subExact(a: Long, b: Long): Long {
        val r = a - b
        if (((a xor b) and (a xor r)) < 0) throw EmtRangeException("arithmetic overflow")
        return r
    }

    fun mulExact(a: Long, b: Long): Long {
        if (a == 0L || b == 0L) return 0L
        val r = a * b
        if (r / b != a || (a == -1L && b == Long.MIN_VALUE) || (b == -1L && a == Long.MIN_VALUE)) {
            throw EmtRangeException("arithmetic overflow")
        }
        return r
    }

    fun addExactInt(a: Int, b: Int): Int {
        val r = a.toLong() + b.toLong()
        if (r > EmtCalendar.MAX_WEEK_YEAR || r < -EmtCalendar.MAX_WEEK_YEAR) {
            throw EmtRangeException("week-year out of range")
        }
        return r.toInt()
    }
}
