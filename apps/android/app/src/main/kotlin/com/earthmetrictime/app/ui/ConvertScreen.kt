@file:OptIn(ExperimentalMaterial3Api::class)

package com.earthmetrictime.app.ui

import android.text.format.DateFormat
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.app.R
import com.earthmetrictime.app.logic.Conversion
import com.earthmetrictime.atZone
import com.earthmetrictime.face.EmtNumerals
import com.earthmetrictime.face.EmtStampStyle
import com.earthmetrictime.face.EmtText
import com.earthmetrictime.face.LocalEmtClock
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneOffset
import java.util.Locale

/** Local date-time ↔ EMT, in both directions, each result copyable and shareable. */
@Composable
fun ConvertScreen(modifier: Modifier = Modifier) {
    val clock = LocalEmtClock.current
    val zone = LocalZone.current
    val context = LocalContext.current
    val locale = LocalConfiguration.current.locales[0]
    val opened = remember { clock.now() }

    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        // ---------- local → EMT ----------
        var epochDay by rememberSaveable { mutableStateOf(opened.atZone(zone).toLocalDate().toEpochDay()) }
        var minuteOfDay by rememberSaveable { mutableStateOf(opened.atZone(zone).let { it.hour * 60 + it.minute }) }
        var pickDate by remember { mutableStateOf(false) }
        var pickTime by remember { mutableStateOf(false) }
        val date = LocalDate.ofEpochDay(epochDay)
        val time = LocalTime.of(minuteOfDay / 60, minuteOfDay % 60)
        val toEmt = Conversion.localToEmt(date, time, zone)

        Panel {
            Caption(stringResource(R.string.convert_to_emt).uppercase(locale))
            Spacer(Modifier.height(12.dp))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { pickDate = true }) {
                    Text(date.toString(), style = EmtNumerals.copy(fontSize = 16.sp))
                }
                OutlinedButton(onClick = { pickTime = true }) {
                    Text("%02d:%02d".format(Locale.ROOT, time.hour, time.minute), style = EmtNumerals.copy(fontSize = 16.sp))
                }
                TextButton(onClick = {
                    val z = clock.now().atZone(zone)
                    epochDay = z.toLocalDate().toEpochDay()
                    minuteOfDay = z.hour * 60 + z.minute
                }) { Text(stringResource(R.string.convert_now)) }
            }
            Spacer(Modifier.height(4.dp))
            Text(
                stringResource(R.string.convert_zone, zone.id, Conversion.offsetLabel(toEmt, zone)),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(Modifier.height(16.dp))
            StampText(toEmt, 3, 28.sp)
            Spacer(Modifier.height(2.dp))
            Text(
                "${toEmt.formatTime()} · ${EmtText.dayLine(context, toEmt)}",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                EmtText.dayWords(toEmt),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(Modifier.height(6.dp))
            CopyShareRow(Conversion.shareText(toEmt, zone))
        }

        if (pickDate) {
            val state = rememberDatePickerState(
                initialSelectedDateMillis = date.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            )
            DatePickerDialog(
                onDismissRequest = { pickDate = false },
                confirmButton = {
                    TextButton(onClick = {
                        state.selectedDateMillis?.let {
                            epochDay = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate().toEpochDay()
                        }
                        pickDate = false
                    }) { Text(stringResource(R.string.ok)) }
                },
                dismissButton = { TextButton(onClick = { pickDate = false }) { Text(stringResource(R.string.cancel)) } },
            ) { DatePicker(state) }
        }
        if (pickTime) {
            TimePickerDialog(minuteOfDay, onDismiss = { pickTime = false }) {
                minuteOfDay = it
                pickTime = false
            }
        }

        // ---------- EMT → local ----------
        var typed by rememberSaveable { mutableStateOf(opened.formatStamp(3)) }
        val parsed = Conversion.parseTyped(typed, clock.now())
        val timeAlone = parsed != null && EmtInstant.parseTimeOfDayOrNull(typed.trim()) != null

        Panel {
            Caption(stringResource(R.string.convert_from_emt).uppercase(locale))
            Spacer(Modifier.height(12.dp))
            OutlinedTextField(
                value = typed,
                onValueChange = { typed = it },
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.convert_stamp_label)) },
                singleLine = true,
                isError = parsed == null,
                textStyle = EmtStampStyle.copy(fontSize = 20.sp, color = MaterialTheme.colorScheme.onSurface),
                supportingText = {
                    when {
                        parsed == null -> Text(stringResource(R.string.convert_stamp_error))
                        timeAlone -> Text(stringResource(R.string.convert_time_alone_note, parsed.formatDate()))
                    }
                },
                // A stamp is not an e-mail address: plain text keyboard, no autocorrect, no suggestions.
                keyboardOptions = KeyboardOptions(
                    capitalization = KeyboardCapitalization.None,
                    autoCorrectEnabled = false,
                    keyboardType = KeyboardType.Ascii,
                    imeAction = ImeAction.Done,
                ),
            )
            if (parsed != null) {
                Spacer(Modifier.height(10.dp))
                Text(
                    Conversion.localIso(parsed, zone).substring(11),
                    style = EmtNumerals.copy(fontSize = 34.sp),
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    "${Conversion.localDateWords(parsed, zone, locale)} · ${Conversion.offsetLabel(parsed, zone)}",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    Conversion.utcIso(parsed),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(6.dp))
                CopyShareRow(Conversion.shareText(parsed, zone))
            }
        }
    }
}

/** Material 3 has a time picker but no dialog for it; this is the usual wrapper. */
@Composable
fun TimePickerDialog(initialMinuteOfDay: Int, onDismiss: () -> Unit, onConfirm: (Int) -> Unit) {
    val state = rememberTimePickerState(
        initialHour = initialMinuteOfDay / 60,
        initialMinute = initialMinuteOfDay % 60,
        is24Hour = DateFormat.is24HourFormat(LocalContext.current),
    )
    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = { onConfirm(state.hour * 60 + state.minute) }) { Text(stringResource(R.string.ok)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
        text = { TimePicker(state) },
    )
}
