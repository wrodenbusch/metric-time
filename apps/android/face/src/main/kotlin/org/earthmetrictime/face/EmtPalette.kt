package com.earthmetrictime.face

/**
 * The colours of the Earth Metric Time face, as ARGB ints so that every surface — Compose on the
 * phone and the watch, the bitmap in a home-screen widget, the tile — draws from the same values.
 *
 * The values are the tokens of `apps/apple/DESIGN.md`, so the two platforms share one palette:
 * paper by day, night ink by night, and a single accent, *sun*, reserved for the point, the
 * elapsed part of the day and interactive tint — never for text.
 */
data class EmtPalette(
    /** `EMTBackground`. */
    val background: Int,
    /** `EMTSurface`: cards. */
    val surface: Int,
    /** `EMTPrimary`: digits, stamps. */
    val ink: Int,
    /** `EMTSecondary`: the calendar line, body text. */
    val muted: Int,
    /** `EMTTertiary`: small labels, ticks. */
    val faint: Int,
    /** `EMTTrack`: the rest of the day. */
    val hairline: Int,
    /** `EMTSun`: the point and the elapsed part of the day. */
    val accent: Int,
    val onAccent: Int,
    /** Android only: the bands for a person's own day on the ring. */
    val rest: Int,
    val work: Int,
    val isDark: Boolean,
) {
    companion object {
        val Light = EmtPalette(
            background = 0xFFF6F2EA.toInt(),
            surface = 0xFFFFFFFF.toInt(),
            ink = 0xFF10182B.toInt(),
            muted = 0xFF4E586C.toInt(),
            faint = 0xFF5F6880.toInt(),
            hairline = 0xFFDDD6C8.toInt(),
            accent = 0xFFAD4E08.toInt(),
            onAccent = 0xFFFFFFFF.toInt(),
            rest = 0xFF7C86A8.toInt(),
            work = 0xFF4E586C.toInt(),
            isDark = false,
        )
        val Dark = EmtPalette(
            background = 0xFF0B1220.toInt(),
            surface = 0xFF141C2E.toInt(),
            ink = 0xFFF2EEE6.toInt(),
            muted = 0xFFA3ACBD.toInt(),
            faint = 0xFF7C879C.toInt(),
            hairline = 0xFF2A3550.toInt(),
            accent = 0xFFFFB23E.toInt(),
            onAccent = 0xFF2A1600.toInt(),
            rest = 0xFF6F7CA8.toInt(),
            work = 0xFFA3ACBD.toInt(),
            isDark = true,
        )

        /** The watch: the dark values on true black, as watch apps are drawn. */
        val Watch = Dark.copy(background = 0xFF000000.toInt())

        fun of(night: Boolean): EmtPalette = if (night) Dark else Light
    }
}
