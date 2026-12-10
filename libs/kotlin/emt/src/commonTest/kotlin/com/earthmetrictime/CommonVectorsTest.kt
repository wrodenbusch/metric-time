package com.earthmetrictime

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

/** The text of `vectors/vectors.json` (the file itself), read the platform's own way. */
internal expect fun readVectorsFile(): String

/**
 * Every section of `vectors/vectors.json`, using only the common API, so that it runs on every
 * Kotlin target that is declared (today: JVM and JavaScript). Big integers are compared as the
 * decimal strings the file stores.
 */
class CommonVectorsTest {
    private val vectors: JsonObject by lazy { Json.parseToJsonElement(readVectorsFile()).jsonObject }

    private fun JsonObject.s(k: String) = getValue(k).jsonPrimitive.content
    private fun JsonObject.i(k: String) = getValue(k).jsonPrimitive.int
    private fun JsonObject.b(k: String) = getValue(k).jsonPrimitive.boolean
    private fun rows(k: String) = vectors.getValue(k).jsonArray.map { it.jsonObject }
    private fun strings(k: String) = vectors.getValue(k).jsonArray.map { it.jsonPrimitive.content }

    @Test
    fun fileHasExactlyTheSectionsThisSuiteCovers() {
        assertEquals(
            setOf("spec_version", "notes", "instants", "parse_ok", "parse_bad", "parse_url_ok", "time_ok", "time_bad",
                "years", "plus_years", "durations", "roundtrip", "duration_ok", "duration_bad", "duration_roundtrip", "spoken"),
            vectors.keys,
        )
    }

    @Test
    fun instants() {
        val rows = rows("instants")
        assertEquals(6576, rows.size)
        for (r in rows) {
            val ns = r.s("unix_ns")
            val t = EmtInstant.ofUnixNanosString(ns)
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
            assertEquals(t, EmtInstant.of(t.weekYear, t.day, t.nsOfDay), ns)
            assertEquals(t, EmtInstant.parse(t.formatStamp(18)), ns)
        }
    }

    @Test
    fun parsing() {
        for (r in rows("parse_ok")) assertEquals(r.s("unix_ns"), EmtInstant.parse(r.s("input")).toUnixNanosString(), r.s("input"))
        for (r in rows("parse_url_ok")) assertEquals(r.s("unix_ns"), EmtInstant.parseUrl(r.s("input")).toUnixNanosString(), r.s("input"))
        for (r in rows("time_ok")) assertEquals(r.s("ns_of_day"), EmtInstant.parseTimeOfDay(r.s("input")).toString(), r.s("input"))
        for (s in strings("parse_bad")) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtInstant.parse(s) }
        }
        for (s in strings("time_bad")) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtInstant.parseTimeOfDay(s) }
        }
        assertEquals(41, strings("parse_bad").size)
        assertEquals(17, strings("time_bad").size)
    }

    @Test
    fun yearsAndYearArithmetic() {
        val years = rows("years")
        assertEquals(863, years.size)
        for (r in years) {
            val y = r.i("week_year")
            assertEquals(r.getValue("start_unix_day").jsonPrimitive.long, EmtCalendar.yearStart(y), "$y")
            assertEquals(r.i("length"), EmtCalendar.yearLength(y), "$y")
        }
        for (r in rows("plus_years")) {
            val t = EmtInstant.of(r.i("week_year"), r.i("day"))
            val u = t.plusYears(r.i("years"))
            assertEquals(r.i("result_week_year"), u.weekYear)
            assertEquals(r.i("result_day"), u.day)
            if (r.b("clamped")) assertFailsWith<EmtRangeException> { t.plusYears(r.i("years"), YearOverflow.THROW) }
        }
    }

    @Test
    fun roundtrip() {
        val rows = rows("roundtrip")
        assertEquals(407, rows.size)
        for (r in rows) {
            val t = EmtInstant.ofUnixNanosString(r.s("unix_ns"))
            for (p in intArrayOf(12, 14, 18)) {
                assertEquals(r.s("stamp$p"), t.formatStamp(p))
                assertEquals(r.s("mjd$p"), t.formatMjd(p))
                assertEquals(r.s("parsed$p"), EmtInstant.parse(r.s("stamp$p")).toUnixNanosString(), r.s("stamp$p"))
                assertEquals(r.s("parsed$p"), EmtInstant.parse(r.s("mjd$p")).toUnixNanosString(), r.s("mjd$p"))
            }
            assertEquals(r.s("time18"), t.formatTime(18))
            assertEquals(t.nsOfDay, EmtInstant.parseTimeOfDay(r.s("time18")))
        }
    }

    @Test
    fun durations() {
        for (r in rows("durations")) {
            val ns = r.s("ns").toLong()
            assertEquals(r.s("d3"), EmtDuration.format(ns))
            assertEquals(r.s("d6"), EmtDuration.format(ns, EmtUnit.DAY, 6))
            assertEquals(r.s("md1"), EmtDuration.format(ns, EmtUnit.MILLIDAY, 1))
            assertEquals(r.s("md0"), EmtDuration.format(ns, EmtUnit.MILLIDAY, 0))
            assertEquals(r.s("ud0"), EmtDuration.format(ns, EmtUnit.MICRODAY, 0))
        }
        for (r in rows("duration_ok")) assertEquals(r.s("ns"), EmtDuration.parse(r.s("input")).toNanosString(), r.s("input"))
        for (s in strings("duration_bad")) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtDuration.parse(s) }
            assertNull(EmtDuration.parseOrNull(s))
        }
        assertEquals(20, strings("duration_bad").size)
        val forms = listOf("d18" to (EmtUnit.DAY to 18), "d14" to (EmtUnit.DAY to 14), "md15" to (EmtUnit.MILLIDAY to 15),
            "ud12" to (EmtUnit.MICRODAY to 12), "d6" to (EmtUnit.DAY to 6))
        val roundtrip = rows("duration_roundtrip")
        assertEquals(200, roundtrip.size)
        for (r in roundtrip) {
            val ns = r.s("ns").toLong()
            for ((key, form) in forms) {
                assertEquals(r.s(key), EmtDuration.format(ns, form.first, form.second), "${r.s("ns")} $key")
                assertEquals(r.s("parsed_$key"), EmtDuration.parse(r.s(key)).toNanosString(), r.s(key))
            }
        }
    }

    @Test
    fun spoken() {
        val rows = rows("spoken")
        assertEquals(1000, rows.size)
        for (r in rows) assertEquals(r.s("text"), EmtInstant.spokenTime(r.i("millidays")))
    }
}
