package com.earthmetrictime.face

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.produceState
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.TextUnit
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.NS_PER_DAY
import kotlinx.coroutines.delay
import kotlin.math.min

/** Where "now" comes from. Replaced by a fixed instant in previews and screenshot tests. */
class EmtClock(val ticking: Boolean = true, val now: () -> EmtInstant = { EmtInstant.now() }) {
    companion object {
        fun fixed(instant: EmtInstant) = EmtClock(ticking = false) { instant }
    }
}

val LocalEmtClock = staticCompositionLocalOf { EmtClock() }
val LocalEmtPalette = staticCompositionLocalOf { EmtPalette.Light }

/**
 * The current instant, re-read exactly when a reading with [precision] fraction digits changes
 * (every 86.4 s for three digits, every 0.864 s for five) and never in between: a composable
 * showing `.534` recomposes a thousand times a day, not sixty times a second.
 */
@Composable
fun rememberEmtNow(precision: Int): State<EmtInstant> {
    val clock = LocalEmtClock.current
    return produceState(initialValue = clock.now(), clock, precision) {
        while (clock.ticking) {
            val now = clock.now()
            value = now
            delay(EmtTicks.millisUntilNextChange(now, precision))
        }
    }
}

/** The numerals of the face: light, tabular so that the digits do not jitter as they change. */
val EmtNumerals = TextStyle(
    fontFamily = FontFamily.SansSerif,
    fontWeight = FontWeight.Light,
    fontFeatureSettings = "tnum",
)

fun Int.toColor(): Color = Color(this)

/**
 * The clock-face reading, `.534`: an ember point, then the digits. With more than three digits
 * the extra ones are quieter — they are decimals of a milliday, the "seconds hand".
 * A screen reader hears "five thirty-four E M T".
 */
@Composable
fun ClockReading(
    nsOfDay: Long,
    fontSize: TextUnit,
    modifier: Modifier = Modifier,
    precision: Int = 3,
    palette: EmtPalette = LocalEmtPalette.current,
) {
    val digits = EmtInstant.formatClockOfDay(nsOfDay, precision).substring(1)
    val text = buildAnnotatedString {
        withStyle(SpanStyle(color = palette.accent.toColor(), fontWeight = FontWeight.Normal)) { append(".") }
        withStyle(SpanStyle(color = palette.ink.toColor())) { append(digits.take(3)) }
        if (digits.length > 3) withStyle(SpanStyle(color = palette.muted.toColor())) { append(digits.drop(3)) }
    }
    val spoken = EmtSpeech.time((nsOfDay / EmtInstant.NS_PER_MILLIDAY).toInt())
    BasicText(
        text = text,
        modifier = modifier.clearAndSetSemantics { contentDescription = spoken },
        style = EmtNumerals.copy(fontSize = fontSize),
        maxLines = 1,
        softWrap = false,
    )
}

/** The day ring with whatever belongs in its centre. See [DialRenderer]. */
@Composable
fun EmtDial(
    nsOfDay: Long,
    modifier: Modifier = Modifier,
    spec: DialSpec = DialSpec(),
    palette: EmtPalette = LocalEmtPalette.current,
    content: @Composable BoxScope.() -> Unit = {},
) {
    val description = LocalContext.current.getString(
        R.string.emt_dial_description, (nsOfDay * 100 / NS_PER_DAY).toInt(),
    )
    Box(modifier = modifier.aspectRatio(1f), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = description }) {
            drawIntoCanvas { canvas ->
                DialRenderer.draw(
                    canvas.nativeCanvas, size.width / 2f, size.height / 2f,
                    min(size.width, size.height) / 2f, nsOfDay, palette, spec,
                )
            }
        }
        content()
    }
}
