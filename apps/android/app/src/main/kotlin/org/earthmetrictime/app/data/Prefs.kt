package org.earthmetrictime.app.data

import android.content.Context
import android.content.SharedPreferences
import org.earthmetrictime.app.logic.DayPoint
import org.earthmetrictime.app.logic.DaySchedule

/** A reminder at a fixed reading of the worldwide clock, every day. */
data class Reminder(val id: Int, val millidays: Int, val label: String, val enabled: Boolean)

/** Everything the app stores, on the device only: the schedule and the reminders. */
class Prefs(context: Context) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences("emt", Context.MODE_PRIVATE)

    var schedule: DaySchedule
        get() = DaySchedule(DayPoint.entries.associateWith { prefs.getInt("day_" + it.name, it.defaultMinutes) })
        set(value) {
            prefs.edit().apply { DayPoint.entries.forEach { putInt("day_" + it.name, value[it]) } }.apply()
        }

    var reminders: List<Reminder>
        get() = decode(prefs.getString("reminders", "") ?: "")
        set(value) {
            prefs.edit().putString("reminders", encode(value)).apply()
        }

    var seconds: Boolean
        get() = prefs.getBoolean("clock_seconds", false)
        set(value) {
            prefs.edit().putBoolean("clock_seconds", value).apply()
        }

    fun nextReminderId(): Int = (reminders.maxOfOrNull { it.id } ?: 0) + 1

    companion object {
        fun encode(list: List<Reminder>): String = list.joinToString("\n") {
            "${it.id}\t${it.millidays}\t${if (it.enabled) 1 else 0}\t${it.label.replace('\t', ' ').replace('\n', ' ')}"
        }

        fun decode(text: String): List<Reminder> = text.lines().mapNotNull { line ->
            val p = line.split('\t', limit = 4)
            if (p.size < 4) return@mapNotNull null
            val id = p[0].toIntOrNull() ?: return@mapNotNull null
            val md = p[1].toIntOrNull()?.takeIf { it in 0..999 } ?: return@mapNotNull null
            Reminder(id, md, p[3], p[2] == "1")
        }
    }
}
