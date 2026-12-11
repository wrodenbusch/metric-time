package org.earthmetrictime

import kotlin.jvm.JvmStatic
import kotlin.time.Duration
import kotlin.time.DurationUnit
import kotlin.time.toDuration

/**
 * The units of duration (SPEC §3b), largest first. [nanos] is the size of one unit; the symbol is
 * what follows the number in a written duration. Read a clock digit by digit: `.534` is 5 deci,
 * 3 centi, 4 milli.
 */
public enum class EmtUnit(
    /** The symbol written after the number: `d`, `dd`, `cd`, `md`, `ud`. */
    public val suffix: String,
    internal val zeros: Int,
    /** The formal name, singular and plural: "centiday", "centidays". */
    public val formalName: String,
    /** The everyday name, which has no plural except for days: "centi". */
    public val shortName: String,
) {
    /** Day `d`: 86 400 s. */
    DAY("d", 0, "day", "day"),

    /** Deciday `dd`: 2 h 24 min. */
    DECIDAY("dd", 1, "deciday", "deci"),

    /** Centiday `cd`: 14 min 24 s. (`cd` is the candela only outside durations.) */
    CENTIDAY("cd", 2, "centiday", "centi"),

    /** Milliday `md`: 86.4 s. */
    MILLIDAY("md", 3, "milliday", "milli"),

    /** Microday `ud`: 0.0864 s. Written `ud`; `µd` is read as the same unit. */
    MICRODAY("ud", 6, "microday", "micro"),
    ;

    /** Nanoseconds in one unit. */
    public val nanos: Long get() = NS_PER_DAY / pow10(zeros)

    /** One unit as a [kotlin.time.Duration] (exact: every unit is a whole number of nanoseconds). */
    public val duration: Duration get() = nanos.toDuration(DurationUnit.NANOSECONDS)

    private companion object {
        fun pow10(n: Int): Long { var r = 1L; repeat(n) { r *= 10 }; return r }
    }
}

/** How [EmtDuration.words] names the unit (SPEC §3b). */
public enum class DurationWordsStyle {
    /** Everyday: "2 centi", "1 deci", "3 days" — deci, centi, milli, micro have no plural. */
    SHORT,

    /** Formal: "2 centidays", "1 deciday", "3 days". */
    FORMAL,
}

/** Duration formatting (SPEC §3, §3b). Values are truncated toward zero, never rounded. */
public object EmtDuration {
    /** Nanoseconds in a day (`d`). */
    public const val DAY: Long = NS_PER_DAY

    /** Nanoseconds in a deciday (`dd`, 2 h 24 min). */
    public const val DECIDAY: Long = NS_PER_DAY / 10

    /** Nanoseconds in a centiday (`cd`, 14 min 24 s). */
    public const val CENTIDAY: Long = NS_PER_DAY / 100

    /** Nanoseconds in a milliday (`md`, 86.4 s). */
    public const val MILLIDAY: Long = NS_PER_DAY / 1000

    /** Nanoseconds in a microday (`ud`, 0.0864 s). */
    public const val MICRODAY: Long = NS_PER_DAY / 1_000_000

    /**
     * A duration in words (SPEC §3b): "2 centi" ([DurationWordsStyle.SHORT]) or "2 centidays"
     * ([DurationWordsStyle.FORMAL]). The number is exactly [format]'s (truncated toward zero,
     * [precision] decimals); the name is singular only when that number is exactly `1` or `-1`.
     * [unit] null means automatic: the largest unit of which the duration holds at least one whole
     * (30 minutes is "2 centi", 3 hours "1 deci", 36 hours "1 day"), microdays below that.
     */
    public fun words(
        nanos: Long,
        unit: EmtUnit? = null,
        style: DurationWordsStyle = DurationWordsStyle.SHORT,
        precision: Int = 0,
    ): String = EmtSpan.ofNanos(nanos).words(unit, style, precision)

    /**
     * Strict inverse of [words], for both styles: "2 centi", "1 deciday", "0.5 days", "-3 milli".
     * Exact spacing and lower case; a singular name only with the number `1`/`-1` and a plural name
     * never with it. Returns the earliest value of the written interval, as [parse] does.
     */
    public fun parseWords(text: String): EmtSpan = Parser.parseDurationWords(text)

    /** As [parseWords], returning null instead of throwing. */
    public fun parseWordsOrNull(text: String): EmtSpan? =
        try { Parser.parseDurationWords(text) } catch (_: IllegalArgumentException) { null }

    /** `0.062d`, `2.08cd`, `62.500md`, `62500ud` for a signed number of nanoseconds. */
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

    /** In words, exactly as [EmtDuration.words], without the 64-bit limit. */
    public fun words(
        unit: EmtUnit? = null,
        style: DurationWordsStyle = DurationWordsStyle.SHORT,
        precision: Int = 0,
    ): String {
        val u = unit ?: EmtUnit.entries.firstOrNull { days > 0 || nanosOfDay >= it.nanos } ?: EmtUnit.MICRODAY
        val number = format(u, precision).removeSuffix(u.suffix)
        val one = number.removePrefix("-") == "1"
        val name = when {
            u == EmtUnit.DAY -> if (one) "day" else "days"
            style == DurationWordsStyle.SHORT -> u.shortName
            else -> if (one) u.formalName else u.formalName + "s"
        }
        return "$number $name"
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
