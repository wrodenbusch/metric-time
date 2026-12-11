package org.earthmetrictime

/** Strict hand-written parsers. ASCII digits only; the whole string must match. */
internal object Parser {
    private fun fail(s: String): Nothing =
        throw EmtFormatException("not an Earth Metric Time string: \"$s\"")

    /** Index just past the run of ASCII digits starting at [from]. */
    private fun digitsEnd(s: String, from: Int): Int {
        var i = from
        while (i < s.length && Decimal.isAsciiDigit(s[i])) i++
        return i
    }

    fun parse(s: String): EmtInstant {
        if (s.startsWith("mjd") || s.startsWith("MJD")) return parseMjd(s)
        return parseStamp(s)
    }

    // \A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\Z
    private fun parseStamp(s: String): EmtInstant {
        var i = 0
        val negative = s.startsWith("-")
        if (negative) i = 1
        val yEnd = digitsEnd(s, i)
        val y = s.substring(i, yEnd)
        if (y.length < 4) fail(s)
        i = yEnd
        i = when {
            s.startsWith("@", i) -> i + 1
            s.startsWith("emt", i) -> i + 3
            else -> fail(s)
        }
        val dEnd = digitsEnd(s, i)
        if (dEnd - i != 3) fail(s)
        val day = s.substring(i, dEnd).toInt()
        i = dEnd
        var frac = ""
        if (i < s.length) {
            if (s[i] != '.') fail(s)
            val fEnd = digitsEnd(s, i + 1)
            frac = s.substring(i + 1, fEnd)
            if (frac.isEmpty() || frac.length > MAX_FRACTION_DIGITS || fEnd != s.length) fail(s)
        }
        if (y.length > 4 && y[0] == '0') throw EmtFormatException("non-canonical year: \"$s\"")
        if (y.length > 9) throw EmtRangeException("week-year out of range: \"$s\"")
        val yv = y.toInt()
        if (negative && yv == 0) throw EmtFormatException("non-canonical year: \"$s\"")
        return EmtInstant.of(if (negative) -yv else yv, day, Decimal.fracToNs(frac))
    }

    // \A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\Z
    private fun parseMjd(s: String): EmtInstant {
        var i = 3
        if (s.startsWith("MJD ")) i = 4
        val negative = s.startsWith("-", i)
        if (negative) i++
        val nEnd = digitsEnd(s, i)
        val n = s.substring(i, nEnd)
        if (n.isEmpty()) fail(s)
        i = nEnd
        var frac = ""
        if (i < s.length) {
            if (s[i] != '.') fail(s)
            val fEnd = digitsEnd(s, i + 1)
            frac = s.substring(i + 1, fEnd)
            if (frac.isEmpty() || frac.length > MAX_FRACTION_DIGITS || fEnd != s.length) fail(s)
        }
        if (n.length > 1 && n[0] == '0') throw EmtFormatException("non-canonical day count: \"$s\"")
        if (n.length > 12) throw EmtRangeException("day count out of range: \"$s\"")
        val whole = n.toLong()
        if (!negative) return EmtInstant.ofUnixDay(whole - MJD_UNIX_EPOCH, Decimal.fracToNs(frac))
        if (whole == 0L && frac.all { it == '0' }) throw EmtFormatException("negative zero: \"$s\"")
        // -(whole + 0.frac) days: the earliest nanosecond inside the named (negative) interval.
        val c = Decimal.fracToNs(frac, Decimal.Pick.NEGATED) // 0..NS_PER_DAY
        val mjdDay = -whole
        return when (c) {
            0L -> EmtInstant.ofUnixDay(mjdDay - MJD_UNIX_EPOCH, 0L)
            NS_PER_DAY -> EmtInstant.ofUnixDay(mjdDay - 1 - MJD_UNIX_EPOCH, 0L)
            else -> EmtInstant.ofUnixDay(mjdDay - 1 - MJD_UNIX_EPOCH, NS_PER_DAY - c)
        }
    }

    // \A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\Z
    fun parseTime(s: String): Long {
        fun bad(): Nothing = throw EmtFormatException("not an Earth Metric Time time of day: \"$s\"")
        val mEnd = digitsEnd(s, 0)
        if (mEnd != 3) bad()
        var i = 3
        var frac = ""
        if (s.startsWith(".", i)) {
            val fEnd = digitsEnd(s, i + 1)
            frac = s.substring(i + 1, fEnd)
            if (frac.isEmpty() || frac.length > 15) bad()
            i = fEnd
        }
        val suffix = s.substring(i)
        if (suffix != "emt" && suffix != " EMT") bad()
        return Decimal.fracToNs(s.substring(0, 3) + frac)
    }

    // \A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|µd)\Z
    fun parseDuration(s: String): EmtSpan {
        fun bad(): Nothing = throw EmtFormatException("not an Earth Metric Time duration: \"$s\"")
        var i = 0
        val negative = s.startsWith("-")
        if (negative) i = 1
        val nEnd = digitsEnd(s, i)
        val n = s.substring(i, nEnd)
        if (n.isEmpty()) bad()
        i = nEnd
        var frac = ""
        if (s.startsWith(".", i)) {
            val fEnd = digitsEnd(s, i + 1)
            frac = s.substring(i + 1, fEnd)
            if (frac.isEmpty() || frac.length > MAX_FRACTION_DIGITS) bad()
            i = fEnd
        }
        val zeros = when (s.substring(i)) {
            "d" -> 0
            "dd" -> 1
            "cd" -> 2
            "md" -> 3
            "ud", "µd" -> 6
            else -> bad()
        }
        if (n.length > 1 && n[0] == '0') throw EmtFormatException("non-canonical duration: \"$s\"")
        // Move the decimal point left by the unit's zeros to get days: whole days, then a fraction.
        val padded = n.padStart(zeros + 1, '0')
        val wholeDigits = padded.substring(0, padded.length - zeros)
        if (wholeDigits.length > 15) throw EmtRangeException("duration out of range: \"$s\"")
        val dayFraction = padded.substring(padded.length - zeros) + frac
        return EmtSpan.of(negative, wholeDigits.toLong(), Decimal.fracToNs(dayFraction))
    }

    private val DURATION_WORDS = Regex("(-?[0-9]+(?:\\.[0-9]{1,18})?) ([a-z]+)")

    /** Word → (unit, number): ONE = singular (needs exactly 1), MANY = plural (never 1), ANY = no plural. */
    private val UNIT_WORDS: Map<String, Pair<EmtUnit, Int>> = buildMap {
        for (u in EmtUnit.entries) {
            if (u == EmtUnit.DAY) {
                put("day", u to ONE); put("days", u to MANY)
            } else {
                put(u.formalName, u to ONE); put(u.formalName + "s", u to MANY); put(u.shortName, u to ANY)
            }
        }
    }
    private const val ONE = 1
    private const val MANY = 2
    private const val ANY = 0

    // \A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\Z, then the unit name
    fun parseDurationWords(s: String): EmtSpan {
        val m = DURATION_WORDS.matchEntire(s)
        val entry = m?.let { UNIT_WORDS[it.groupValues[2]] }
            ?: throw EmtFormatException("not an Earth Metric Time duration in words: \"$s\"")
        val number = m.groupValues[1]
        val isOne = number.removePrefix("-") == "1"
        if (entry.second == ONE && !isOne) throw EmtFormatException("singular unit name needs the number 1: \"$s\"")
        if (entry.second == MANY && isOne) throw EmtFormatException("plural unit name with the number 1: \"$s\"")
        return parseDuration(number + entry.first.suffix)
    }
}
