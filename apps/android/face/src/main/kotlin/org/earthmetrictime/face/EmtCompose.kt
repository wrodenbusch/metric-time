package org.earthmetrictime.face

import androidx.compose.foundation.Canvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.background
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import org.earthmetrictime.EmtInstant
import org.earthmetrictime.NS_PER_DAY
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
 * The clock-face reading, `.534`: the point — a solid sun disc on the baseline — then the digits.
 * Digits beyond the third are half size and quieter: decimals of a milliday, the "seconds hand".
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
    val spoken = EmtSpeech.time((nsOfDay / EmtInstant.NS_PER_MILLIDAY).toInt())
    val em = with(LocalDensity.current) { fontSize.toDp() }
    Row(modifier.clearAndSetSemantics { contentDescription = spoken }) {
        Box(
            Modifier
                .alignBy { it.measuredHeight } // the disc sits on the baseline, like a full stop
                .size(em * DialRenderer.POINT_DIAMETER)
                .background(palette.accent.toColor(), CircleShape),
        )
        Spacer(Modifier.width(em * DialRenderer.POINT_GAP))
        BasicText(
            text = digits.take(3),
            modifier = Modifier.alignByBaseline(),
            style = EmtNumerals.copy(fontSize = fontSize, color = palette.ink.toColor()),
            maxLines = 1,
            softWrap = false,
        )
        if (digits.length > 3) {
            BasicText(
                text = digits.drop(3),
                modifier = Modifier.alignByBaseline(),
                style = EmtNumerals.copy(fontSize = fontSize / 2, color = palette.muted.toColor()),
                maxLines = 1,
                softWrap = false,
            )
        }
    }
}

/** Stamps and anything copyable: monospaced, medium weight, shown verbatim and never linked. */
val EmtStampStyle = TextStyle(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Medium)

/** The day ring with whatever belongs in its centre. See [DialRenderer]. */
@Composable
fun EmtDial(
    nsOfDay: Long,
    modifier: Modifier = Modifier,
    spec: DialSpec = DialSpec(),
    palette: EmtPalette = LocalEmtPalette.current,
    content: @Composable BoxScope.() -> Unit = {},
) {
    val description = stringResource(R.string.emt_dial_description, (nsOfDay * 100 / NS_PER_DAY).toInt())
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
