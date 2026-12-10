package com.earthmetrictime.face

/**
 * The colours of the Earth Metric Time face, as ARGB ints so that every surface — Compose on the
 * phone and the watch, the bitmap in a home-screen widget, the tile — draws from the same values.
 *
 * The identity is "paper and ember": warm neutral paper and ink, and one ember accent that is
 * reserved for the decimal point and for the dot that marks *now* on the day ring.
 */
data class EmtPalette(
    val background: Int,
    val surface: Int,
    val ink: Int,
    val muted: Int,
    val hairline: Int,
    val accent: Int,
    val onAccent: Int,
    val rest: Int,
    val work: Int,
    val isDark: Boolean,
) {
    companion object {
        val Light = EmtPalette(
            background = 0xFFF3EFE6.toInt(),
            surface = 0xFFFBF8F1.toInt(),
            ink = 0xFF1D1B18.toInt(),
            muted = 0xFF6A655B.toInt(),
            hairline = 0xFFD9D3C5.toInt(),
            accent = 0xFFC2441B.toInt(),
            onAccent = 0xFFFFFFFF.toInt(),
            rest = 0xFF7C86A8.toInt(),
            work = 0xFFCFA15A.toInt(),
            isDark = false,
        )
        val Dark = EmtPalette(
            background = 0xFF0F1114.toInt(),
            surface = 0xFF181B20.toInt(),
            ink = 0xFFECE8DF.toInt(),
            muted = 0xFF9A958A.toInt(),
            hairline = 0xFF30343B.toInt(),
            accent = 0xFFFF8A5C.toInt(),
            onAccent = 0xFF2A0F04.toInt(),
            rest = 0xFF6F7CA8.toInt(),
            work = 0xFFC9A064.toInt(),
            isDark = true,
        )

        /** The watch: the dark palette on true black, which costs nothing on an OLED panel. */
        val Watch = Dark.copy(background = 0xFF000000.toInt(), surface = 0xFF14161A.toInt())

        fun of(night: Boolean): EmtPalette = if (night) Dark else Light
    }
}
