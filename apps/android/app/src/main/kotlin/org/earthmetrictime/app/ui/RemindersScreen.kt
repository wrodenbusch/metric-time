package org.earthmetrictime.app.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.earthmetrictime.EmtInstant
import org.earthmetrictime.app.R
import org.earthmetrictime.app.data.Reminder
import org.earthmetrictime.app.logic.Conversion
import org.earthmetrictime.app.reminders.ReminderScheduler
import org.earthmetrictime.face.EmtNumerals
import org.earthmetrictime.face.EmtSpeech
import org.earthmetrictime.face.rememberEmtNow

/** Reminders at a reading of the worldwide clock. See [ReminderScheduler] for the Android rules. */
@Composable
fun RemindersScreen(
    reminders: List<Reminder>,
    exactAlarms: Boolean,
    notifications: Boolean,
    onAdd: (millidays: Int, label: String) -> Unit,
    onToggle: (Reminder, Boolean) -> Unit,
    onDelete: (Reminder) -> Unit,
    onAllowNotifications: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val zone = LocalZone.current
    val now by rememberEmtNow(3)
    var adding by rememberSaveable { mutableStateOf(false) }

    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 20.dp),
    ) {
        ScreenTitle(stringResource(R.string.remind_title))
        Spacer(Modifier.height(6.dp))
        Text(
            stringResource(R.string.remind_intro),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        if (reminders.any { it.enabled } && !notifications) {
            Spacer(Modifier.height(12.dp))
            Panel {
                Text(stringResource(R.string.remind_no_notifications), style = MaterialTheme.typography.bodyMedium)
                TextButton(onClick = onAllowNotifications) { Text(stringResource(R.string.remind_allow)) }
            }
        }
        if (!exactAlarms) {
            Spacer(Modifier.height(12.dp))
            Panel { Text(stringResource(R.string.remind_inexact), style = MaterialTheme.typography.bodyMedium) }
        }
        Spacer(Modifier.height(16.dp))
        Panel {
            if (reminders.isEmpty()) {
                Text(
                    stringResource(R.string.remind_empty),
                    Modifier.padding(vertical = 8.dp),
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            reminders.sortedBy { it.millidays }.forEachIndexed { i, r ->
                if (i > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                val next = ReminderScheduler.nextOccurrence(now, r.millidays)
                val time = next.formatTime()
                Row(Modifier.fillMaxWidth().heightIn(min = 64.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            TimeAloneText(next.nsOfDay, 26.sp)
                            if (r.label.isNotBlank()) {
                                Spacer(Modifier.width(12.dp))
                                Text(r.label, style = MaterialTheme.typography.bodyLarge, maxLines = 1)
                            }
                        }
                        Text(
                            stringResource(R.string.remind_local_today, Conversion.localClock(next, zone), next.formatDate()),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    val switchLabel = stringResource(R.string.remind_switch, EmtSpeech.time(r.millidays))
                    Switch(
                        checked = r.enabled,
                        onCheckedChange = { onToggle(r, it) },
                        modifier = Modifier.semantics { contentDescription = switchLabel },
                    )
                    IconButton(onClick = { onDelete(r) }) {
                        Icon(
                            painterResource(R.drawable.ic_delete),
                            contentDescription = stringResource(R.string.remind_delete, time),
                        )
                    }
                }
            }
        }
        Spacer(Modifier.height(16.dp))
        FilledTonalButton(onClick = { adding = true }) {
            Icon(painterResource(R.drawable.ic_add), contentDescription = null)
            Spacer(Modifier.width(8.dp))
            Text(stringResource(R.string.remind_add))
        }
    }

    if (adding) {
        AddReminderDialog(now, onDismiss = { adding = false }) { md, label ->
            onAdd(md, label)
            adding = false
        }
    }
}

@Composable
private fun AddReminderDialog(now: EmtInstant, onDismiss: () -> Unit, onConfirm: (Int, String) -> Unit) {
    val zone = LocalZone.current
    var digits by rememberSaveable { mutableStateOf("") }
    var label by rememberSaveable { mutableStateOf("") }
    val millidays = digits.takeIf { it.length == 3 }?.toIntOrNull()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.remind_add)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    value = digits,
                    onValueChange = { v -> digits = v.filter { it in '0'..'9' }.take(3) },
                    label = { Text(stringResource(R.string.remind_time_label)) },
                    singleLine = true,
                    textStyle = EmtNumerals.copy(fontSize = 26.sp, color = MaterialTheme.colorScheme.onSurface),
                    suffix = { Text("emt") },
                    supportingText = {
                        if (millidays != null) {
                            val next = ReminderScheduler.nextOccurrence(now, millidays)
                            Text(stringResource(R.string.remind_local_today, Conversion.localClock(next, zone), next.formatDate()))
                        }
                    },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                )
                OutlinedTextField(
                    value = label,
                    onValueChange = { label = it.take(40) },
                    label = { Text(stringResource(R.string.remind_label_label)) },
                    singleLine = true,
                )
            }
        },
        confirmButton = {
            TextButton(enabled = millidays != null, onClick = { onConfirm(millidays!!, label.trim()) }) {
                Text(stringResource(R.string.ok))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
