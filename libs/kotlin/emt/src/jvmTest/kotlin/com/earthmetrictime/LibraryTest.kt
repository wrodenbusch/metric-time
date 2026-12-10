package com.earthmetrictime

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
        assertEquals("1970@002.999999999", EmtInstant.ofUnixNanosString("-1").toString())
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
}
