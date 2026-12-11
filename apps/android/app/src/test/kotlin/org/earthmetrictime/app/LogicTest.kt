package org.earthmetrictime.app

import org.earthmetrictime.EmtInstant
import org.earthmetrictime.app.data.Prefs
import org.earthmetrictime.app.data.Reminder
import org.earthmetrictime.app.logic.Conversion
import org.earthmetrictime.app.logic.DayPoint
import org.earthmetrictime.app.logic.DaySchedule
import org.earthmetrictime.app.logic.Schedule
import org.earthmetrictime.app.reminders.ReminderScheduler
import org.earthmetrictime.app.widget.EmtWidgets
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.util.Locale

/** Plain JVM tests of the app's own arithmetic (no Android). */
class LogicTest {
    private val now = EmtInstant.parse("2026@346.534") // 2026-12-10 12:48:57.6 UTC
    private val newYork = ZoneId.of("America/New_York")
    private val kolkata = ZoneId.of("Asia/Kolkata")

    @Test
    fun localToEmtAndBack() {
        val t = Conversion.localToEmt(LocalDate.of(2026, 12, 10), LocalTime.of(7, 48, 57, 600_000_000), newYork)
        assertEquals(now, t)
        assertEquals("2026-12-10 07:48:57", Conversion.localIso(now, newYork))
        assertEquals("2026-12-10 12:48:57 UTC", Conversion.utcIso(now))
        assertEquals("07:48", Conversion.localClock(now, newYork))
        assertEquals("Thursday 10 December 2026", Conversion.localDateWords(now, newYork, Locale.ENGLISH))
        assertEquals("UTC−05:00", Conversion.offsetLabel(now, newYork))
        assertEquals("UTC+05:30", Conversion.offsetLabel(now, kolkata))
        assertEquals("UTC", Conversion.offsetLabel(now, ZoneId.of("UTC")))
    }

    @Test
    fun theYearIsNeverCopied() {
        // 1 January 2027 local is week-year 2026: the converter goes through the instant.
        val t = Conversion.localToEmt(LocalDate.of(2027, 1, 1), LocalTime.NOON, ZoneId.of("UTC"))
        assertEquals("2026@368.500", t.formatStamp(3))
        assertEquals("2027-01-01 12:00:00", Conversion.localIso(t, ZoneId.of("UTC")))
    }

    @Test
    fun typedInput() {
        assertEquals(now, Conversion.parseTyped("2026@346.534", now))
        assertEquals(now, Conversion.parseTyped("  2026@346.534 ", now))
        assertEquals(now, Conversion.parseTyped("2026emt346.534", now))
        assertEquals(now, Conversion.parseTyped("2026%40346.534", now))
        assertEquals(now, Conversion.parseTyped("mjd61384.534", now))
        assertEquals(now, Conversion.parseTyped("534emt", now.plusNanos(5)))
        assertEquals("2026@346.250", Conversion.parseTyped("250 EMT", now)!!.formatStamp(3))
        for (bad in listOf("", "534", "@346.534", ".534", "2026@371", "2025@364", "someone@example.com", "2026@346,534")) {
            assertNull(bad, Conversion.parseTyped(bad, now))
        }
    }

    @Test
    fun shareTextCarriesBothAndAnOffset() {
        assertEquals(
            "2026@346.534 Earth Metric Time (534emt) = 2026-12-10 07:48 UTC−05:00",
            Conversion.shareText(now, newYork),
        )
    }

    @Test
    fun scheduleOnTheWorldwideClock() {
        val r = Schedule.readings(DaySchedule(), LocalDate.of(2026, 12, 10), newYork).associateBy { it.point }
        // 07:00 in New York in winter is 12:00 UTC: exactly half the day.
        assertEquals("500emt", EmtInstant.formatTimeOfDay(r.getValue(DayPoint.WAKE).nsOfDay))
        assertEquals("583emt", EmtInstant.formatTimeOfDay(r.getValue(DayPoint.WORK_START).nsOfDay))
        assertEquals("708emt", EmtInstant.formatTimeOfDay(r.getValue(DayPoint.LUNCH).nsOfDay))
        assertEquals("916emt", EmtInstant.formatTimeOfDay(r.getValue(DayPoint.WORK_END).nsOfDay))
        // 23:00 in New York is 04:00 UTC the next day: the schedule wraps past .000.
        assertEquals("166emt", EmtInstant.formatTimeOfDay(r.getValue(DayPoint.SLEEP).nsOfDay))
        // In summer the same wall-clock times sit an hour earlier on the worldwide clock.
        val summer = Schedule.readings(DaySchedule(), LocalDate.of(2026, 7, 1), newYork).associateBy { it.point }
        assertEquals("458emt", EmtInstant.formatTimeOfDay(summer.getValue(DayPoint.WAKE).nsOfDay))
        val edited = DaySchedule().with(DayPoint.WAKE, 6 * 60 + 30)
        assertEquals(390, edited[DayPoint.WAKE])
        assertEquals(DayPoint.SLEEP.defaultMinutes, edited[DayPoint.SLEEP])
    }

    @Test
    fun offsetChange() {
        val change = Schedule.nextOffsetChange(now, newYork)
        assertNotNull(change)
        assertEquals(LocalDate.of(2027, 3, 14), change!!.at.toLocalDate())
        assertEquals(-41, change.shiftMillidays) // clocks forward: every reading 41 millidays earlier
        assertNull(Schedule.nextOffsetChange(now, kolkata))
        assertEquals(41, Schedule.nextOffsetChange(EmtInstant.parse("2026@200"), newYork)!!.shiftMillidays)
    }

    @Test
    fun reminderOccurrence() {
        assertEquals("2026@346.600", ReminderScheduler.nextOccurrence(now, 600).formatStamp(3))
        assertEquals("2026@347.534", ReminderScheduler.nextOccurrence(now, 534).formatStamp(3))
        assertEquals("2026@347.000", ReminderScheduler.nextOccurrence(now, 0).formatStamp(3))
        assertEquals("2026@346.535", ReminderScheduler.nextOccurrence(now, 535).formatStamp(3))
        // Across the end of a long year.
        assertEquals("2027@000.100", ReminderScheduler.nextOccurrence(EmtInstant.parse("2026@370.5"), 100).formatStamp(3))
    }

    @Test
    fun reminderStorage() {
        val list = listOf(Reminder(1, 534, "Stand-up", true), Reminder(2, 0, "", false), Reminder(7, 999, "a\tb\nc", true))
        val back = Prefs.decode(Prefs.encode(list))
        assertEquals(list.dropLast(1), back.dropLast(1))
        assertEquals(Reminder(7, 999, "a b c", true), back.last())
        assertEquals(emptyList<Reminder>(), Prefs.decode(""))
        assertEquals(emptyList<Reminder>(), Prefs.decode("garbage\n1\t1000\t1\tout of range"))
    }

    @Test
    fun widgetDigits() {
        assertEquals(3, EmtWidgets.clockPrecision(exactAlarms = true))
        assertEquals(2, EmtWidgets.clockPrecision(exactAlarms = false))
        assertEquals(3, EmtWidgets.tickPrecision(hasClockWidget = true, exactAlarms = true))
        assertEquals(2, EmtWidgets.tickPrecision(hasClockWidget = true, exactAlarms = false))
        assertEquals(2, EmtWidgets.tickPrecision(hasClockWidget = false, exactAlarms = true))
    }
}
