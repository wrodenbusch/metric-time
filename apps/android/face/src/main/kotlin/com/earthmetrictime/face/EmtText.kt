package com.earthmetrictime.face

import android.content.Context
import com.earthmetrictime.EmtInstant

/** The words that go with a reading. */
object EmtText {
    fun weekday(context: Context, weekday: Int): String =
        context.resources.getStringArray(R.array.emt_weekdays)[weekday]

    fun weekdayShort(context: Context, weekday: Int): String =
        context.resources.getStringArray(R.array.emt_weekdays_short)[weekday]

    /** "Thursday · week 49 · quarter 3", or "… · leap week" on days 364–370. Counts are from 0. */
    fun dayLine(context: Context, t: EmtInstant): String =
        if (t.isLeapWeek) context.getString(R.string.emt_day_line_leap_week, weekday(context, t.weekday), t.week)
        else context.getString(R.string.emt_day_line, weekday(context, t.weekday), t.week, t.quarter)

    /** "Thu · w49 · q3" for small surfaces. */
    fun dayLineShort(context: Context, t: EmtInstant): String =
        if (t.isLeapWeek) context.getString(R.string.emt_day_line_short_leap_week, weekdayShort(context, t.weekday), t.week)
        else context.getString(R.string.emt_day_line_short, weekdayShort(context, t.weekday), t.week, t.quarter)
}

/** When must a display showing [precision] fraction digits next be redrawn? */
object EmtTicks {
    /**
     * Wall-clock milliseconds (as `System.currentTimeMillis`) of the first whole millisecond at
     * which a reading with [precision] digits differs from the one at [now].
     */
    fun nextChangeEpochMillis(now: EmtInstant, precision: Int): Long {
        val next = now.nextReadingChange(precision)
        return next.toEpochMillis() + if (next.nsOfDay % 1_000_000L != 0L) 1 else 0
    }

    /** Milliseconds from [now] until that moment; at least 1. */
    fun millisUntilNextChange(now: EmtInstant, precision: Int): Long =
        (nextChangeEpochMillis(now, precision) - now.toEpochMillis()).coerceAtLeast(1)
}
