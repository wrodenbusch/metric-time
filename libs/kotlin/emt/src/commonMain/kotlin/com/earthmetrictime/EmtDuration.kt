package com.earthmetrictime

import kotlin.time.Duration

/** The units a duration may be written in. Deciday and centiday are always written as words. */
public enum class EmtUnit(public val suffix: String, internal val zeros: Int) {
    /** Decimal days: `0.062d`. */
    DAY("d", 0),

    /** Millidays (86.4 s): `62.5md`. */
    MILLIDAY("md", 3),

    /** Microdays (86.4 ms): `62500ud`. Written `ud`; `µd` is the same unit. */
    MICRODAY("ud", 6),
}

/** Duration formatting (SPEC §3). Values are truncated toward zero, never rounded. */
public object EmtDuration {
    /** `0.062d`, `62.500md`, `62500ud` for a signed number of nanoseconds. */
    public fun format(nanos: Long, unit: EmtUnit = EmtUnit.DAY, precision: Int = 3): String {
        if (precision < 0 || precision > MAX_FRACTION_DIGITS - unit.zeros) {
            throw EmtRangeException("precision must be 0..${MAX_FRACTION_DIGITS - unit.zeros}")
        }
        // Split first so that Long.MIN_VALUE needs no special case.
        val wholeDays = nanos / NS_PER_DAY
        val rem = nanos % NS_PER_DAY
        val days = if (wholeDays < 0) -wholeDays else wholeDays
        val remAbs = if (rem < 0) -rem else rem
        val all = days.toString() + Decimal.fracDigits(remAbs, unit.zeros + precision)
        val whole = all.substring(0, all.length - precision).trimStart('0').ifEmpty { "0" }
        val frac = all.substring(all.length - precision)
        val isZero = all.all { it == '0' }
        return buildString {
            if (nanos < 0 && !isZero) append('-')
            append(whole)
            if (precision > 0) append('.').append(frac)
            append(unit.suffix)
        }
    }

    /** Nanoseconds in a whole number of millidays. */
    public fun millidaysToNanos(millidays: Long): Long = Math.mulExact(millidays, EmtInstant.NS_PER_MILLIDAY)
}

/** `0.062d`, `62.500md`, … for a finite [Duration] (which carries nanoseconds up to about ±146 years). */
public fun Duration.toEmtString(unit: EmtUnit = EmtUnit.DAY, precision: Int = 3): String {
    if (isInfinite()) throw EmtRangeException("infinite duration")
    val ns = toComponents { seconds, nanoseconds ->
        Math.addExact(Math.mulExact(seconds, 1_000_000_000L), nanoseconds.toLong())
    }
    return EmtDuration.format(ns, unit, precision)
}
