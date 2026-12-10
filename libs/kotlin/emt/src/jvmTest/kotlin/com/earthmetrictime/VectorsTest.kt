package com.earthmetrictime

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import java.io.File
import java.math.BigDecimal
import java.math.BigInteger
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Runs the whole of `vectors/vectors.json` (the file itself, not a copy) against the library. */
class VectorsTest {
    private val vectors: JsonObject = Json.parseToJsonElement(
        File(System.getProperty("emt.vectors") ?: error("emt.vectors not set")).readText()
    ).jsonObject

    private fun JsonObject.s(k: String) = getValue(k).jsonPrimitive.content
    private fun JsonObject.i(k: String) = getValue(k).jsonPrimitive.int
    private fun JsonObject.b(k: String) = getValue(k).jsonPrimitive.boolean
    private fun rows(k: String) = vectors.getValue(k).jsonArray.map { it.jsonObject }
    private fun strings(k: String) = vectors.getValue(k).jsonArray.map { it.jsonPrimitive.content }

    private val nsPerDay = BigInteger.valueOf(NS_PER_DAY)

    private fun bigNs(t: EmtInstant): BigInteger =
        BigInteger.valueOf(t.unixDay).multiply(nsPerDay).add(BigInteger.valueOf(t.nsOfDay))

    @Test
    fun instants() {
        val rows = rows("instants")
        assertEquals(6576, rows.size)
        var in64 = 0
        for (r in rows) {
            val ns = r.s("unix_ns")
            val t = EmtInstant.ofUnixNanosString(ns)
            assertEquals(BigInteger(ns), bigNs(t), ns)
            assertEquals(ns, t.toUnixNanosString(), ns)
            assertEquals(r.i("week_year"), t.weekYear, ns)
            assertEquals(r.i("day"), t.day, ns)
            assertEquals(r.s("ns_of_day"), t.nsOfDay.toString(), ns)
            assertEquals(r.i("weekday"), t.weekday, ns)
            assertEquals(r.i("week"), t.week, ns)
            assertEquals(r.i("quarter"), t.quarter, ns)
            assertEquals(r.b("leap_week"), t.isLeapWeek, ns)
            assertEquals(r.b("long_year"), t.isLongYear, ns)
            assertEquals(r.getValue("mjd_day").jsonPrimitive.long, t.mjdDay, ns)
            assertEquals(r.s("date"), t.formatDate(), ns)
            assertEquals(r.s("date"), t.formatStamp(0), ns)
            assertEquals(r.s("stamp3"), t.formatStamp(3), ns)
            assertEquals(r.s("stamp5"), t.formatStamp(), ns)
            assertEquals(r.s("stamp9"), t.formatStamp(9), ns)
            assertEquals(r.s("restricted3"), t.formatRestricted(3), ns)
            assertEquals(r.s("url3"), t.formatUrl(3), ns)
            assertEquals(r.s("short3"), t.formatShort(), ns)
            assertEquals(r.s("time3"), t.formatTime(), ns)
            assertEquals(r.s("time5"), t.formatTime(5), ns)
            assertEquals(r.s("clock3"), t.formatClock(), ns)
            assertEquals(r.s("clock5"), t.formatClock(5), ns)
            assertEquals(r.s("mjd0"), t.formatMjd(0), ns)
            assertEquals(r.s("mjd3"), t.formatMjd(3), ns)
            assertEquals(r.s("mjd5"), t.formatMjd(), ns)

            // Fields back to the instant, and the 64-bit view where it exists.
            assertEquals(t, EmtInstant.of(t.weekYear, t.day, t.nsOfDay), ns)
            val big = BigInteger(ns)
            if (big.bitLength() < 64) {
                in64++
                assertEquals(big.longValueExact(), t.toUnixNanos(), ns)
                assertEquals(t, EmtInstant.ofUnixNanos(big.longValueExact()), ns)
            } else {
                assertNull(t.toUnixNanosOrNull(), ns)
            }

            // SPEC §3: parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, for every written form.
            // That holds exactly up to 11 digits, where 10^-p day is a whole number of nanoseconds.
            // Beyond that the interval is narrower than the nanosecond a parsed value is floored
            // to, so the bound that can hold is one nanosecond looser.
            for (p in intArrayOf(0, 1, 3, 5, 9, 11, 12, 18)) {
                val width = nsPerDay.toBigDecimal().movePointLeft(p) + (if (p > 11) BigDecimal.ONE else BigDecimal.ZERO)
                for (text in listOf(t.formatStamp(p), t.formatRestricted(p), t.formatMjd(p))) {
                    val back = EmtInstant.parse(text)
                    assertTrue(back <= t, "$text > $ns")
                    assertTrue(bigNs(t).subtract(bigNs(back)).toBigDecimal() < width, "$text too early for $ns")
                }
                assertEquals(EmtInstant.parse(t.formatStamp(p)), t.truncatedTo(p), ns)
                assertEquals(t.truncatedTo(p), EmtInstant.parseUrl(t.formatUrl(p)), ns)
                // The next reading change is the first nanosecond that formats differently.
                val next = t.nextReadingChange(p)
                assertTrue(next > t)
                assertTrue(next.formatStamp(p) != t.formatStamp(p), "$ns p=$p")
                assertEquals(t.formatStamp(p), next.plusNanos(-1).formatStamp(p), "$ns p=$p")
            }
        }
        println("vectors: instants ${rows.size} rows passed ($in64 of them also checked through 64-bit unix nanoseconds)")
    }

    @Test
    fun parseOk() {
        val rows = rows("parse_ok")
        for (r in rows) {
            assertEquals(r.s("unix_ns"), EmtInstant.parse(r.s("input")).toUnixNanosString(), r.s("input"))
        }
        println("vectors: parse_ok ${rows.size} passed")
    }

    @Test
    fun parseBad() {
        val bad = strings("parse_bad")
        for (s in bad) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtInstant.parse(s) }
            assertNull(EmtInstant.parseOrNull(s))
        }
        println("vectors: parse_bad ${bad.size} rejected")
    }

    @Test
    fun parseUrlOk() {
        val rows = rows("parse_url_ok")
        for (r in rows) {
            assertEquals(r.s("unix_ns"), EmtInstant.parseUrl(r.s("input")).toUnixNanosString(), r.s("input"))
        }
        println("vectors: parse_url_ok ${rows.size} passed")
    }

    @Test
    fun timeOk() {
        val rows = rows("time_ok")
        for (r in rows) {
            assertEquals(r.s("ns_of_day"), EmtInstant.parseTimeOfDay(r.s("input")).toString(), r.s("input"))
        }
        println("vectors: time_ok ${rows.size} passed")
    }

    @Test
    fun timeBad() {
        val bad = strings("time_bad")
        for (s in bad) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtInstant.parseTimeOfDay(s) }
            assertNull(EmtInstant.parseTimeOfDayOrNull(s))
        }
        println("vectors: time_bad ${bad.size} rejected")
    }

    @Test
    fun years() {
        val rows = rows("years")
        for (r in rows) {
            val y = r.i("week_year")
            assertEquals(r.getValue("start_unix_day").jsonPrimitive.long, EmtCalendar.yearStart(y), "$y")
            assertEquals(r.i("length"), EmtCalendar.yearLength(y), "$y")
            assertEquals(r.i("length") == 371, EmtCalendar.isLongYear(y), "$y")
            assertEquals(y, EmtInstant.of(y, 0).weekYear)
            assertEquals(0, EmtInstant.of(y, 0).day)
            assertEquals(r.i("length") - 1, EmtInstant.of(y, r.i("length") - 1).day)
            assertFailsWith<EmtRangeException> { EmtInstant.of(y, r.i("length")) }
        }
        println("vectors: years ${rows.size} passed")
    }

    @Test
    fun plusYears() {
        val rows = rows("plus_years")
        for (r in rows) {
            val t = EmtInstant.of(r.i("week_year"), r.i("day"), 12_345L)
            val u = t.plusYears(r.i("years"))
            assertEquals(r.i("result_week_year"), u.weekYear)
            assertEquals(r.i("result_day"), u.day)
            assertEquals(12_345L, u.nsOfDay)
            if (r.b("clamped")) {
                assertFailsWith<EmtRangeException> { t.plusYears(r.i("years"), YearOverflow.THROW) }
            } else {
                assertEquals(u, t.plusYears(r.i("years"), YearOverflow.THROW))
            }
        }
        println("vectors: plus_years ${rows.size} passed")
    }

    @Test
    fun durations() {
        val rows = rows("durations")
        for (r in rows) {
            val ns = r.s("ns").toLong()
            assertEquals(r.s("d3"), EmtDuration.format(ns), r.s("ns"))
            assertEquals(r.s("d6"), EmtDuration.format(ns, EmtUnit.DAY, 6), r.s("ns"))
            assertEquals(r.s("md1"), EmtDuration.format(ns, EmtUnit.MILLIDAY, 1), r.s("ns"))
            assertEquals(r.s("md0"), EmtDuration.format(ns, EmtUnit.MILLIDAY, 0), r.s("ns"))
            assertEquals(r.s("ud0"), EmtDuration.format(ns, EmtUnit.MICRODAY, 0), r.s("ns"))
        }
        println("vectors: durations ${rows.size} passed")
    }
}
