package org.earthmetrictime.app.logic

import org.earthmetrictime.EmtInstant
import org.earthmetrictime.atZone
import org.earthmetrictime.toEmtInstant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/** The converter's arithmetic. Everything goes through the instant; no year number is ever copied. */
object Conversion {
    /** A wall-clock date and time in [zone] as an EMT instant. */
    fun localToEmt(date: LocalDate, time: LocalTime, zone: ZoneId): EmtInstant =
        ZonedDateTime.of(date, time, zone).toEmtInstant()

    /**
     * What a person typed, as an instant. Accepts every form the library parses (stamp, restricted,
     * `%40`, day count) and also a time alone (`534emt`, `534 EMT`), which is taken to be on the
     * current EMT day. Surrounding spaces are forgiven here, at the keyboard; the parser itself is strict.
     */
    fun parseTyped(text: String, now: EmtInstant): EmtInstant? {
        val s = text.trim()
        runCatching { return EmtInstant.parseUrl(s) }
        val ofDay = EmtInstant.parseTimeOfDayOrNull(s) ?: return null
        return now.withNsOfDay(ofDay)
    }

    /** "UTC−06:00", with a real minus sign; "UTC" for zero. */
    fun offsetLabel(t: EmtInstant, zone: ZoneId): String {
        val seconds = t.atZone(zone).offset.totalSeconds
        if (seconds == 0) return "UTC"
        val abs = kotlin.math.abs(seconds)
        val sign = if (seconds < 0) "−" else "+"
        return "UTC%s%02d:%02d".format(Locale.ROOT, sign, abs / 3600, abs % 3600 / 60)
    }

    private val isoMinute = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm", Locale.ROOT)
    private val isoSecond = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss", Locale.ROOT)

    /** "2026-12-10 06:48:57" in [zone]. */
    fun localIso(t: EmtInstant, zone: ZoneId): String = isoSecond.format(t.atZone(zone))

    /** "2026-12-10 12:48:57 UTC". */
    fun utcIso(t: EmtInstant): String = isoSecond.format(t.atZone(ZoneOffset.UTC)) + " UTC"

    /** "Thursday 10 December 2026" in [zone]. */
    fun localDateWords(t: EmtInstant, zone: ZoneId, locale: Locale): String {
        val z = t.atZone(zone)
        return "${z.dayOfWeek.getDisplayName(TextStyle.FULL, locale)} ${z.dayOfMonth} " +
            "${z.month.getDisplayName(TextStyle.FULL, locale)} ${z.year}"
    }

    /** "06:48" in [zone]. */
    fun localClock(t: EmtInstant, zone: ZoneId): String =
        "%02d:%02d".format(Locale.ROOT, t.atZone(zone).hour, t.atZone(zone).minute)

    /**
     * One line to share. The stamp comes first, and the ordinary time follows with an explicit
     * UTC offset so that it is unambiguous to whoever receives it.
     */
    fun shareText(t: EmtInstant, zone: ZoneId): String =
        "${t.formatStamp(3)} Earth Metric Time (${t.formatTime()}) = " +
            "${isoMinute.format(t.atZone(zone))} ${offsetLabel(t, zone)}"
}
