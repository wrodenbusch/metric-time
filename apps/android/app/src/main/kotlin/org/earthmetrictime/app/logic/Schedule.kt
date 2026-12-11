package com.earthmetrictime.app.logic

import com.earthmetrictime.EmtInstant
import com.earthmetrictime.atZone
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

/** The fixed points of a person's own day, in their own wall-clock time. */
enum class DayPoint(val defaultMinutes: Int) {
    WAKE(7 * 60), WORK_START(9 * 60), LUNCH(12 * 60), WORK_END(17 * 60), SLEEP(23 * 60),
}

/** Minutes after local midnight for each point. */
data class DaySchedule(val minutes: Map<DayPoint, Int> = DayPoint.entries.associateWith { it.defaultMinutes }) {
    fun with(point: DayPoint, minutesOfDay: Int) = DaySchedule(minutes + (point to minutesOfDay.mod(1440)))
    operator fun get(point: DayPoint): Int = minutes[point] ?: point.defaultMinutes
}

/** One point of the schedule on the worldwide clock. */
data class DayReading(val point: DayPoint, val localTime: LocalTime, val nsOfDay: Long)

object Schedule {
    /**
     * Where each point of the schedule falls on the worldwide clock for the local calendar [date]
     * in [zone]. The answer depends on the zone's UTC offset on that date, which is the whole
     * point of the screen: the clock is the same everywhere, each person's day sits at a
     * different place on it.
     */
    fun readings(schedule: DaySchedule, date: LocalDate, zone: ZoneId): List<DayReading> =
        DayPoint.entries.map { p ->
            val time = LocalTime.of(schedule[p] / 60, schedule[p] % 60)
            val t = Conversion.localToEmt(date, time, zone)
            DayReading(p, time, t.nsOfDay)
        }

    /** A coming change of the zone's UTC offset (daylight saving), if the zone has one. */
    data class OffsetChange(val at: ZonedDateTime, val shiftMillidays: Int)

    /**
     * The next offset change after [now]. [OffsetChange.shiftMillidays] is how far every reading
     * of the schedule moves: clocks going forward an hour move a 07:00 wake-up 41 millidays earlier
     * on the worldwide clock (an hour is 41.67 millidays; the figure is truncated).
     */
    fun nextOffsetChange(now: EmtInstant, zone: ZoneId): OffsetChange? {
        val transition = zone.rules.nextTransition(now.atZone(zone).toInstant()) ?: return null
        val deltaSeconds = transition.offsetAfter.totalSeconds - transition.offsetBefore.totalSeconds
        return OffsetChange(transition.instant.atZone(zone), -deltaSeconds * 1000 / 86_400)
    }
}
