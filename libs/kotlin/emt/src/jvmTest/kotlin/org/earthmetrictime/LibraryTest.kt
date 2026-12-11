package org.earthmetrictime

import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.seconds

class LibraryTest {
    private val t = EmtInstant.parse("2026@346.534")

    @Test
    fun readmeExample() {
        val i = Instant.parse("2026-12-10T12:48:57.6Z").toEmtInstant()
        assertEquals("2026@346.53400", i.formatStamp())
        assertEquals("534emt", i.formatTime())
        assertEquals(".534", i.formatClock())
        assertEquals(3, i.weekday) // Thursday
        assertEquals(49, i.week)
        assertEquals(3, i.quarter)
        assertEquals(534, i.millidays)
        assertEquals(i, t)
    }

    @Test
    fun weekYearIsNotTheGregorianYear() {
        val newYear = ZonedDateTime.of(2027, 1, 1, 0, 0, 0, 0, ZoneId.of("UTC")).toEmtInstant()
        assertEquals("2026@368", newYear.formatDate())
        assertEquals(2026, newYear.weekYear)
        assertEquals(2027, newYear.atZone(ZoneId.of("UTC")).year)
    }

    @Test
    fun javaTimeRoundTrip() {
        for (s in listOf("1969-12-31T23:59:59.999999999Z", "1970-01-01T00:00:00Z", "2026-12-10T12:48:57.6Z",
            "0001-01-01T00:00:00Z", "-4000-06-01T01:02:03.000000004Z", "9999-12-31T23:59:59.999999999Z")) {
            val i = Instant.parse(s)
            assertEquals(i, i.toEmtInstant().toJavaInstant(), s)
            assertEquals(i.toEpochMilli(), i.toEmtInstant().toEpochMillis(), s)
            assertEquals(i.toEmtInstant().truncatedToMillis(), EmtInstant.ofEpochMillis(i.toEpochMilli()), s)
        }
        val zoned = ZonedDateTime.of(2026, 12, 10, 6, 48, 57, 600_000_000, ZoneId.of("America/Chicago"))
        assertEquals(t, zoned.toEmtInstant())
        assertEquals(zoned, t.atZone(ZoneId.of("America/Chicago")))
        assertEquals(t, zoned.toOffsetDateTime().toEmtInstant())
        assertEquals(t, java.time.Clock.fixed(zoned.toInstant(), ZoneId.of("UTC")).emtInstant())
    }

    private fun EmtInstant.truncatedToMillis() = withNsOfDay(nsOfDay / 1_000_000 * 1_000_000)

    @Test
    fun kotlinTimeRoundTrip() {
        val k = kotlin.time.Instant.parse("2026-12-10T12:48:57.6Z")
        assertEquals(t, k.toEmtInstant())
        assertEquals(k, t.toKotlinInstant())
    }

    @Test
    fun arithmetic() {
        assertEquals("2026@347.534", t.plusDays(1).formatStamp(3))
        assertEquals("2026@353.534", t.plusWeeks(1).formatStamp(3))
        assertEquals("2026@345.534", t.plusDays(-1).formatStamp(3))
        assertEquals("2026@346.535", t.plusMillidays(1).formatStamp(3))
        assertEquals("2026@347.034", t.plusMillidays(500).formatStamp(3))
        assertEquals("2026@345.534", t.plusMillidays(-1000).formatStamp(3))
        assertEquals("2026@346.533", t.plusNanos(-1).formatStamp(3))
        assertEquals(t.plusDays(2), t + 2.days)
        assertEquals(t.plusNanos(-86_400_000_000L), t - 86.4.seconds)
        assertEquals(t.plusNanos(5), t + java.time.Duration.ofNanos(5))
        assertEquals(java.time.Duration.ofDays(7), t.durationUntil(t.plusWeeks(1)))
        assertEquals(java.time.Duration.ofNanos(-1), t.durationUntil(t.plusNanos(-1)))
        assertEquals(NS_PER_DAY, t.nanosUntil(t.plusDays(1)))
        assertEquals(-1L, t.nanosUntil(t.plusNanos(-1)))
        assertEquals(-NS_PER_DAY + 1, t.plusNanos(1).nanosUntil(t.plusDays(-1).plusNanos(2)))
        assertEquals(7L, t.daysUntil(t.plusWeeks(1)))
        assertEquals("2026@346.000", t.atStartOfDay().formatStamp(3))
        // Year boundary: the last day of a long year is followed by day 0 of the next week-year.
        assertEquals("2027@000", EmtInstant.parse("2026@370").plusDays(1).formatDate())
        assertEquals("2025@363", EmtInstant.parse("2026@000").plusDays(-1).formatDate())
    }

    @Test
    fun readingChange() {
        assertEquals(EmtInstant.parse("2026@346.535"), t.nextReadingChange(3))
        assertEquals(EmtInstant.parse("2026@346.535"), t.plusNanos(86_399_999_999L).nextReadingChange(3))
        assertEquals(EmtInstant.parse("2026@346.6"), t.nextReadingChange(1))
        assertEquals(EmtInstant.parse("2026@347"), t.nextReadingChange(0))
        assertEquals(EmtInstant.parse("2026@347"), EmtInstant.parse("2026@346.9995").nextReadingChange(3))
    }

    @Test
    fun durations() {
        assertEquals("0.062d", 5400.seconds.toEmtString())
        assertEquals("62.5md", 5400.seconds.toEmtString(EmtUnit.MILLIDAY, 1))
        assertEquals("62.5md", java.time.Duration.ofMinutes(90).toEmtString(EmtUnit.MILLIDAY, 1))
        assertEquals("-106751.991d", EmtDuration.format(Long.MIN_VALUE))
        assertEquals("106751.991d", EmtDuration.format(Long.MAX_VALUE))
    }

    @Test
    fun durationPrecisionUpTo18DigitsInEveryUnit() {
        // The spec allows 18 fraction digits in every unit (regression: md stopped at 15, ud at 12).
        assertEquals("0.0000000000115740md", EmtDuration.format(1, EmtUnit.MILLIDAY, 16))
        assertEquals("0.000000011574074074ud", EmtDuration.format(1, EmtUnit.MICRODAY, 18))
        assertEquals("-0.000000000011574074md", EmtDuration.format(-1, EmtUnit.MILLIDAY, 18))
        assertEquals("106751991167.300645914351851851ud", EmtDuration.format(Long.MAX_VALUE, EmtUnit.MICRODAY, 18))
        assertEquals("0.0000000000115740md", EmtSpan.ofNanos(1).format(EmtUnit.MILLIDAY, 16))
        assertFailsWith<EmtRangeException> { EmtDuration.format(1, EmtUnit.MILLIDAY, 19) }
        assertFailsWith<EmtRangeException> { EmtDuration.format(1, EmtUnit.DAY, 19) }
    }

    @Test
    fun epochMillisThrowsBeyond64Bits() {
        // Regression: this wrapped silently to -9223372036794351616.
        assertFailsWith<EmtRangeException> { EmtInstant.ofUnixDay(106751991168L).toEpochMillis() }
        assertFailsWith<EmtRangeException> { EmtInstant.ofUnixDay(-106751991169L).toEpochMillis() }
        assertEquals(Long.MAX_VALUE, EmtInstant.ofEpochMillis(Long.MAX_VALUE).toEpochMillis())
        assertEquals(Long.MIN_VALUE, EmtInstant.ofEpochMillis(Long.MIN_VALUE).toEpochMillis())
        assertEquals(-1L, EmtInstant.ofUnixNanos(-1).toEpochMillis())
    }

    @Test
    fun spanToNanosReachesLongMinValue() {
        // Regression: a negative span of magnitude 2^63 is Long.MIN_VALUE, not null.
        assertEquals(Long.MIN_VALUE, EmtDuration.parse("-106751.99116730064592592d").toNanosOrNull())
        assertEquals(Long.MIN_VALUE, EmtDuration.parse("-106751.99116730064592592d").toNanos())
        assertEquals(Long.MIN_VALUE, EmtSpan.ofNanos(Long.MIN_VALUE).toNanosOrNull())
        assertEquals(Long.MAX_VALUE, EmtSpan.ofNanos(Long.MAX_VALUE).toNanosOrNull())
        assertEquals(Long.MIN_VALUE + 1, EmtSpan.ofNanos(Long.MIN_VALUE + 1).toNanosOrNull())
        assertNull(EmtDuration.parse("106751.99116730064592592d").toNanosOrNull())
        assertNull(EmtSpan.of(true, 106751L, 86_400_000_000_000L - 1).toNanosOrNull())
        assertNull(EmtSpan.of(true, 106752L, 0L).toNanosOrNull())
    }

    @Test
    fun limitsAndErrors() {
        assertFailsWith<EmtRangeException> { t.formatTime(2) }
        assertFailsWith<EmtRangeException> { t.formatClock(0) }
        assertFailsWith<EmtRangeException> { t.formatStamp(19) }
        assertFailsWith<EmtRangeException> { EmtInstant.of(2025, 364) }
        assertFailsWith<EmtRangeException> { EmtInstant.ofUnixDay(0, NS_PER_DAY) }
        assertNull(EmtInstant.parseOrNull("12345678901@000"))
        assertEquals(Long.MAX_VALUE, EmtInstant.ofUnixNanos(Long.MAX_VALUE).toUnixNanos())
        assertEquals(Long.MIN_VALUE, EmtInstant.ofUnixNanos(Long.MIN_VALUE).toUnixNanos())
        assertNull(EmtInstant.ofUnixNanos(Long.MAX_VALUE).plusNanos(1).toUnixNanosOrNull())
        assertNull(EmtInstant.ofUnixNanos(Long.MIN_VALUE).plusNanos(-1).toUnixNanosOrNull())
        assertEquals("9223372036854775808", EmtInstant.ofUnixNanos(Long.MAX_VALUE).plusNanos(1).toUnixNanosString())
        assertEquals("-1", EmtInstant.ofUnixNanosString("-1").toUnixNanosString())
        assertEquals("1970@002.99999999999998", EmtInstant.ofUnixNanosString("-1").toString())
    }

    // ---------- regressions for the 2026-12-10 pre-release review ----------

    /** Review S1: toNanosString multiplied days * 86 400 in a Long and wrapped to the wrong sign. */
    @Test
    fun spanToNanosStringIsExactForFifteenDayDigits() {
        assertEquals("86399999999999913600000000000", EmtDuration.parse("999999999999999d").toNanosString())
        assertEquals("17280000000000000000000000000", EmtDuration.parse("200000000000000d").toNanosString())
        assertEquals("-86399999999999913600000000000", EmtDuration.parse("-999999999999999d").toNanosString())
        assertEquals("0", EmtDuration.parse("0d").toNanosString())
        assertEquals("1", EmtSpan.ofNanos(1).toNanosString())
        assertEquals("86400000000001", EmtSpan.of(false, 1, 1).toNanosString())
        assertEquals("-9223372036854775808", EmtSpan.ofNanos(Long.MIN_VALUE).toNanosString())
        // agrees with exact arithmetic everywhere along the range
        var d = 1L
        while (d < 1_000_000_000_000_000L) {
            val span = EmtSpan.of(false, d, 123_456_789_012L)
            val expect = java.math.BigInteger.valueOf(d).multiply(java.math.BigInteger.valueOf(NS_PER_DAY)) +
                java.math.BigInteger.valueOf(123_456_789_012L)
            assertEquals(expect.toString(), span.toNanosString(), "$d")
            d = d * 7 + 3
        }
    }

    /** Review S2: toDuration returned Duration.INFINITE for very large spans. */
    @Test
    fun spanToDurationThrowsInsteadOfInfinity() {
        assertFailsWith<EmtRangeException> { EmtDuration.parse("999999999999999d").toDuration() }
        assertFailsWith<EmtRangeException> { EmtDuration.parse("-999999999999999d").toDuration() }
        assertEquals(1.days, EmtDuration.parse("1d").toDuration())
    }

    /** Review S3: the instant range reached week-year 1 000 022 504, whose stamps do not parse. */
    @Test
    fun everyAcceptedInstantFormatsAsAParseableStamp() {
        val last = EmtInstant.of(EmtCalendar.MAX_WEEK_YEAR, EmtCalendar.yearLength(EmtCalendar.MAX_WEEK_YEAR) - 1, NS_PER_DAY - 1)
        val first = EmtInstant.of(-EmtCalendar.MAX_WEEK_YEAR, 0)
        assertEquals(last, EmtInstant.parse(last.formatStamp(14)))
        assertEquals(first, EmtInstant.parse(first.formatStamp(14)))
        assertEquals(last, EmtInstant.parse(last.toString()))
        assertFailsWith<EmtRangeException> { last.plusNanos(1) }
        assertFailsWith<EmtRangeException> { first.plusNanos(-1) }
        assertFailsWith<EmtRangeException> { EmtInstant.ofUnixDay(365_250_000_000L) }
        // java.time.Instant.MAX is in week-year 1 000 000 000, beyond what a stamp can carry
        assertFailsWith<EmtRangeException> { Instant.MAX.toEmtInstant() }
        assertFailsWith<EmtRangeException> { Instant.MIN.toEmtInstant() }
    }

    /** Review S4: toKotlinInstant clamped silently; now every EMT instant converts exactly. */
    @Test
    fun kotlinInstantConversionIsExactAtTheEnds() {
        val last = EmtInstant.of(EmtCalendar.MAX_WEEK_YEAR, EmtCalendar.yearLength(EmtCalendar.MAX_WEEK_YEAR) - 1, NS_PER_DAY - 1)
        val first = EmtInstant.of(-EmtCalendar.MAX_WEEK_YEAR, 0)
        assertEquals(last, last.toKotlinInstant().toEmtInstant())
        assertEquals(first, first.toKotlinInstant().toEmtInstant())
        assertEquals(last, last.toJavaInstant().toEmtInstant())
    }

    /** Review S5: toString used 9 digits, which do not resolve a nanosecond. */
    @Test
    fun toStringIsLossless() {
        val i = EmtInstant.ofUnixNanos(1_765_000_000_123_456_789)
        assertEquals(i, EmtInstant.parse(i.toString()))
        assertEquals(14, i.toString().substringAfter('.').length)
    }

    /** Review S7: java.time.Duration beyond 292 years threw ArithmeticException. */
    @Test
    fun javaDurationOfAnySizeFormats() {
        assertEquals("200000.000d", java.time.Duration.ofDays(200_000).toEmtString())
        assertEquals("-200000.000d", java.time.Duration.ofDays(-200_000).toEmtString())
        assertEquals("-0.500d", java.time.Duration.ofHours(-12).toEmtString())
        assertEquals("-0.000000011574d", java.time.Duration.ofNanos(-1_000_000).toEmtString(EmtUnit.DAY, 12))
        assertEquals(java.time.Duration.ofSeconds(Long.MIN_VALUE).toEmtSpan().toNanosString(),
            java.math.BigInteger.valueOf(Long.MIN_VALUE).multiply(java.math.BigInteger.valueOf(1_000_000_000L)).toString())
        assertEquals(java.time.Duration.ofSeconds(Long.MAX_VALUE, 999_999_999).toEmtSpan().toNanosString(),
            java.math.BigInteger.valueOf(Long.MAX_VALUE).multiply(java.math.BigInteger.valueOf(1_000_000_000L))
                .add(java.math.BigInteger.valueOf(999_999_999L)).toString())
        for (ns in longArrayOf(0, 1, -1, 86_399_999_999_999, -86_400_000_000_001, Long.MAX_VALUE, Long.MIN_VALUE)) {
            assertEquals(EmtDuration.format(ns, EmtUnit.DAY, 14), java.time.Duration.ofNanos(ns).toEmtString(EmtUnit.DAY, 14), "$ns")
        }
    }

    /** Nit 3: b - a is a Duration. */
    @Test
    fun instantMinusInstant() {
        val a = EmtInstant.parse("2026@346.534")
        assertEquals(7.days, a.plusDays(7) - a)
        assertEquals(-(7.days), a - a.plusDays(7))
        assertEquals(a.nanosUntil(a.plusMillidays(1)), (a.plusMillidays(1) - a).inWholeNanoseconds)
    }

    // ---------- SPEC §3a ----------

    @Test
    fun displayLabelsAreOneBased() {
        assertEquals(50, t.isoWeek)
        assertEquals(4, t.isoWeekday)
        assertEquals(4, t.quarterNumber)
        assertEquals(11, t.weekOfQuarter)
        assertEquals("Thursday", t.weekdayName)
        assertEquals("Thursday · week 50 · Q4", t.words(WordsStyle.DISPLAY))
        assertEquals("the 11th Thursday of Q4 2026", t.words())
        assertEquals("the 1st Thursday of Spring 2026", EmtInstant.of(2026, 94).words(WordsStyle.SEASON))
        val leap = EmtInstant.parse("2026@367")
        assertNull(leap.quarterNumber)
        assertNull(leap.weekOfQuarter)
        assertEquals("leap Thursday 2026", leap.words())
        assertEquals("Thursday · leap week", leap.words(WordsStyle.DISPLAY))
        assertEquals(listOf("1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "53rd", "111th"),
            listOf(1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 53, 111).map(EmtWords::ordinal))
    }

    @Test
    fun recurrenceArgumentsAreChecked() {
        assertEquals(listOf(14, 105, 196, 287), (1..4).map { EmtCalendar.nthWeekdayOfQuarter(2026, it, 3, 1) })
        assertEquals(EmtCalendar.nthWeekdayOfQuarter(2026, 4, 13, 5), EmtCalendar.nthWeekdayOfQuarter(2026, 4, -1, 5))
        assertFailsWith<EmtRangeException> { EmtCalendar.nthWeekdayOfQuarter(2026, 0, 1, 1) }
        assertFailsWith<EmtRangeException> { EmtCalendar.nthWeekdayOfQuarter(2026, 1, 0, 1) }
        assertFailsWith<EmtRangeException> { EmtCalendar.nthWeekdayOfQuarter(2026, 1, 14, 1) }
        assertFailsWith<EmtRangeException> { EmtCalendar.nthWeekdayOfQuarter(2026, 1, 1, 8) }
        assertEquals(366, EmtCalendar.nthWeekdayOfYear(2026, 53, 3))
        assertFailsWith<EmtRangeException> { EmtCalendar.nthWeekdayOfYear(2025, 53, 1) }
        assertFailsWith<EmtRangeException> { EmtCalendar.nthWeekdayOfYear(2025, -53, 1) }
        // strictly after: from the start of an occurrence, the next one is a quarter later
        val first = EmtInstant.of(2026, 14)
        assertEquals(EmtInstant.of(2026, 105), first.nextQuarterly(3, 1))
        assertEquals(first, first.minus(1.seconds).nextQuarterly(3, 1))
        // across the year end, including a leap week
        assertEquals(EmtInstant.of(2027, 14), EmtInstant.of(2026, 300).nextQuarterly(3, 1))
        assertFailsWith<EmtRangeException> { first.nextQuarterly(0, 1) }
    }

    /** SPEC §4.1: a stamp must not be taken for an e-mail address, URL, host or mention by our own code. */
    @Test
    fun stampsAreNotEmailAddresses() {
        for (s in listOf("2026@346.534", "2026@046.534", "2026@100.5")) {
            // The library offers exactly one classifier for these strings: the strict EMT parser.
            assertEquals(s, EmtInstant.parse(s).formatStamp(s.substringAfter('.').length))
            // And the URL helper never yields something with an authority-forming '@'.
            assertFalse(EmtInstant.parse(s).formatUrl().contains('@'))
            assertFalse(EmtInstant.parse(s).formatRestricted().contains('@'))
        }
    }

    // ---------- draft 7 (SPEC §3b, moons) ----------

    @Test
    fun durationUnitsAndWords() {
        assertEquals(864_000_000_000L, EmtDuration.CENTIDAY)
        assertEquals(EmtDuration.CENTIDAY, EmtUnit.CENTIDAY.nanos)
        val halfHour = 30 * 60 * 1_000_000_000L
        assertEquals("2.08cd", EmtDuration.format(halfHour, EmtUnit.CENTIDAY, 2))
        assertEquals("2 centi", EmtDuration.words(halfHour))
        assertEquals("2 centidays", EmtDuration.words(halfHour, style = DurationWordsStyle.FORMAL))
        assertEquals("1 deci", EmtDuration.words(3 * 3_600_000_000_000L))
        assertEquals("1 day", EmtDuration.words(36 * 3_600_000_000_000L))
        assertEquals("1.5 days", EmtDuration.words(36 * 3_600_000_000_000L, EmtUnit.DAY, precision = 1))
        assertEquals("1.0 days", EmtDuration.words(NS_PER_DAY, EmtUnit.DAY, precision = 1))
        assertEquals("-1 deciday", EmtDuration.words(-EmtDuration.DECIDAY, style = DurationWordsStyle.FORMAL))
        assertEquals(EmtSpan.ofNanos(2 * EmtDuration.CENTIDAY), EmtDuration.parse("2cd"))
        assertEquals(EmtSpan.ofNanos(2 * EmtDuration.CENTIDAY), EmtDuration.parseWords("2 centi"))
        // spans beyond 64 bits are written in words too
        assertEquals("999999999999999 days", EmtDuration.parse("999999999999999d").words())
    }

    @Test
    fun moonLabels() {
        assertEquals(13, t.moon)
        assertEquals(11, t.dayOfMoon)
        assertEquals("moon 13, day 11, 2026", t.words(WordsStyle.MOON))
        assertEquals("moon 4, day 11, 2026", EmtInstant.parse("2026@094").words(WordsStyle.MOON))
        assertEquals("leap Thursday 2026", EmtInstant.parse("2026@367").words(WordsStyle.MOON))
        assertNull(EmtInstant.parse("2026@367").moon)
        assertEquals(EmtInstant.parse("2026@346"), EmtWords.parse("moon 13, day 11, 2026"))
    }
}
