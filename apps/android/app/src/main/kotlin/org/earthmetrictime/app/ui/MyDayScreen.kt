package com.earthmetrictime.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.app.R
import com.earthmetrictime.app.logic.Conversion
import com.earthmetrictime.app.logic.DayPoint
import com.earthmetrictime.app.logic.DaySchedule
import com.earthmetrictime.app.logic.Schedule
import com.earthmetrictime.atZone
import com.earthmetrictime.face.ClockReading
import com.earthmetrictime.face.DialArc
import com.earthmetrictime.face.DialSpec
import com.earthmetrictime.face.EmtDial
import com.earthmetrictime.face.EmtNumerals
import com.earthmetrictime.face.EmtSpeech
import com.earthmetrictime.face.LocalEmtPalette
import com.earthmetrictime.face.rememberEmtNow
import com.earthmetrictime.face.toColor
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.abs

fun DayPoint.label(): Int = when (this) {
    DayPoint.WAKE -> R.string.day_wake
    DayPoint.WORK_START -> R.string.day_work_start
    DayPoint.LUNCH -> R.string.day_lunch
    DayPoint.WORK_END -> R.string.day_work_end
    DayPoint.SLEEP -> R.string.day_sleep
}

/** A person's own schedule mapped onto the worldwide clock. */
@Composable
fun MyDayScreen(schedule: DaySchedule, onChange: (DaySchedule) -> Unit, modifier: Modifier = Modifier) {
    val zone = LocalZone.current
    val palette = LocalEmtPalette.current
    val locale = LocalConfiguration.current.locales[0]
    val now by rememberEmtNow(3)
    val today = now.atZone(zone).toLocalDate()
    val readings = Schedule.readings(schedule, today, zone)
    fun at(p: DayPoint) = readings.first { it.point == p }.nsOfDay
    val arcs = listOf(
        DialArc(at(DayPoint.SLEEP), at(DayPoint.WAKE), palette.rest),
        DialArc(at(DayPoint.WORK_START), at(DayPoint.WORK_END), palette.work),
    )
    var editing by remember { mutableStateOf<DayPoint?>(null) }

    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        ScreenTitle(stringResource(R.string.day_title), Modifier.fillMaxWidth())
        Spacer(Modifier.height(6.dp))
        Text(
            stringResource(R.string.day_intro),
            Modifier.fillMaxWidth(),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Spacer(Modifier.height(16.dp))
        EmtDial(
            nsOfDay = now.nsOfDay,
            modifier = Modifier.fillMaxWidth(0.66f).widthIn(max = 300.dp),
            spec = DialSpec(numerals = true, arcs = arcs),
        ) {
            ClockReading(now.nsOfDay, fontSize = 38.sp)
        }
        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.CenterVertically) {
            Legend(palette.rest, stringResource(R.string.day_legend_rest))
            Legend(palette.work, stringResource(R.string.day_legend_work))
        }
        Spacer(Modifier.height(14.dp))
        Panel {
            readings.forEachIndexed { i, r ->
                if (i > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                val label = stringResource(r.point.label())
                val local = "%02d:%02d".format(Locale.ROOT, r.localTime.hour, r.localTime.minute)
                val spoken = stringResource(
                    R.string.day_row_description, label, local,
                    EmtSpeech.time((r.nsOfDay / EmtInstant.NS_PER_MILLIDAY).toInt()),
                )
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp)
                        .clickable { editing = r.point }
                        .clearAndSetSemantics {
                            contentDescription = spoken
                            role = Role.Button
                            onClick { editing = r.point; true }
                        },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(label, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
                    Text(
                        local,
                        style = EmtNumerals.copy(fontSize = 17.sp),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.width(20.dp))
                    Box(Modifier.width(96.dp), contentAlignment = Alignment.CenterEnd) {
                        TimeAloneText(r.nsOfDay, 24.sp)
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Text(
            stringResource(R.string.day_offset_note, Conversion.offsetLabel(now, zone)),
            Modifier.fillMaxWidth(),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Schedule.nextOffsetChange(now, zone)?.let { change ->
            val day = "${change.at.dayOfMonth} ${change.at.month.getDisplayName(TextStyle.FULL, locale)} ${change.at.year}"
            Text(
                stringResource(
                    R.string.day_change_note, day, abs(change.shiftMillidays),
                    stringResource(if (change.shiftMillidays < 0) R.string.day_earlier else R.string.day_later),
                ),
                Modifier.fillMaxWidth(),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }

    editing?.let { point ->
        TimePickerDialog(schedule[point], onDismiss = { editing = null }) {
            onChange(schedule.with(point, it))
            editing = null
        }
    }
}

@Composable
private fun Legend(color: Int, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(10.dp).background(color.toColor(), CircleShape))
        Spacer(Modifier.width(6.dp))
        Text(text, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
