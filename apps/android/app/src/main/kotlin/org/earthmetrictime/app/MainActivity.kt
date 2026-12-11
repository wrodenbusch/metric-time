package org.earthmetrictime.app

import android.Manifest
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.LifecycleResumeEffect
import org.earthmetrictime.app.data.Prefs
import org.earthmetrictime.app.data.Reminder
import org.earthmetrictime.app.reminders.ReminderScheduler
import org.earthmetrictime.app.ui.ClockScreen
import org.earthmetrictime.app.ui.ConvertScreen
import org.earthmetrictime.app.ui.EmtTheme
import org.earthmetrictime.app.ui.LearnScreen
import org.earthmetrictime.app.ui.MyDayScreen
import org.earthmetrictime.app.ui.RemindersScreen
import org.earthmetrictime.app.widget.EmtWidgets

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent { EmtTheme { EmtApp() } }
    }

    override fun onResume() {
        super.onResume()
        // Opening the app is a good moment to put right anything the system dropped.
        ReminderScheduler.sync(this)
        EmtWidgets.updateAll(this)
    }
}

enum class Tab(@StringRes val label: Int, @DrawableRes val icon: Int) {
    CLOCK(R.string.tab_clock, R.drawable.ic_tab_clock),
    CONVERT(R.string.tab_convert, R.drawable.ic_tab_convert),
    DAY(R.string.tab_day, R.drawable.ic_tab_day),
    REMIND(R.string.tab_remind, R.drawable.ic_tab_remind),
    LEARN(R.string.tab_learn, R.drawable.ic_tab_learn),
}

@Composable
fun EmtApp(initialTab: Tab = Tab.CLOCK) {
    val context = LocalContext.current
    val prefs = remember { Prefs(context) }
    var tab by rememberSaveable { mutableStateOf(initialTab) }
    var fiveDigits by remember { mutableStateOf(prefs.seconds) }
    var schedule by remember { mutableStateOf(prefs.schedule) }
    var reminders by remember { mutableStateOf(prefs.reminders) }
    var canNotify by remember { mutableStateOf(ReminderScheduler.canNotify(context)) }
    var canExact by remember { mutableStateOf(ReminderScheduler.canScheduleExact(context)) }
    LifecycleResumeEffect(Unit) {
        canNotify = ReminderScheduler.canNotify(context)
        canExact = ReminderScheduler.canScheduleExact(context)
        onPauseOrDispose { }
    }
    val askNotifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        canNotify = ReminderScheduler.canNotify(context)
    }
    fun requestNotifications() {
        if (Build.VERSION.SDK_INT >= 33 && !canNotify) askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
    }
    fun saveReminders(list: List<Reminder>) {
        reminders = list
        prefs.reminders = list
        ReminderScheduler.sync(context)
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = {
            NavigationBar(containerColor = MaterialTheme.colorScheme.surfaceVariant) {
                for (t in Tab.entries) {
                    NavigationBarItem(
                        selected = tab == t,
                        onClick = { tab = t },
                        icon = { Icon(painterResource(t.icon), contentDescription = null) },
                        label = { Text(stringResource(t.label)) },
                        colors = NavigationBarItemDefaults.colors(
                            indicatorColor = MaterialTheme.colorScheme.secondaryContainer,
                        ),
                    )
                }
            }
        },
    ) { padding ->
        val modifier = Modifier.padding(padding)
        when (tab) {
            Tab.CLOCK -> ClockScreen(
                fiveDigits = fiveDigits,
                onToggleDigits = {
                    fiveDigits = !fiveDigits
                    prefs.seconds = fiveDigits
                },
                modifier = modifier,
            )
            Tab.CONVERT -> ConvertScreen(modifier)
            Tab.DAY -> MyDayScreen(schedule, onChange = {
                schedule = it
                prefs.schedule = it
            }, modifier = modifier)
            Tab.REMIND -> RemindersScreen(
                reminders = reminders,
                exactAlarms = canExact,
                notifications = canNotify,
                onAdd = { millidays, label ->
                    saveReminders(reminders + Reminder(prefs.nextReminderId(), millidays, label, enabled = true))
                    requestNotifications()
                },
                onToggle = { r, on ->
                    saveReminders(reminders.map { if (it.id == r.id) it.copy(enabled = on) else it })
                    if (on) requestNotifications()
                },
                onDelete = { r ->
                    ReminderScheduler.cancel(context, r.id)
                    saveReminders(reminders.filterNot { it.id == r.id })
                },
                onAllowNotifications = { requestNotifications() },
                modifier = modifier,
            )
            Tab.LEARN -> LearnScreen(modifier)
        }
    }
}
