package org.earthmetrictime.app.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import org.earthmetrictime.face.EmtPalette
import org.earthmetrictime.face.LocalEmtPalette
import org.earthmetrictime.face.toColor
import java.time.ZoneId

/** The zone used for "your local time". Fixed in previews and screenshot tests. */
val LocalZone = staticCompositionLocalOf<ZoneId> { ZoneId.systemDefault() }

/**
 * Material 3 dressed in the face's own palette (paper, night ink and sun) rather than the wallpaper's
 * dynamic colours: the clock should look like itself on every phone, as it does on the widget
 * and the watch.
 */
@Composable
fun EmtTheme(dark: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    val p = EmtPalette.of(dark)
    val background = p.background.toColor()
    val surface = p.surface.toColor()
    val ink = p.ink.toColor()
    val muted = p.muted.toColor()
    val hairline = p.hairline.toColor()
    val accent = p.accent.toColor()
    val raised = lerp(surface, hairline, 0.45f)
    val base = if (dark) darkColorScheme() else lightColorScheme()
    val scheme = base.copy(
        primary = accent,
        onPrimary = p.onAccent.toColor(),
        primaryContainer = lerp(background, accent, 0.18f),
        onPrimaryContainer = ink,
        secondary = ink,
        onSecondary = background,
        secondaryContainer = hairline,
        onSecondaryContainer = ink,
        tertiary = p.rest.toColor(),
        onTertiary = Color.White,
        tertiaryContainer = lerp(background, p.rest.toColor(), 0.25f),
        onTertiaryContainer = ink,
        background = background,
        onBackground = ink,
        surface = background,
        onSurface = ink,
        surfaceVariant = surface,
        onSurfaceVariant = muted,
        surfaceTint = Color.Transparent,
        inverseSurface = ink,
        inverseOnSurface = background,
        inversePrimary = accent,
        outline = muted,
        outlineVariant = hairline,
        surfaceBright = surface,
        surfaceDim = background,
        surfaceContainerLowest = surface,
        surfaceContainerLow = surface,
        surfaceContainer = surface,
        surfaceContainerHigh = surface,
        surfaceContainerHighest = raised,
    )
    CompositionLocalProvider(LocalEmtPalette provides p) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
