package com.earthmetrictime.app

import android.Manifest
import android.app.AlarmManager
import android.app.Application
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.core.content.ContextCompat
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.face.EmtText
import com.earthmetrictime.app.data.Prefs
import com.earthmetrictime.app.data.Reminder
import com.earthmetrictime.app.reminders.ReminderReceiver
import com.earthmetrictime.app.reminders.ReminderScheduler
import com.earthmetrictime.app.widget.ClockWidgetProvider
import com.earthmetrictime.app.widget.DateWidgetProvider
import com.earthmetrictime.app.widget.EmtWidgets
import com.earthmetrictime.face.EmtPalette
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Android behaviour checked on the JVM with Robolectric (no device). */
@RunWith(AndroidJUnit4::class)
class AndroidBehaviourTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val now = EmtInstant.parse("2026@346.5341")

    @Test
    fun noNetworkAndNoSurplusPermissions() {
        val info = app.packageManager.getPackageInfo(app.packageName, PackageManager.GET_PERMISSIONS)
        val requested = info.requestedPermissions.orEmpty().toSet()
        assertFalse(Manifest.permission.INTERNET in requested)
        assertFalse(Manifest.permission.ACCESS_NETWORK_STATE in requested)
        assertEquals(
            setOf(
                // SCHEDULE_EXACT_ALARM is declared with maxSdkVersion 32, so it is absent on this API level.
                "android.permission.USE_EXACT_ALARM",
                "android.permission.POST_NOTIFICATIONS",
                "android.permission.RECEIVE_BOOT_COMPLETED",
            ),
            // androidx.core adds one app-private signature permission for its own receivers.
            requested.filterNot { it.startsWith(app.packageName) }.toSet(),
        )
    }

    @Test
    fun resourceColoursMatchThePalette() {
        fun check(p: EmtPalette) {
            assertEquals(p.background, ContextCompat.getColor(app, R.color.emt_background))
            assertEquals(p.surface, ContextCompat.getColor(app, R.color.emt_surface))
            assertEquals(p.ink, ContextCompat.getColor(app, R.color.emt_ink))
            assertEquals(p.muted, ContextCompat.getColor(app, R.color.emt_muted))
            assertEquals(p.hairline, ContextCompat.getColor(app, R.color.emt_hairline))
            assertEquals(p.accent, ContextCompat.getColor(app, R.color.emt_accent))
        }
        RuntimeEnvironment.setQualifiers("+notnight")
        check(EmtPalette.Light)
        RuntimeEnvironment.setQualifiers("+night")
        check(EmtPalette.Dark)
    }

    @Test
    fun clockWidgetSpeaksTheReading() {
        val view = EmtWidgets.clockViews(app, now, 300).apply(app, FrameLayout(app))
        assertEquals("five thirty-four E M T", view.findViewById<android.view.View>(R.id.widget_face).contentDescription)
        // Without exact alarms the widget keeps to two digits, which it can keep honest.
        val coarse = EmtWidgets.clockViews(app, now, 300, precision = 2).apply(app, FrameLayout(app))
        assertEquals("five thirty E M T", coarse.findViewById<android.view.View>(R.id.widget_face).contentDescription)
    }

    @Test
    fun dateWidgetShowsTheDateAndTheDayLine() {
        val view = EmtWidgets.dateViews(app, now).apply(app, FrameLayout(app))
        assertEquals("2026@346", view.findViewById<TextView>(R.id.widget_date).text.toString())
        assertEquals("Thursday · week 50 · Q4", view.findViewById<TextView>(R.id.widget_line).text.toString())
        assertEquals("2026 at day 346, Thursday, week 50, quarter 4", view.contentDescription)
        val leap = EmtWidgets.dateViews(app, EmtInstant.parse("2026@368.1")).apply(app, FrameLayout(app))
        assertEquals("Friday · leap week", leap.findViewById<TextView>(R.id.widget_line).text.toString())
        assertEquals("2026 at day 368, Friday, week 53, the leap week", leap.contentDescription)
    }

    /** SPEC §3a: every day's line, short line and words use the 1-based labels and the library's wording. */
    @Test
    fun dayLinesUseTheOneBasedLabelsOnEveryDay() {
        for (weekYear in intArrayOf(2025, 2026)) {
            for (day in 0 until com.earthmetrictime.EmtCalendar.yearLength(weekYear)) {
                val t = EmtInstant.of(weekYear, day)
                assertEquals("$weekYear@$day", t.words(com.earthmetrictime.WordsStyle.DISPLAY), EmtText.dayLine(app, t))
                val wd = EmtText.weekdayShort(app, t.weekday)
                val short = if (t.isLeapWeek) "$wd · W${t.isoWeek} · leap" else "$wd · W${day / 7 + 1} · Q${day / 91 + 1}"
                assertEquals("$weekYear@$day", short, EmtText.dayLineShort(app, t))
            }
        }
        assertEquals("the 11th Thursday of Q4 2026", EmtText.dayWords(now))
        assertEquals("Mon · W1 · Q1", EmtText.dayLineShort(app, EmtInstant.parse("2026@000")))
        assertEquals("Sun · W52 · Q4", EmtText.dayLineShort(app, EmtInstant.parse("2025@363")))
    }

    @Test
    fun widgetTickIsANonWakeupAlarmAtTheNextReadingChange() {
        val alarms = shadowOf(app.getSystemService(AlarmManager::class.java))
        // No widgets on the home screen: nothing is scheduled.
        EmtWidgets.updateAll(app, now)
        assertNull(alarms.peekNextScheduledAlarm())

        shadowOf(android.appwidget.AppWidgetManager.getInstance(app)).createWidget(ClockWidgetProvider::class.java, R.layout.widget_clock)
        org.robolectric.shadows.ShadowAlarmManager.setCanScheduleExactAlarms(true)
        EmtWidgets.updateAll(app, now)
        val alarm = alarms.peekNextScheduledAlarm()
        assertNotNull(alarm)
        assertEquals(AlarmManager.RTC, alarm!!.type) // never RTC_WAKEUP
        assertEquals(EmtInstant.parse("2026@346.535").toEpochMillis(), alarm.triggerAtMs)
        assertEquals(1, alarms.scheduledAlarms.size)

        // Exact alarms refused: the widget falls back to two digits and ticks at the next centiday.
        org.robolectric.shadows.ShadowAlarmManager.setCanScheduleExactAlarms(false)
        EmtWidgets.updateAll(app, now)
        val coarse = alarms.peekNextScheduledAlarm()!!
        assertEquals(AlarmManager.RTC, coarse.type)
        assertEquals(EmtInstant.parse("2026@346.54").toEpochMillis(), coarse.triggerAtMs)
        assertEquals(1, alarms.scheduledAlarms.size)
    }

    @Test
    fun aDateWidgetAloneTicksByCentidays() {
        val alarms = shadowOf(app.getSystemService(AlarmManager::class.java))
        shadowOf(android.appwidget.AppWidgetManager.getInstance(app)).createWidget(DateWidgetProvider::class.java, R.layout.widget_date)
        EmtWidgets.updateAll(app, now)
        assertEquals(EmtInstant.parse("2026@346.54").toEpochMillis(), alarms.peekNextScheduledAlarm()!!.triggerAtMs)
    }

    @Test
    @Config(sdk = [36])
    fun reminderIsScheduledNotifiedAndRescheduled() {
        val alarms = shadowOf(app.getSystemService(AlarmManager::class.java))
        val reminder = Reminder(3, 600, "Call", enabled = true)
        Prefs(app).reminders = listOf(reminder, Reminder(4, 700, "Off", enabled = false))
        ReminderScheduler.sync(app, now)
        assertEquals(1, alarms.scheduledAlarms.size)
        val alarm = alarms.peekNextScheduledAlarm()!!
        assertEquals(AlarmManager.RTC_WAKEUP, alarm.type)
        assertEquals(EmtInstant.parse("2026@346.6").toEpochMillis(), alarm.triggerAtMs)

        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        ReminderReceiver().onReceive(
            app,
            Intent(app, ReminderReceiver::class.java).setAction(ReminderScheduler.ACTION_FIRE).putExtra(ReminderScheduler.EXTRA_ID, 3),
        )
        val shown = shadowOf(app.getSystemService(NotificationManager::class.java)).allNotifications
        assertEquals(1, shown.size)
        assertEquals("600emt", shadowOf(shown[0]).contentTitle.toString())
        assertTrue(shadowOf(shown[0]).contentText.toString().startsWith("Call · "))
        assertEquals(1, alarms.scheduledAlarms.size) // set again for the next day

        // A disabled or deleted reminder does nothing when its old alarm arrives.
        ReminderReceiver().onReceive(
            app,
            Intent(app, ReminderReceiver::class.java).setAction(ReminderScheduler.ACTION_FIRE).putExtra(ReminderScheduler.EXTRA_ID, 4),
        )
        assertEquals(1, shadowOf(app.getSystemService(NotificationManager::class.java)).allNotifications.size)
    }
}
