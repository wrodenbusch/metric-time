package org.earthmetrictime.wear

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationDataTimeline
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingTimelineComplicationDataSourceService
import androidx.wear.watchface.complications.datasource.TimeInterval
import androidx.wear.watchface.complications.datasource.TimelineEntry
import org.earthmetrictime.EmtInstant
import org.earthmetrictime.face.EmtSpeech
import org.earthmetrictime.face.EmtText
import org.earthmetrictime.toJavaInstant

/**
 * Complication data source: short text `534`, long text `2026@346.534`, ranged value = the
 * fraction of the day elapsed.
 *
 * A complication cannot be pushed 1 000 times a day (the system's update period is minutes, not
 * seconds), and it does not need to be: each answer is a **timeline** of the next
 * [EmtComplications.ENTRIES] readings, one per milliday, each valid for exactly its 86.4 s. The
 * watch face switches between them by itself; this app is asked again every 30 minutes
 * (`UPDATE_PERIOD_SECONDS`), and whenever the watch app is opened.
 *
 * If the system is ever later than the timeline is long (86 minutes), the complication shows a
 * dash rather than an old reading.
 *
 * **How fresh it is depends on the watch face, not on this service.** A timeline entry is picked
 * when the face redraws. Observed on a Wear OS 6 emulator: on a face that redraws every second the
 * complication had changed 3.3 s after a milliday boundary; on a face with nothing else changing
 * it still showed the previous milliday 3.4 s after. So on a face that redraws once a minute (and
 * in ambient mode) the three digits can be up to about a minute behind — the previous reading,
 * never a wrong one. The bundled watch face does not have this lag: it computes the reading itself.
 */
class EmtComplicationService : SuspendingTimelineComplicationDataSourceService() {
    override fun getPreviewData(type: ComplicationType): ComplicationData? =
        EmtComplications.data(this, type, EmtInstant.parse("2026@346.534"))

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationDataTimeline? =
        EmtComplications.timeline(this, request.complicationType, EmtInstant.now())
}

object EmtComplications {
    /** Readings per answer: 60 millidays = 86.4 minutes, comfortably more than the 30-minute refresh. */
    const val ENTRIES = 60

    private fun text(s: String) = PlainComplicationText.Builder(s).build()

    private fun open(context: Context): PendingIntent = PendingIntent.getActivity(
        context, 0, Intent(context, WearActivity::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** The complication for the milliday containing [t], or null for a type that is not offered. */
    fun data(context: Context, type: ComplicationType, t: EmtInstant): ComplicationData? {
        val digits = t.formatClock().substring(1) // "534"
        val spoken = text(EmtSpeech.time(t))
        return when (type) {
            ComplicationType.SHORT_TEXT ->
                ShortTextComplicationData.Builder(text(digits), spoken)
                    .setTitle(text("emt")).setTapAction(open(context)).build()
            ComplicationType.LONG_TEXT ->
                LongTextComplicationData.Builder(text(t.formatStamp(3)), text(EmtSpeech.stamp(t)))
                    .setTitle(text(EmtText.dayLineShort(context, t))).setTapAction(open(context)).build()
            ComplicationType.RANGED_VALUE ->
                // A float is fine here: this is a gauge position for display, not an instant.
                RangedValueComplicationData.Builder(t.millidays / 1000f, 0f, 1f, spoken)
                    .setText(text(digits)).setTitle(text("emt")).setTapAction(open(context)).build()
            else -> null
        }
    }

    /** Shown only if the timeline has run out: honest about not knowing, rather than stale. */
    fun fallback(context: Context, type: ComplicationType): ComplicationData? {
        val dash = text("–––")
        val spoken = text(context.getString(R.string.stale))
        return when (type) {
            ComplicationType.SHORT_TEXT ->
                ShortTextComplicationData.Builder(dash, spoken).setTitle(text("emt")).setTapAction(open(context)).build()
            ComplicationType.LONG_TEXT ->
                LongTextComplicationData.Builder(text("emt –––"), spoken).setTapAction(open(context)).build()
            ComplicationType.RANGED_VALUE ->
                RangedValueComplicationData.Builder(0f, 0f, 1f, spoken)
                    .setText(dash).setTitle(text("emt")).setTapAction(open(context)).build()
            else -> null
        }
    }

    fun timeline(context: Context, type: ComplicationType, now: EmtInstant): ComplicationDataTimeline? {
        val fallback = fallback(context, type) ?: return null
        val first = now.truncatedTo(3)
        val entries = (0 until ENTRIES).map { i ->
            val start = first.plusMillidays(i.toLong())
            TimelineEntry(
                TimeInterval(start.toJavaInstant(), start.plusMillidays(1).toJavaInstant()),
                data(context, type, start)!!,
            )
        }
        return ComplicationDataTimeline(fallback, entries)
    }
}
