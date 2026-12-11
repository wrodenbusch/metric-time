package org.earthmetrictime.face

import org.earthmetrictime.EmtInstant

/**
 * Spoken English for screen readers, as SPEC §3 defines it: the first digit as a word, then the
 * last two digits as a number, then the letters — `534emt` is "five thirty-four E M T", `500`
 * "five hundred", `505` "five oh five", `041` "zero forty-one". The wording comes from the
 * library, which is tested against all 1 000 `spoken` vectors.
 */
object EmtSpeech {
    /** 534 → "five thirty-four E M T". [millidays] is 0–999. */
    fun time(millidays: Int): String = EmtInstant.spokenTime(millidays)

    fun time(instant: EmtInstant): String = time(instant.millidays)

    /** "2026 at day 346, five thirty-four E M T". */
    fun stamp(instant: EmtInstant): String =
        "${instant.weekYear} at day ${instant.day}, ${time(instant.millidays)}"

    /** "2026 at day 346". */
    fun date(instant: EmtInstant): String = "${instant.weekYear} at day ${instant.day}"
}
