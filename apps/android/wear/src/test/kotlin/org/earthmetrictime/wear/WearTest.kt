package com.earthmetrictime.wear

import android.app.Application
import android.content.pm.PackageManager
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.toJavaInstant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import java.time.Instant

@RunWith(AndroidJUnit4::class)
class WearTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val now = EmtInstant.parse("2026@346.5341")
    private val at: Instant = now.toJavaInstant()

    @Test
    fun noPermissionsAtAll() {
        val info = app.packageManager.getPackageInfo(app.packageName, PackageManager.GET_PERMISSIONS)
        assertEquals(emptyList<String>(), info.requestedPermissions.orEmpty().filterNot { it.startsWith(app.packageName) })
    }

    @Test
    fun shortTextIsTheThreeDigits() {
        val d = EmtComplications.data(app, ComplicationType.SHORT_TEXT, now) as ShortTextComplicationData
        assertEquals("534", d.text.getTextAt(app.resources, at).toString())
        assertEquals("emt", d.title!!.getTextAt(app.resources, at).toString())
        assertEquals("five thirty-four E M T", d.contentDescription!!.getTextAt(app.resources, at).toString())
    }

    @Test
    fun longTextIsTheStamp() {
        val d = EmtComplications.data(app, ComplicationType.LONG_TEXT, now) as LongTextComplicationData
        assertEquals("2026@346.534", d.text.getTextAt(app.resources, at).toString())
        assertEquals("Thu · W50 · Q4", d.title!!.getTextAt(app.resources, at).toString())
    }

    @Test
    fun rangedValueIsTheFractionOfTheDay() {
        val d = EmtComplications.data(app, ComplicationType.RANGED_VALUE, now) as RangedValueComplicationData
        assertEquals(0.534f, d.value, 0.0005f)
        assertEquals(0f, d.min, 0f)
        assertEquals(1f, d.max, 0f)
        assertNull(EmtComplications.data(app, ComplicationType.SMALL_IMAGE, now))
    }

    @Test
    fun timelineHasOneEntryPerMillidayEachValidForExactlyItsInterval() {
        val timeline = EmtComplications.timeline(app, ComplicationType.SHORT_TEXT, now)!!
        val entries = timeline.timelineEntries.toList()
        assertEquals(60, entries.size)
        assertEquals(EmtInstant.parse("2026@346.534").toJavaInstant(), entries[0].validity.start)
        for ((i, e) in entries.withIndex()) {
            val start = EmtInstant.parse("2026@346.534").plusMillidays(i.toLong())
            assertEquals(start.toJavaInstant(), e.validity.start)
            assertEquals(start.plusMillidays(1).toJavaInstant(), e.validity.end)
            val text = (e.complicationData as ShortTextComplicationData).text.getTextAt(app.resources, e.validity.start)
            assertEquals(start.formatClock().substring(1), text.toString())
        }
        // After the timeline runs out the complication shows a dash, not an old reading.
        val fallback = timeline.defaultComplicationData as ShortTextComplicationData
        assertEquals("–––", fallback.text.getTextAt(app.resources, at).toString())
    }

    @Test
    fun timelineCrossesTheEndOfTheDay() {
        val late = EmtInstant.parse("2026@346.9995")
        val entries = EmtComplications.timeline(app, ComplicationType.LONG_TEXT, late)!!.timelineEntries.toList()
        val second = entries[1].complicationData as LongTextComplicationData
        assertEquals("2026@347.000", second.text.getTextAt(app.resources, entries[1].validity.start).toString())
        assertEquals("Fri · W50 · Q4", second.title!!.getTextAt(app.resources, at).toString())
    }

    @Test
    fun tileTimeline() {
        val tile = EmtTile.tile(app, now)
        val entries = tile.tileTimeline!!.timelineEntries
        assertEquals(EmtTile.ENTRIES + 1, entries.size)
        assertEquals(EmtInstant.parse("2026@346.534").toEpochMillis(), entries[0].validity!!.startMillis)
        assertEquals(EmtInstant.parse("2026@346.535").toEpochMillis(), entries[0].validity!!.endMillis)
        assertEquals(entries[0].validity!!.endMillis, entries[1].validity!!.startMillis)
        assertNull(entries.last().validity) // the reading-less default
        assertEquals(20 * 60 * 1000L, tile.freshnessIntervalMillis)
    }
}
