package org.earthmetrictime.face

import android.content.Context
import org.earthmetrictime.EmtInstant
import org.earthmetrictime.WordsStyle

/** The words that go with a reading. */
object EmtText {
    fun weekday(context: Context, weekday: Int): String =
        context.resources.getStringArray(R.array.emt_weekdays)[weekday]

    fun weekdayShort(context: Context, weekday: Int): String =
        context.resources.getStringArray(R.array.emt_weekdays_short)[weekday]

    /**
     * "Thursday · week 50 · Q4", or "Thursday · leap week" on days 364–370 (SPEC §3a display line).
     * Weeks and quarters are the 1-based labels; in English this equals `t.words(WordsStyle.DISPLAY)`.
     */
    fun dayLine(context: Context, t: EmtInstant): String {
        val q = t.quarterNumber
        return if (q == null) context.getString(R.string.emt_day_line_leap_week, weekday(context, t.weekday))
        else context.getString(R.string.emt_day_line, weekday(context, t.weekday), t.isoWeek, q)
    }

    /** "Thu · W50 · Q4", or "Thu · W53 · leap", for small surfaces. */
    fun dayLineShort(context: Context, t: EmtInstant): String {
        val q = t.quarterNumber
        return if (q == null) context.getString(R.string.emt_day_line_short_leap_week, weekdayShort(context, t.weekday), t.isoWeek)
        else context.getString(R.string.emt_day_line_short, weekdayShort(context, t.weekday), t.isoWeek, q)
    }

    /** For screen readers: "Thursday, week 50, quarter 4", or "Thursday, week 53, the leap week". */
    fun dayLineSpoken(context: Context, t: EmtInstant): String {
        val q = t.quarterNumber
        return if (q == null) context.getString(R.string.emt_day_line_spoken_leap_week, weekday(context, t.weekday), t.isoWeek)
        else context.getString(R.string.emt_day_line_spoken, weekday(context, t.weekday), t.isoWeek, q)
    }

    /**
     * The day written out: "the 11th Thursday of Q4 2026", or "leap Thursday 2026". English only,
     * in the specification's exact wording (SPEC §3a), so it is not a translatable resource.
     */
    fun dayWords(t: EmtInstant): String = t.words(WordsStyle.QUARTER)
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
