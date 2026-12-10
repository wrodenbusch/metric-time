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
        val sb = StringBuilder(precision)
        var rem = nsOfDay // 0 <= rem < NS_PER_DAY, so rem * 10 cannot overflow
        repeat(precision) {
            rem *= 10
            sb.append('0' + (rem / NS_PER_DAY).toInt())
            rem %= NS_PER_DAY
        }
        return sb.toString()
    }

    /**
     * For 1–18 ASCII digits `d`, the day fraction `0.d` in nanoseconds:
     * `floor(int(d) * NS_PER_DAY / 10^len(d))`.
     */
    fun fracToNs(digits: String): Long = fracToNsWithRemainder(digits) { _ -> }

    /** As [fracToNs]; [exact] receives whether the division had no remainder. */
    inline fun fracToNsWithRemainder(digits: String, exact: (Boolean) -> Unit): Long {
        if (digits.isEmpty()) {
            exact(true)
            return 0
        }
        // Pad to 18 digits: F18 = a * 10^9 + b. Then F18 * (86400 * 10^9) / 10^18
        //   = a * 86400 + b * 86400 / 10^9, and both products fit comfortably in a Long.
        val padded = digits.padEnd(18, '0')
        val a = padded.substring(0, 9).toLong()
        val b = padded.substring(9, 18).toLong() * 86_400L
        exact(b % E9 == 0L)
        return a * 86_400L + b / E9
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
