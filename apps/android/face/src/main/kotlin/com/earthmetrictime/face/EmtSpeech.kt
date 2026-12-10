package com.earthmetrictime.face

import com.earthmetrictime.EmtInstant

/**
 * Spoken English for screen readers. SPEC §3 fixes one example — `534emt` is
 * "five thirty-four E-M-T", and the suffix is always said. The rest of this table (how to say
 * `507`, `500`, `034`) is this app's choice, modelled on how English reads three-digit times
 * and room numbers; it is not part of the specification.
 */
object EmtSpeech {
    private val ones = arrayOf("zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine")
    private val teens = arrayOf(
        "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
    )
    private val tens = arrayOf("", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety")

    /** 534 → "five thirty-four E M T". [millidays] is 0–999. */
    fun time(millidays: Int): String {
        require(millidays in 0..999)
        val h = millidays / 100
        val rest = millidays % 100
        val tail = when {
            rest == 0 -> "hundred"
            rest < 10 -> "oh " + ones[rest]
            rest < 20 -> teens[rest - 10]
            rest % 10 == 0 -> tens[rest / 10]
            else -> tens[rest / 10] + "-" + ones[rest % 10]
        }
        return ones[h] + " " + tail + " E M T"
    }

    fun time(instant: EmtInstant): String = time(instant.millidays)

    /** "2026 at day 346, five thirty-four E M T". */
    fun stamp(instant: EmtInstant): String =
        "${instant.weekYear} at day ${instant.day}, ${time(instant.millidays)}"

    /** "2026 at day 346". */
    fun date(instant: EmtInstant): String = "${instant.weekYear} at day ${instant.day}"
}
