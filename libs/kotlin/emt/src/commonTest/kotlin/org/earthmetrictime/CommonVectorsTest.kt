package org.earthmetrictime

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.intOrNull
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
                "years", "plus_years", "durations", "roundtrip", "duration_ok", "duration_bad", "duration_roundtrip",
                "words", "words_bad", "recur_quarter", "recur_year", "next_quarterly", "spoken",
                "units", "duration_units", "duration_words", "duration_words_ok", "duration_words_bad", "moons", "moons_bad"),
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
        assertEquals(27, rows("duration_ok").size)
        assertEquals(26, strings("duration_bad").size)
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

    @Test
    fun words() {
        val rows = rows("words")
        assertEquals(377, rows.size)
        for (r in rows) {
            val y = r.i("week_year")
            val d = r.s("day").substringAfterLast(' ').toInt()
            val id = r.s("day")
            val l = EmtWords.labels(y, d)
            assertEquals(r.i("iso_week"), l.isoWeek, id)
            assertEquals(r.i("iso_weekday"), l.isoWeekday, id)
            assertEquals(r.getValue("quarter_number").jsonPrimitive.intOrNull, l.quarterNumber, id)
            assertEquals(r.getValue("week_of_quarter").jsonPrimitive.intOrNull, l.weekOfQuarter, id)
            assertEquals(r.s("weekday_name"), l.weekdayName, id)
            assertEquals(r.b("leap_week"), l.isLeapWeek, id)
            if (r.getValue("quarter_number") is JsonNull) assertEquals(true, l.isLeapWeek, id)
            // the same labels through the instant
            val t = EmtInstant.of(y, d, 12_345L)
            assertEquals(l, t.labels(), id)
            assertEquals(l.isoWeek, t.isoWeek, id)
            assertEquals(l.isoWeekday, t.isoWeekday, id)
            assertEquals(l.quarterNumber, t.quarterNumber, id)
            assertEquals(l.weekOfQuarter, t.weekOfQuarter, id)
            assertEquals(l.weekdayName, t.weekdayName, id)
            for ((key, style) in listOf("day" to WordsStyle.DAY, "quarter" to WordsStyle.QUARTER,
                "season" to WordsStyle.SEASON, "year" to WordsStyle.YEAR, "week" to WordsStyle.WEEK,
                "display" to WordsStyle.DISPLAY)) {
                val text = r.s(key)
                assertEquals(text, EmtWords.format(y, d, style), "$id $key")
                assertEquals(text, t.words(style), "$id $key")
                if (style != WordsStyle.DISPLAY) {
                    val back = EmtWords.parse(text)
                    assertEquals(y, back.weekYear, text)
                    assertEquals(d, back.day, text)
                    assertEquals(0L, back.nsOfDay, text)
                    assertEquals(back, EmtInstant.parseWords(text), text)
                }
            }
            if (r.s("season").contains(" of Fall ")) {
                assertEquals(EmtWords.parse(r.s("season")), EmtWords.parse(r.s("season").replace(" of Fall ", " of Autumn ")))
            }
        }
        val bad = strings("words_bad")
        assertEquals(17, bad.size)
        for (s in bad) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtWords.parse(s) }
            assertNull(EmtWords.parseOrNull(s), s)
        }
    }

    @Test
    fun recurrences() {
        val q = rows("recur_quarter")
        assertEquals(60, q.size)
        for (r in q) {
            assertEquals(r.i("day"), EmtCalendar.nthWeekdayOfQuarter(r.i("week_year"), r.i("quarter_number"), r.i("n"), r.i("iso_weekday")), r.toString())
        }
        val y = rows("recur_year")
        assertEquals(25, y.size)
        for (r in y) {
            assertEquals(r.i("day"), EmtCalendar.nthWeekdayOfYear(r.i("week_year"), r.i("n"), r.i("iso_weekday")), r.toString())
        }
        val next = rows("next_quarterly")
        assertEquals(60, next.size)
        for (r in next) {
            val after = EmtInstant.ofUnixNanosString(r.s("after_unix_ns"))
            assertEquals(r.s("next_unix_ns"), after.nextQuarterly(r.i("n"), r.i("iso_weekday")).toUnixNanosString(), r.toString())
        }
    }

    // ---------- draft 7 ----------

    @Test
    fun specVersion() {
        assertEquals(SPEC_VERSION, vectors.getValue("spec_version").jsonPrimitive.content)
    }

    @Test
    fun unitsOfDuration() {
        val units = rows("units")
        assertEquals(5, units.size)
        val consts = mapOf("DAY" to EmtDuration.DAY, "DECIDAY" to EmtDuration.DECIDAY, "CENTIDAY" to EmtDuration.CENTIDAY,
            "MILLIDAY" to EmtDuration.MILLIDAY, "MICRODAY" to EmtDuration.MICRODAY)
        assertEquals(units.map { it.s("name") }, EmtUnit.entries.map { it.name })
        for ((r, u) in units.zip(EmtUnit.entries)) {
            assertEquals(r.s("symbol"), u.suffix)
            assertEquals(r.s("ns"), u.nanos.toString())
            assertEquals(r.s("ns"), consts.getValue(r.s("name")).toString())
            assertEquals(u.nanos, u.duration.inWholeNanoseconds)
        }
        val rows = rows("duration_units")
        assertEquals(52, rows.size)
        for (r in rows) {
            val ns = r.s("ns").toLong()
            for ((key, form) in listOf("dd0" to (EmtUnit.DECIDAY to 0), "dd3" to (EmtUnit.DECIDAY to 3),
                "dd13" to (EmtUnit.DECIDAY to 13), "cd0" to (EmtUnit.CENTIDAY to 0), "cd2" to (EmtUnit.CENTIDAY to 2),
                "cd12" to (EmtUnit.CENTIDAY to 12))) {
                assertEquals(r.s(key), EmtDuration.format(ns, form.first, form.second), "${r.s("ns")} $key")
                assertEquals(r.s("parsed_$key"), EmtDuration.parse(r.s(key)).toNanosString(), r.s(key))
            }
        }
    }

    @Test
    fun durationsInWords() {
        val rows = rows("duration_words")
        assertEquals(50, rows.size)
        val forms = listOf("cd0" to (EmtUnit.CENTIDAY to 0), "cd2" to (EmtUnit.CENTIDAY to 2), "dd1" to (EmtUnit.DECIDAY to 1),
            "d3" to (EmtUnit.DAY to 3), "md0" to (EmtUnit.MILLIDAY to 0), "ud0" to (EmtUnit.MICRODAY to 0))
        for (r in rows) {
            val ns = r.s("ns").toLong()
            assertEquals(r.s("auto_short"), EmtDuration.words(ns), r.s("ns"))
            assertEquals(r.s("auto_formal"), EmtDuration.words(ns, style = DurationWordsStyle.FORMAL), r.s("ns"))
            for ((key, form) in forms) {
                for ((prefix, style) in listOf("short" to DurationWordsStyle.SHORT, "formal" to DurationWordsStyle.FORMAL)) {
                    val text = r.s("${prefix}_$key")
                    assertEquals(text, EmtDuration.words(ns, form.first, style, form.second), "${r.s("ns")} ${prefix}_$key")
                    // reading back gives the earliest value of the interval, as parsing the symbol form does
                    assertEquals(EmtDuration.parse(EmtDuration.format(ns, form.first, form.second)), EmtDuration.parseWords(text), text)
                }
            }
        }
        val ok = rows("duration_words_ok")
        assertEquals(19, ok.size)
        for (r in ok) assertEquals(r.s("ns"), EmtDuration.parseWords(r.s("input")).toNanosString(), r.s("input"))
        val bad = strings("duration_words_bad")
        assertEquals(24, bad.size)
        for (s in bad) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtDuration.parseWords(s) }
            assertNull(EmtDuration.parseWordsOrNull(s), s)
        }
    }

    @Test
    fun moons() {
        val rows = rows("moons")
        assertEquals(377, rows.size)
        for (r in rows) {
            val y = r.i("week_year")
            val d = r.i("day")
            val id = "$y@$d"
            val l = EmtWords.labels(y, d)
            assertEquals(r.getValue("moon").jsonPrimitive.intOrNull, l.moon, id)
            assertEquals(r.getValue("day_of_moon").jsonPrimitive.intOrNull, l.dayOfMoon, id)
            val t = EmtInstant.of(y, d, 1L)
            assertEquals(l.moon, t.moon, id)
            assertEquals(l.dayOfMoon, t.dayOfMoon, id)
            assertEquals(r.s("words"), t.words(WordsStyle.MOON), id)
            assertEquals(EmtInstant.of(y, d), EmtWords.parse(r.s("words")), id)
        }
        val bad = strings("moons_bad")
        assertEquals(14, bad.size)
        for (s in bad) {
            assertFailsWith<IllegalArgumentException>("should reject \"$s\"") { EmtWords.parse(s) }
            assertNull(EmtWords.parseOrNull(s), s)
        }
    }
}
