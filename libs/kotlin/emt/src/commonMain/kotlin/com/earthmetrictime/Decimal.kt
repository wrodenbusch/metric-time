package com.earthmetrictime

/** Exact decimal helpers. Integer arithmetic only: no binary floating point anywhere. */
internal object Decimal {
    private const val E9 = 1_000_000_000L

    fun isAsciiDigit(c: Char): Boolean = c in '0'..'9'

    fun allAsciiDigits(s: CharSequence): Boolean {
        for (c in s) if (!isAsciiDigit(c)) return false
        return true
    }

    /** `floor(nsOfDay * 10^precision / NS_PER_DAY)`, zero-padded to [precision] digits. */
    fun fracDigits(nsOfDay: Long, precision: Int): String {
        require(precision in 0..MAX_FRACTION_DIGITS) { "precision must be 0..$MAX_FRACTION_DIGITS" }
        return digitsOfDay(nsOfDay, precision)
    }

    /** As [fracDigits] without the 18-digit cap: durations shift up to 6 more digits into the unit. */
    fun digitsOfDay(nsOfDay: Long, precision: Int): String {
        val sb = StringBuilder(precision)
        var rem = nsOfDay // 0 <= rem < NS_PER_DAY, so rem * 10 cannot overflow
        repeat(precision) {
            rem *= 10
            sb.append('0' + (rem / NS_PER_DAY).toInt())
            rem %= NS_PER_DAY
        }
        return sb.toString()
    }

    private const val E18 = 1_000_000_000_000_000_000L
    const val MAX_SCALED_DIGITS = 27

    /** How [fracToNs] resolves an interval that does not start on a whole nanosecond. */
    enum class Pick {
        /** The earliest whole nanosecond inside the interval, else the floor of its start (SPEC §3). */
        EARLIEST,

        /** The ceiling of the interval's start, whether or not it is inside the interval. */
        CEILING,

        /**
         * For a magnitude that will be negated: the largest whole nanosecond `c` with `-c` inside
         * the negated interval — the floor of the start when the interval reaches it, else one more.
         */
        NEGATED,
    }

    /**
     * The decimal fraction `0.d` of a day (up to 27 ASCII digits `d`) as whole nanoseconds, for the
     * interval `[0.d, 0.d + 10^-len(d))` it names. With [Pick.EARLIEST] this is `_earliest` of the
     * reference; the result is always below [NS_PER_DAY]. With the other modes it may equal it.
     */
    fun fracToNs(digits: String, pick: Pick = Pick.EARLIEST): Long {
        if (digits.isEmpty()) return 0
        require(digits.length <= MAX_SCALED_DIGITS)
        // Pad to 27 digits in three limbs: G = a*10^18 + b*10^9 + c. Then
        //   G * (86400 * 10^9) / 10^27 = a*86400 + (b*86400)/10^9 + (c*86400)/10^18,
        // and every intermediate fits comfortably in a Long.
        val padded = digits.padEnd(MAX_SCALED_DIGITS, '0')
        val a = padded.substring(0, 9).toLong()
        val b = padded.substring(9, 18).toLong() * 86_400L
        val c = padded.substring(18, 27).toLong() * 86_400L
        val tail = (b % E9) * E9 + c               // < 1.0001 * 10^18
        val floor = a * 86_400L + b / E9 + tail / E18
        val rem = tail % E18                       // the fraction of a nanosecond, in 10^-18 ns
        if (rem == 0L) return floor
        // The interval's width in the same 10^-18 ns units is 86400 * 10^(27 - len). Up to 13
        // digits it exceeds a whole nanosecond, so the interval always contains one.
        val wide = digits.length <= 13
        val width = if (wide) 0L else 86_400L * pow10(MAX_SCALED_DIGITS - digits.length)
        return when (pick) {
            Pick.CEILING -> floor + 1
            Pick.EARLIEST -> if (wide || E18 - rem < width) floor + 1 else floor
            Pick.NEGATED -> if (wide || rem < width) floor else floor + 1
        }
    }

    private fun pow10(n: Int): Long {
        var r = 1L
        repeat(n) { r *= 10 }
        return r
    }

    /** Decimal string of `sec * 10^9 + nano` where `0 <= nano < 10^9` (may exceed 64 bits). */
    fun nanosToString(sec: Long, nano: Long): String {
        if (sec >= 0) return if (sec == 0L) nano.toString() else sec.toString() + pad9(nano)
        if (nano == 0L) return sec.toString() + "000000000"
        val s = -(sec + 1)
        val n = E9 - nano
        return "-" + (if (s == 0L) n.toString() else s.toString() + pad9(n))
    }

    private fun pad9(n: Long): String = n.toString().padStart(9, '0')
}
