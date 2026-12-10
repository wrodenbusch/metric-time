package com.earthmetrictime.app.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.Toast
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.app.R
import com.earthmetrictime.face.EmtNumerals
import com.earthmetrictime.face.EmtSpeech
import com.earthmetrictime.face.LocalEmtClock
import com.earthmetrictime.face.LocalEmtPalette
import com.earthmetrictime.face.toColor
import kotlinx.coroutines.delay

/** The current instant, refreshed at each minute boundary of ordinary time (for the local clock). */
@Composable
fun rememberMinuteNow(): State<EmtInstant> {
    val clock = LocalEmtClock.current
    return produceState(initialValue = clock.now(), clock) {
        while (clock.ticking) {
            val now = clock.now()
            value = now
            delay(60_000L - now.toEpochMillis().mod(60_000L) + 5L)
        }
    }
}

/**
 * A stamp, `2026@346.534`, set in the face's numerals with a quiet `@`. It is plain text —
 * never a link, never treated as an e-mail address (SPEC §4) — and a screen reader hears
 * "2026 at day 346, five thirty-four E M T".
 */
@Composable
fun StampText(instant: EmtInstant, precision: Int, fontSize: TextUnit, modifier: Modifier = Modifier) {
    val palette = LocalEmtPalette.current
    val stamp = instant.formatStamp(precision)
    val at = stamp.indexOf('@')
    val text = buildAnnotatedString {
        withStyle(SpanStyle(color = palette.ink.toColor())) { append(stamp.substring(0, at)) }
        withStyle(SpanStyle(color = palette.muted.toColor())) { append("@") }
        withStyle(SpanStyle(color = palette.ink.toColor())) { append(stamp.substring(at + 1)) }
    }
    val spoken = if (precision == 0) EmtSpeech.date(instant) else EmtSpeech.stamp(instant)
    Text(
        text = text,
        modifier = modifier.semantics { contentDescription = spoken },
        style = EmtNumerals.copy(fontSize = fontSize),
        maxLines = 1,
        softWrap = false,
    )
}

/** A time alone, `534emt`, with a quiet suffix. */
@Composable
fun TimeAloneText(nsOfDay: Long, fontSize: TextUnit, modifier: Modifier = Modifier) {
    val palette = LocalEmtPalette.current
    val time = EmtInstant.formatTimeOfDay(nsOfDay)
    val text = buildAnnotatedString {
        withStyle(SpanStyle(color = palette.ink.toColor())) { append(time.dropLast(3)) }
        withStyle(SpanStyle(color = palette.muted.toColor(), fontSize = fontSize * 0.62f)) { append("emt") }
    }
    val spoken = EmtSpeech.time((nsOfDay / EmtInstant.NS_PER_MILLIDAY).toInt())
    Text(
        text = text,
        modifier = modifier.semantics { contentDescription = spoken },
        style = EmtNumerals.copy(fontSize = fontSize),
        maxLines = 1,
        softWrap = false,
    )
}

@Composable
fun Caption(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        modifier = modifier,
        style = MaterialTheme.typography.labelMedium.merge(TextStyle(letterSpacing = MaterialTheme.typography.labelMedium.fontSize * 0.18f)),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

@Composable
fun ScreenTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        modifier = modifier.semantics { heading() },
        style = MaterialTheme.typography.headlineSmall,
        color = MaterialTheme.colorScheme.onBackground,
    )
}

/** A quiet panel: the paper one shade lighter, no shadow. */
@Composable
fun Panel(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(20.dp),
        color = MaterialTheme.colorScheme.surfaceVariant,
        contentColor = MaterialTheme.colorScheme.onSurface,
    ) {
        Column(Modifier.padding(horizontal = 20.dp, vertical = 18.dp), content = content)
    }
}

@Composable
fun CopyShareRow(text: String, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    Row(modifier) {
        TextButton(onClick = { copyToClipboard(context, text) }) {
            Icon(painterResource(R.drawable.ic_copy), contentDescription = null)
            Spacer(Modifier.width(8.dp))
            Text(stringResource(R.string.copy))
        }
        TextButton(onClick = { shareText(context, text) }) {
            Icon(painterResource(R.drawable.ic_share), contentDescription = null)
            Spacer(Modifier.width(8.dp))
            Text(stringResource(R.string.share))
        }
    }
}

fun copyToClipboard(context: Context, text: String) {
    val clipboard = context.getSystemService(ClipboardManager::class.java) ?: return
    clipboard.setPrimaryClip(ClipData.newPlainText("Earth Metric Time", text))
    // Android 13+ shows its own confirmation.
    if (Build.VERSION.SDK_INT < 33) {
        Toast.makeText(context, context.getString(R.string.copied, text), Toast.LENGTH_SHORT).show()
    }
}

fun shareText(context: Context, text: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
    context.startActivity(
        Intent.createChooser(send, context.getString(R.string.share_title)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
    )
}
