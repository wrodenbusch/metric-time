package org.earthmetrictime

/** Spoken English for a three-digit time (SPEC §3, `spoken` vectors). */
internal object Spoken {
    private val ones = arrayOf(
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
        "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
    )
    private val tens = arrayOf("", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety")

    /** First digit as a word, then the last two digits as a number: `00` is "hundred", `0n` is "oh n". */
    fun time(millidays: Int): String {
        if (millidays < 0 || millidays > 999) throw EmtRangeException("millidays out of range")
        val h = millidays / 100
        val r = millidays % 100
        val tail = when {
            r == 0 -> "hundred"
            r < 10 -> "oh " + ones[r]
            r < 20 -> ones[r]
            else -> tens[r / 10] + (if (r % 10 != 0) "-" + ones[r % 10] else "")
        }
        return ones[h] + " " + tail + " E M T"
    }
}
