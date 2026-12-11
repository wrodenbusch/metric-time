package org.earthmetrictime.face

import org.earthmetrictime.EmtInstant
import org.junit.Assert.assertEquals
import org.junit.Test

class EmtSpeechTest {
    @Test
    fun specExample() {
        assertEquals("five thirty-four E M T", EmtSpeech.time(534))
        assertEquals("five thirty-four E M T", EmtSpeech.time(EmtInstant.parse("2026@346.534")))
    }

    @Test
    fun otherShapes() {
        assertEquals("zero hundred E M T", EmtSpeech.time(0))
        assertEquals("zero oh five E M T", EmtSpeech.time(5))
        assertEquals("zero thirty-four E M T", EmtSpeech.time(34))
        assertEquals("five hundred E M T", EmtSpeech.time(500))
        assertEquals("five oh seven E M T", EmtSpeech.time(507))
        assertEquals("five twelve E M T", EmtSpeech.time(512))
        assertEquals("six twenty E M T", EmtSpeech.time(620))
        assertEquals("nine ninety-nine E M T", EmtSpeech.time(999))
    }

    /** What the apps speak must match the `spoken` section of the shared vectors, all 1 000 rows. */
    @Test
    fun matchesTheSpokenVectors() {
        val json = java.io.File("../../../vectors/vectors.json").readText()
        val section = json.substring(json.indexOf("\"spoken\""))
        val rows = Regex("\\{\\s*\"millidays\":\\s*(\\d+),\\s*\"text\":\\s*\"([^\"]+)\"\\s*}").findAll(section).toList()
        assertEquals(1000, rows.size)
        for (m in rows) assertEquals(m.groupValues[2], EmtSpeech.time(m.groupValues[1].toInt()))
    }

    @Test
    fun stamp() {
        assertEquals("2026 at day 346, five thirty-four E M T", EmtSpeech.stamp(EmtInstant.parse("2026@346.534")))
    }

    @Test
    fun ticks() {
        val t = EmtInstant.parse("2026@346.534")
        assertEquals(86_400L, EmtTicks.millisUntilNextChange(t, 3))
        assertEquals(1L, EmtTicks.millisUntilNextChange(t.plusNanos(86_399_999_999L), 3))
        assertEquals(864L, EmtTicks.millisUntilNextChange(t, 5))
        // 6 digits change every 86.4 ms: the next change falls between whole milliseconds and is rounded up.
        assertEquals(87L, EmtTicks.millisUntilNextChange(t, 6))
        val next = EmtTicks.nextChangeEpochMillis(t.plusNanos(1), 3)
        assertEquals(".535", EmtInstant.ofEpochMillis(next).formatClock())
        assertEquals(".534", EmtInstant.ofEpochMillis(next - 1).formatClock())
    }
}
