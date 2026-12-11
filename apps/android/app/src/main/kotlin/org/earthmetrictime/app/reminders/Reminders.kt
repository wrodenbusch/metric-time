package com.earthmetrictime.app.reminders

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.app.MainActivity
import com.earthmetrictime.app.R
import com.earthmetrictime.app.data.Prefs
import com.earthmetrictime.app.data.Reminder
import com.earthmetrictime.app.logic.Conversion
import java.time.ZoneId

/**
 * Reminders set in Earth Metric Time: "every day at 534emt".
 *
 * Because EMT is the same instant everywhere, a reminder is an absolute UTC time of day. It does
 * not move when the phone changes time zone or when daylight saving starts — which is exactly
 * what makes it differ from an ordinary alarm, and the screen says so.
 *
 * Android rules followed here:
 *  - Exact delivery uses `AlarmManager.setExactAndAllowWhileIdle`. On Android 13+ the app holds
 *    `USE_EXACT_ALARM` (granted at install; Play restricts it to clock and calendar apps, which
 *    this is). On Android 12/12L it holds `SCHEDULE_EXACT_ALARM`, which the user can revoke; when
 *    it is revoked the reminder falls back to an inexact alarm and the screen warns it may be late.
 *  - The reminder is a notification, not a full-screen ringing alarm. On Android 13+ that needs
 *    the `POST_NOTIFICATIONS` runtime permission, requested when the first reminder is switched on.
 *  - Alarms do not survive a reboot, so [BootReceiver] sets them again.
 */
object ReminderScheduler {
    const val ACTION_FIRE = "com.earthmetrictime.app.REMINDER_FIRE"
    const val EXTRA_ID = "id"
    const val CHANNEL = "reminders"

    /** The next instant at which the worldwide clock reads [millidays]: later today, or tomorrow. */
    fun nextOccurrence(now: EmtInstant, millidays: Int): EmtInstant {
        val today = now.atStartOfDay().plusMillidays(millidays.toLong())
        return if (today > now) today else today.plusDays(1)
    }

    fun canScheduleExact(context: Context): Boolean {
        val am = context.getSystemService(AlarmManager::class.java)
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
    }

    fun canNotify(context: Context): Boolean =
        NotificationManagerCompat.from(context).areNotificationsEnabled() &&
            (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(
                context, Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED)

    /** Brings the system's alarms in line with the stored reminders. Safe to call at any time. */
    fun sync(context: Context, now: EmtInstant = EmtInstant.now()) {
        for (r in Prefs(context).reminders) if (r.enabled) schedule(context, r, now) else cancel(context, r.id)
    }

    fun schedule(context: Context, reminder: Reminder, now: EmtInstant = EmtInstant.now()) {
        val am = context.getSystemService(AlarmManager::class.java)
        val at = nextOccurrence(now, reminder.millidays).toEpochMillis()
        val pi = pendingIntent(context, reminder.id)
        if (canScheduleExact(context)) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }

    fun cancel(context: Context, id: Int) {
        context.getSystemService(AlarmManager::class.java).cancel(pendingIntent(context, id))
    }

    private fun pendingIntent(context: Context, id: Int): PendingIntent = PendingIntent.getBroadcast(
        context, id,
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_FIRE).putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    fun ensureChannel(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, context.getString(R.string.reminder_channel), NotificationManager.IMPORTANCE_HIGH)
                .apply { description = context.getString(R.string.reminder_channel_description) },
        )
    }

    fun notify(context: Context, reminder: Reminder, now: EmtInstant = EmtInstant.now()) {
        if (!canNotify(context)) return
        ensureChannel(context)
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val time = EmtInstant.formatTimeOfDay(reminder.millidays * EmtInstant.NS_PER_MILLIDAY)
        val local = Conversion.localClock(now, ZoneId.systemDefault())
        val text = if (reminder.label.isBlank()) context.getString(R.string.reminder_text_plain, local)
        else context.getString(R.string.reminder_text, reminder.label, local)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_emt)
            .setContentTitle(time)
            .setContentText(text)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(reminder.id, notification)
        } catch (_: SecurityException) {
            // Permission was withdrawn between the check and the call; nothing to show.
        }
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ReminderScheduler.ACTION_FIRE) return
        val id = intent.getIntExtra(ReminderScheduler.EXTRA_ID, -1)
        val reminder = Prefs(context).reminders.firstOrNull { it.id == id && it.enabled } ?: return
        ReminderScheduler.notify(context, reminder)
        ReminderScheduler.schedule(context, reminder) // the same reading tomorrow
    }
}

/** Alarms are lost when the device restarts or the app is updated; set them again. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> ReminderScheduler.sync(context)
        }
    }
}
