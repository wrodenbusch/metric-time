package org.earthmetrictime

import kotlin.jvm.JvmStatic
import kotlin.time.Duration
import kotlin.time.DurationUnit
import kotlin.time.toDuration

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
        // Split first so that Long.MIN_VALUE needs no special case.
        val wholeDays = nanos / NS_PER_DAY
        val rem = nanos % NS_PER_DAY
        return formatParts(nanos < 0, if (wholeDays < 0) -wholeDays else wholeDays, if (rem < 0) -rem else rem, unit, precision)
    }

    internal fun formatParts(negative: Boolean, days: Long, remAbs: Long, unit: EmtUnit, precision: Int): String {
        if (precision < 0 || precision > MAX_FRACTION_DIGITS) {
            throw EmtRangeException("precision must be 0..$MAX_FRACTION_DIGITS")
        }
        val all = days.toString() + Decimal.digitsOfDay(remAbs, unit.zeros + precision)
        val whole = all.substring(0, all.length - precision).trimStart('0').ifEmpty { "0" }
        val frac = all.substring(all.length - precision)
        val isZero = all.all { it == '0' }
        return buildString {
            if (negative && !isZero) append('-')
            append(whole)
            if (precision > 0) append('.').append(frac)
            append(unit.suffix)
        }
    }

    /**
     * Parses `0.0625d`, `62.5md`, `10ud` (or `µd`), `-1.5d`. Strict: no whitespace, no `+`, no
     * leading zeros beyond a single `0`, at most 18 fraction digits. The magnitude is found by the
     * same rule as for instants — the smallest whole nanosecond inside the written interval, else
     * truncated toward zero — so `format(parse(s)) == s`, and 14 fraction digits of a day carry a
     * nanosecond duration exactly. The result can exceed 64-bit nanoseconds, hence [EmtSpan].
     */
    public fun parse(text: String): EmtSpan = Parser.parseDuration(text)

    /** As [parse], returning null instead of throwing. */
    public fun parseOrNull(text: String): EmtSpan? =
        try { Parser.parseDuration(text) } catch (_: IllegalArgumentException) { null }

    /** Nanoseconds in a whole number of millidays. */
    public fun millidaysToNanos(millidays: Long): Long = Exact.mulExact(millidays, EmtInstant.NS_PER_MILLIDAY)
}

/** `0.062d`, `62.500md`, … for a finite [Duration] (which carries nanoseconds up to about ±146 years). */
public fun Duration.toEmtString(unit: EmtUnit = EmtUnit.DAY, precision: Int = 3): String {
    if (isInfinite()) throw EmtRangeException("infinite duration")
    val ns = toComponents { seconds, nanoseconds ->
        Exact.addExact(Exact.mulExact(seconds, 1_000_000_000L), nanoseconds.toLong())
    }
    return EmtDuration.format(ns, unit, precision)
}

/**
 * An exact signed length of time: whole days plus nanoseconds, so that a parsed duration such as
 * `123456789.123456789d` (far beyond 64-bit nanoseconds) is not lost. Zero is never negative.
 */
public class EmtSpan private constructor(
    /** True for a span below zero. */
    public val isNegative: Boolean,
    /** Whole days of the magnitude. */
    public val days: Long,
    /** Nanoseconds of the magnitude beyond [days], `0 until 86_400_000_000_000`. */
    public val nanosOfDay: Long,
) : Comparable<EmtSpan> {

    /** Signed nanoseconds, or null when they do not fit in 64 bits (beyond about ±292 years). */
    public fun toNanosOrNull(): Long? {
        if (days > Long.MAX_VALUE / NS_PER_DAY) return null
        val base = days * NS_PER_DAY
        // A negative magnitude may reach 2^63 (Long.MIN_VALUE), one more than the positive limit.
        if (isNegative) {
            if (nanosOfDay - 1 > Long.MAX_VALUE - base) return null
            return -base - nanosOfDay
        }
        if (nanosOfDay > Long.MAX_VALUE - base) return null
        return base + nanosOfDay
    }

    /** Signed nanoseconds. Throws [EmtRangeException] beyond the 64-bit span. */
    public fun toNanos(): Long = toNanosOrNull() ?: throw EmtRangeException("duration does not fit in 64-bit nanoseconds")

    /** Signed nanoseconds as a decimal string, exact for every span. */
    public fun toNanosString(): String {
        // days * 86 400 can exceed 64 bits (up to 15 whole-day digits parse), so the seconds are
        // built in two limbs, hi * 10^6 + lo, each of which stays far inside a Long.
        var hi = (days / 1_000_000L) * 86_400L
        var lo = (days % 1_000_000L) * 86_400L + nanosOfDay / 1_000_000_000L
        hi += lo / 1_000_000L
        lo %= 1_000_000L
        val seconds = if (hi == 0L) lo.toString() else hi.toString() + lo.toString().padStart(6, '0')
        val nanos = (nanosOfDay % 1_000_000_000L).toString().padStart(9, '0')
        val magnitude = (seconds + nanos).trimStart('0').ifEmpty { "0" }
        return if (isNegative) "-$magnitude" else magnitude
    }

    /**
     * As a [kotlin.time.Duration], which keeps nanoseconds up to about ±146 years and milliseconds
     * beyond. Throws [EmtRangeException] for a span too large for a finite [Duration] (about
     * ±1.07 × 10^11 days), rather than returning [Duration.INFINITE].
     */
    public fun toDuration(): Duration {
        val magnitude = days.toDuration(DurationUnit.DAYS) + nanosOfDay.toDuration(DurationUnit.NANOSECONDS)
        if (magnitude.isInfinite()) throw EmtRangeException("duration too large for kotlin.time.Duration")
        return if (isNegative) -magnitude else magnitude
    }

    /** `0.062d`, `62.500md`, … exactly as [EmtDuration.format], without the 64-bit limit. */
    public fun format(unit: EmtUnit = EmtUnit.DAY, precision: Int = 3): String =
        EmtDuration.formatParts(isNegative, days, nanosOfDay, unit, precision)

    override fun compareTo(other: EmtSpan): Int {
        if (isNegative != other.isNegative) return if (isNegative) -1 else 1
        val c = if (days != other.days) days.compareTo(other.days) else nanosOfDay.compareTo(other.nanosOfDay)
        return if (isNegative) -c else c
    }

    override fun equals(other: Any?): Boolean =
        other is EmtSpan && other.isNegative == isNegative && other.days == days && other.nanosOfDay == nanosOfDay

    override fun hashCode(): Int = (days.hashCode() * 31 + nanosOfDay.hashCode()) * 31 + isNegative.hashCode()

    override fun toString(): String = format(EmtUnit.DAY, 14)

    public companion object {
        /** From a sign and a magnitude of whole days plus nanoseconds. */
        @JvmStatic
        public fun of(negative: Boolean, days: Long, nanosOfDay: Long): EmtSpan {
            if (days < 0 || nanosOfDay < 0 || nanosOfDay >= NS_PER_DAY) throw EmtRangeException("duration out of range")
            return EmtSpan(negative && (days != 0L || nanosOfDay != 0L), days, nanosOfDay)
        }

        /** From signed nanoseconds. */
        @JvmStatic
        public fun ofNanos(nanos: Long): EmtSpan {
            val d = nanos / NS_PER_DAY
            val r = nanos % NS_PER_DAY
            return of(nanos < 0, if (d < 0) -d else d, if (r < 0) -r else r)
        }
    }
}
