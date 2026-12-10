package com.earthmetrictime.app.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.widget.RemoteViews
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.app.MainActivity
import com.earthmetrictime.app.R
import com.earthmetrictime.face.DialRenderer
import com.earthmetrictime.face.DialSpec
import com.earthmetrictime.face.EmtPalette
import com.earthmetrictime.face.EmtSpeech
import com.earthmetrictime.face.EmtText
import com.earthmetrictime.face.EmtTicks

/**
 * The home-screen widgets and the thing that keeps them right.
 *
 * ## The updating problem
 * A three-digit reading changes every 86.4 s. Nothing the platform offers for widgets ticks at
 * that rate by itself: `TextClock` only knows hours, minutes and seconds; `updatePeriodMillis`
 * cannot go below 30 minutes; WorkManager's floor is 15 minutes; and a launcher-side expression
 * engine (Remote Compose) is not yet stable.
 *
 * ## What this does
 * One **non-wakeup exact alarm** (`AlarmManager.RTC`, not `RTC_WAKEUP`) is set for the precise
 * millisecond at which the reading next changes. When it fires, every widget is redrawn and the
 * next alarm is set.
 *  - A non-wakeup alarm never wakes a sleeping device. While the phone is asleep nothing runs at
 *    all; the pending alarm is delivered the moment the device next wakes, so the widget is
 *    corrected about as the screen comes on.
 *  - While the device is awake the cost is one broadcast and one small bitmap per 86.4 s —
 *    1 000 a day at the very most, in practice only the share of the day the phone is awake.
 *  - A reading is truncated, never rounded, so `.534` is *true* for its whole 86.4 s; an alarm
 *    that is a little late shows a reading that is slightly old, never one that was never right.
 *
 * ## The trade-off, plainly
 *  - The widget also ticks while the device is awake with the screen off (music playing, a
 *    download running), where nobody sees it. That is wasted work, bounded as above.
 *  - Exact alarms need a permission. On Android 13+ the app holds `USE_EXACT_ALARM`; on 12/12L the
 *    user can revoke `SCHEDULE_EXACT_ALARM`. Without it the widget **drops to two digits** (`.53`,
 *    a centiday, 14.4 minutes) driven by an inexact alarm, rather than showing a third digit it
 *    cannot keep honest.
 *  - For a short moment after the screen turns on the widget can show the reading from when the
 *    device fell asleep, until the overdue alarm is delivered.
 *  - `updatePeriodMillis` (30 minutes) remains as a safety net in case an alarm is ever lost.
 */
object EmtWidgets {
    const val ACTION_TICK = "com.earthmetrictime.app.WIDGET_TICK"

    /** Digits the clock widget may honestly show. */
    fun clockPrecision(exactAlarms: Boolean): Int = if (exactAlarms) 3 else 2

    /** How many digits' worth of change the widgets present need to be redrawn for. */
    fun tickPrecision(hasClockWidget: Boolean, exactAlarms: Boolean): Int =
        if (hasClockWidget) clockPrecision(exactAlarms) else 2 // a date widget's ring moves by centidays

    private fun ids(context: Context, cls: Class<*>): IntArray =
        AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, cls))

    private fun canExact(context: Context): Boolean {
        val am = context.getSystemService(AlarmManager::class.java)
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
    }

    private fun palette(context: Context): EmtPalette {
        val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return EmtPalette.of(night == Configuration.UI_MODE_NIGHT_YES)
    }

    /** Redraws every widget for [now] and arranges the next redraw. */
    fun updateAll(context: Context, now: EmtInstant = EmtInstant.now()) {
        val manager = AppWidgetManager.getInstance(context)
        val clockIds = ids(context, ClockWidgetProvider::class.java)
        val dateIds = ids(context, DateWidgetProvider::class.java)
        val exact = canExact(context)
        val density = context.resources.displayMetrics.density
        for (id in clockIds) {
            val options: Bundle = manager.getAppWidgetOptions(id)
            val w = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110)
            val h = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val px = (minOf(w, h).coerceIn(60, 320) * density).toInt().coerceAtMost(640)
            // A full update: the docs advise against sending bitmaps through partial updates.
            manager.updateAppWidget(id, clockViews(context, now, px, clockPrecision(exact)))
        }
        for (id in dateIds) manager.updateAppWidget(id, dateViews(context, now))
        scheduleNext(context, now, clockIds.isNotEmpty(), dateIds.isNotEmpty())
    }

    private fun scheduleNext(context: Context, now: EmtInstant, hasClock: Boolean, hasDate: Boolean) {
        val am = context.getSystemService(AlarmManager::class.java)
        val pi = PendingIntent.getBroadcast(
            context, 0, Intent(context, WidgetTickReceiver::class.java).setAction(ACTION_TICK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (!hasClock && !hasDate) {
            am.cancel(pi)
            return
        }
        val exact = canExact(context)
        val at = EmtTicks.nextChangeEpochMillis(now, tickPrecision(hasClock, exact))
        // RTC, not RTC_WAKEUP: never wake the device for a widget.
        if (exact) am.setExact(AlarmManager.RTC, at, pi) else am.set(AlarmManager.RTC, at, pi)
    }

    private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context, 0, Intent(context, MainActivity::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** The small clock: the day ring with the reading inside it, as one bitmap. */
    fun clockViews(context: Context, now: EmtInstant, sizePx: Int, precision: Int = 3): RemoteViews {
        val shown = now.truncatedTo(precision)
        val views = RemoteViews(context.packageName, R.layout.widget_clock)
        views.setImageViewBitmap(
            R.id.widget_face,
            DialRenderer.bitmap(sizePx, shown.nsOfDay, palette(context), DialSpec(stroke = 0.05f), readingPrecision = precision),
        )
        views.setContentDescription(R.id.widget_face, EmtSpeech.time(shown))
        views.setOnClickPendingIntent(R.id.widget_root, openApp(context))
        return views
    }

    /** The date: `2026@346`, the weekday, week and quarter, and a small ring for the day so far. */
    fun dateViews(context: Context, now: EmtInstant): RemoteViews {
        val palette = palette(context)
        val density = context.resources.displayMetrics.density
        val views = RemoteViews(context.packageName, R.layout.widget_date)
        val date = SpannableString(now.formatDate())
        val at = date.indexOf('@')
        date.setSpan(ForegroundColorSpan(palette.muted), at, at + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        views.setTextViewText(R.id.widget_date, date)
        views.setTextViewText(R.id.widget_line, EmtText.dayLine(context, now))
        views.setImageViewBitmap(
            R.id.widget_ring,
            DialRenderer.bitmap((44 * density).toInt(), now.truncatedTo(2).nsOfDay, palette, DialSpec(stroke = 0.11f)),
        )
        views.setContentDescription(
            R.id.widget_root, EmtSpeech.date(now) + ", " + EmtText.dayLine(context, now).replace(" · ", ", "),
        )
        views.setOnClickPendingIntent(R.id.widget_root, openApp(context))
        return views
    }
}

abstract class EmtWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = EmtWidgets.updateAll(context)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        EmtWidgets.updateAll(context)
    override fun onDeleted(context: Context, ids: IntArray) = EmtWidgets.updateAll(context)
    override fun onDisabled(context: Context) = EmtWidgets.updateAll(context) // cancels the alarm when none are left
}

class ClockWidgetProvider : EmtWidgetProvider()
class DateWidgetProvider : EmtWidgetProvider()

/** Receives the tick alarm, and the system's "the clock was set" broadcast. */
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            EmtWidgets.ACTION_TICK, Intent.ACTION_TIME_CHANGED -> EmtWidgets.updateAll(context)
        }
    }
}
