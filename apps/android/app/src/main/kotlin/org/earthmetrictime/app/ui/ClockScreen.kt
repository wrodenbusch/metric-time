package org.earthmetrictime.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.earthmetrictime.EmtInstant
import org.earthmetrictime.app.R
import org.earthmetrictime.app.logic.Conversion
import org.earthmetrictime.face.ClockReading
import org.earthmetrictime.face.DialSpec
import org.earthmetrictime.face.EmtDial
import org.earthmetrictime.face.EmtNumerals
import org.earthmetrictime.face.EmtText
import org.earthmetrictime.face.rememberEmtNow

/**
 * The home screen: the face, large; the full stamp; the weekday, week and quarter; and the
 * ordinary local time beside it for people who are still learning.
 */
@Composable
fun ClockScreen(fiveDigits: Boolean, onToggleDigits: () -> Unit, modifier: Modifier = Modifier) {
    val precision = if (fiveDigits) 5 else 3
    val now by rememberEmtNow(precision)
    val localNow by rememberMinuteNow()

    BoxWithConstraints(modifier.fillMaxSize()) {
        if (maxWidth > maxHeight) {
            Row(Modifier.fillMaxSize().padding(horizontal = 24.dp), verticalAlignment = Alignment.CenterVertically) {
                Face(now, fiveDigits, onToggleDigits, Modifier.fillMaxHeight(0.92f))
                Spacer(Modifier.width(32.dp))
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                    Caption(stringResource(R.string.app_caption))
                    Spacer(Modifier.height(12.dp))
                    Readout(now, precision, Alignment.Start)
                    Spacer(Modifier.height(20.dp))
                    LocalTime(localNow, Alignment.Start)
                }
            }
        } else {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Spacer(Modifier.height(20.dp))
                Caption(stringResource(R.string.app_caption))
                Spacer(Modifier.height(20.dp))
                Face(now, fiveDigits, onToggleDigits, Modifier.fillMaxWidth(0.9f).widthIn(max = 420.dp))
                Spacer(Modifier.height(24.dp))
                Readout(now, precision, Alignment.CenterHorizontally)
                Spacer(Modifier.height(22.dp))
                HorizontalDivider(Modifier.width(40.dp), color = MaterialTheme.colorScheme.outlineVariant)
                Spacer(Modifier.height(22.dp))
                LocalTime(localNow, Alignment.CenterHorizontally)
                Spacer(Modifier.height(20.dp))
            }
        }
    }
}

@Composable
private fun Face(now: EmtInstant, fiveDigits: Boolean, onToggleDigits: () -> Unit, modifier: Modifier) {
    val label = stringResource(R.string.clock_face_action)
    EmtDial(
        nsOfDay = now.nsOfDay,
        modifier = modifier.clickable(
            interactionSource = remember { MutableInteractionSource() },
            indication = null,
            onClickLabel = label,
            role = Role.Button,
            onClick = onToggleDigits,
        ),
        spec = DialSpec(numerals = true, minorTicks = true),
    ) {
        ClockReading(
            nsOfDay = now.nsOfDay,
            fontSize = if (fiveDigits) 60.sp else 76.sp,
            precision = if (fiveDigits) 5 else 3,
        )
    }
}

@Composable
private fun Readout(now: EmtInstant, precision: Int, align: Alignment.Horizontal) {
    val context = LocalContext.current
    Column(horizontalAlignment = align) {
        val stamp = now.formatStamp(precision)
        val copyLabel = stringResource(R.string.clock_stamp_copy)
        StampText(
            now, precision, 24.sp,
            Modifier.clickable(onClickLabel = copyLabel) { copyToClipboard(context, stamp) }.padding(vertical = 4.dp),
        )
        Spacer(Modifier.height(4.dp))
        Text(
            EmtText.dayLine(context, now),
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.semantics { contentDescription = EmtText.dayLineSpoken(context, now) },
        )
        Text(
            EmtText.dayWords(now),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
private fun LocalTime(now: EmtInstant, align: Alignment.Horizontal) {
    val zone = LocalZone.current
    val locale = LocalConfiguration.current.locales[0]
    Column(horizontalAlignment = align) {
        Caption(stringResource(R.string.clock_local_heading).uppercase(locale))
        Spacer(Modifier.height(6.dp))
        Text(
            Conversion.localClock(now, zone),
            style = EmtNumerals.copy(fontSize = 34.sp),
            color = MaterialTheme.colorScheme.onBackground,
        )
        Spacer(Modifier.height(2.dp))
        Text(
            "${Conversion.localDateWords(now, zone, locale)} · ${Conversion.offsetLabel(now, zone)}",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = if (align == Alignment.Start) TextAlign.Start else TextAlign.Center,
        )
    }
}
