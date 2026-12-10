package com.earthmetrictime.wear

import android.content.ComponentName
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material3.AppScaffold
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.earthmetrictime.atZone
import com.earthmetrictime.face.ClockReading
import com.earthmetrictime.face.DialSpec
import com.earthmetrictime.face.EmtDial
import com.earthmetrictime.face.EmtNumerals
import com.earthmetrictime.face.EmtPalette
import com.earthmetrictime.face.EmtSpeech
import com.earthmetrictime.face.EmtText
import com.earthmetrictime.face.LocalEmtClock
import com.earthmetrictime.face.LocalEmtPalette
import com.earthmetrictime.face.rememberEmtNow
import com.earthmetrictime.face.toColor
import kotlinx.coroutines.delay
import java.time.ZoneId
import java.util.Locale

class WearActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { WatchApp() }
    }

    override fun onResume() {
        super.onResume()
        // A good moment to hand any complication a fresh timeline.
        ComplicationDataSourceUpdateRequester
            .create(this, ComponentName(this, EmtComplicationService::class.java))
            .requestUpdateAll()
    }
}

/** The zone for the small "local" line. Fixed in screenshot tests. */
val LocalWatchZone = staticCompositionLocalOf<ZoneId> { ZoneId.systemDefault() }

/**
 * The watch app: the same day ring and ember point as the phone and the widget, on black.
 * Tap for five digits. The ordinary local time sits underneath for people still learning.
 */
@Composable
fun WatchApp() {
    CompositionLocalProvider(LocalEmtPalette provides EmtPalette.Watch) {
        MaterialTheme {
            // No system TimeText here: the local time is part of the face itself, below the stamp.
            AppScaffold(timeText = {}) { WatchFaceScreen() }
        }
    }
}

@Composable
fun WatchFaceScreen() {
    val palette = LocalEmtPalette.current
    val context = LocalContext.current
    val zone = LocalWatchZone.current
    val clock = LocalEmtClock.current
    var fiveDigits by rememberSaveable { mutableStateOf(false) }
    val precision = if (fiveDigits) 5 else 3
    val now by rememberEmtNow(precision)
    val minuteNow by produceState(initialValue = clock.now(), clock) {
        while (clock.ticking) {
            val t = clock.now()
            value = t
            delay(60_000L - t.toEpochMillis().mod(60_000L) + 5L)
        }
    }
    val local = minuteNow.atZone(zone)
    val action = stringResource(R.string.face_action)

    Box(
        Modifier.fillMaxSize().background(palette.background.toColor()).clickable(
            interactionSource = remember { MutableInteractionSource() },
            indication = null,
            onClickLabel = action,
            role = Role.Button,
        ) { fiveDigits = !fiveDigits },
        contentAlignment = Alignment.Center,
    ) {
        EmtDial(now.nsOfDay, Modifier.fillMaxSize().padding(3.dp), DialSpec(stroke = 0.05f)) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Spacer(Modifier.height(10.dp))
                ClockReading(now.nsOfDay, fontSize = if (fiveDigits) 34.sp else 50.sp, precision = precision)
                val date = now.formatDate()
                val at = date.indexOf('@')
                val spoken = EmtSpeech.date(now)
                Text(
                    buildAnnotatedString {
                        append(date.substring(0, at))
                        withStyle(SpanStyle(color = palette.muted.toColor())) { append("@") }
                        append(date.substring(at + 1))
                    },
                    Modifier.semantics { contentDescription = spoken },
                    style = EmtNumerals.copy(fontSize = 17.sp),
                    color = palette.ink.toColor(),
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    EmtText.dayLineShort(context, now),
                    style = MaterialTheme.typography.labelSmall,
                    color = palette.muted.toColor(),
                )
                Text(
                    stringResource(R.string.local_time, "%02d:%02d".format(Locale.ROOT, local.hour, local.minute)),
                    style = MaterialTheme.typography.labelSmall,
                    color = palette.muted.toColor(),
                )
            }
        }
    }
}
