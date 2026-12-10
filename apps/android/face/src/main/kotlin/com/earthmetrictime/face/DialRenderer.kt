package com.earthmetrictime.face

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import com.earthmetrictime.NS_PER_DAY
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** A stretch of the day drawn as a band inside the ring (sleep, work, …). May wrap past `.000`. */
data class DialArc(val startNsOfDay: Long, val endNsOfDay: Long, val color: Int)

/** What to draw besides the ring itself. */
data class DialSpec(
    /** The digits 0–9 at the decidays. */
    val numerals: Boolean = false,
    /** A fine tick at every centiday. */
    val minorTicks: Boolean = false,
    val arcs: List<DialArc> = emptyList(),
    /** Ring thickness as a fraction of the radius. */
    val stroke: Float = 0.045f,
    /** Ambient / low-power rendering: no filled arc, outline only. */
    val ambient: Boolean = false,
)

/**
 * Draws the day ring: the whole UTC day as one circle, `.000` at the top, running clockwise.
 * The part of the day that has elapsed is drawn in the accent (sun) and a sun disc marks now; ten
 * ticks mark the decidays.
 *
 * It draws on a plain [android.graphics.Canvas], so the phone (Compose), the widget (a bitmap in
 * RemoteViews) and the watch all get the identical face. Floating point is used here for pixel
 * geometry only; the instant itself stays an integer.
 */
object DialRenderer {
    private val lightFace: Typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)

    /** Fraction of the day, for geometry only. */
    fun fraction(nsOfDay: Long): Float = (nsOfDay.toDouble() / NS_PER_DAY.toDouble()).toFloat()

    fun draw(canvas: Canvas, cx: Float, cy: Float, radius: Float, nsOfDay: Long, palette: EmtPalette, spec: DialSpec = DialSpec()) {
        val w = radius * spec.stroke
        val dot = w * 1.15f
        val r = radius - dot * 1.7f          // leave room for the dot and its halo
        val oval = RectF(cx - r, cy - r, cx + r, cy + r)
        val f = fraction(nsOfDay)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)

        // The whole day: a hairline track.
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = w
        paint.strokeCap = Paint.Cap.BUTT
        paint.color = palette.hairline
        canvas.drawCircle(cx, cy, r, paint)

        // Bands for a person's own day, inside the ring.
        if (spec.arcs.isNotEmpty()) {
            val br = r - w * 2.1f
            val band = RectF(cx - br, cy - br, cx + br, cy + br)
            paint.strokeWidth = w * 1.5f
            paint.strokeCap = Paint.Cap.ROUND
            for (arc in spec.arcs) {
                val start = fraction(arc.startNsOfDay)
                var sweep = fraction(arc.endNsOfDay) - start
                if (sweep <= 0f) sweep += 1f
                paint.color = arc.color
                canvas.drawArc(band, -90f + 360f * start, 360f * sweep, false, paint)
            }
            paint.strokeCap = Paint.Cap.BUTT
        }

        // The day so far.
        if (!spec.ambient) {
            paint.strokeWidth = w
            paint.color = palette.accent
            canvas.drawArc(oval, -90f, 360f * f, false, paint)
        }

        // Ticks: ten decidays, optionally a hundred centidays.
        val tickInner = if (spec.arcs.isEmpty()) r - w * 2.4f else r - w * 4.2f
        paint.strokeCap = Paint.Cap.ROUND
        if (spec.minorTicks) {
            paint.strokeWidth = w * 0.22f
            paint.color = palette.hairline
            for (i in 0 until 100) {
                if (i % 10 == 0) continue
                val a = angle(i / 100f)
                line(canvas, cx, cy, r - w * 1.0f, r - w * 1.55f, a, paint)
            }
        }
        paint.strokeWidth = w * 0.34f
        paint.color = palette.faint
        // With bands present the ticks sit inside them rather than being drawn across them.
        val tickOuter = if (spec.arcs.isEmpty()) r - w * 1.0f else r - w * 3.3f
        for (i in 0 until 10) {
            val a = angle(i / 10f)
            line(canvas, cx, cy, tickOuter, tickInner + w * 0.6f, a, paint)
        }

        if (spec.numerals) {
            val text = Paint(Paint.ANTI_ALIAS_FLAG)
            text.typeface = lightFace
            text.textAlign = Paint.Align.CENTER
            text.textSize = radius * 0.105f
            text.color = palette.faint
            val nr = tickInner - radius * 0.055f
            val metrics = text.fontMetrics
            val dy = -(metrics.ascent + metrics.descent) / 2f
            for (i in 0 until 10) {
                val a = angle(i / 10f)
                canvas.drawText(i.toString(), cx + nr * cos(a), cy + nr * sin(a) + dy, text)
            }
        }

        // Now: the sun point, with a halo of background so it reads against the inked arc.
        val a = angle(f)
        val px = cx + r * cos(a)
        val py = cy + r * sin(a)
        paint.style = Paint.Style.FILL
        if (spec.ambient) {
            paint.color = palette.ink
            canvas.drawCircle(px, py, dot * 0.9f, paint)
        } else {
            paint.color = palette.background
            canvas.drawCircle(px, py, dot * 1.7f, paint)
            paint.color = palette.accent
            canvas.drawCircle(px, py, dot, paint)
        }
    }

    /**
     * Draws the clock-face reading (`.534`) centred on ([cx], [cy]): a sun-coloured point, then the
     * digits. Used where text cannot be laid out by the toolkit (the widget bitmap).
     */
    fun drawReading(canvas: Canvas, cx: Float, cy: Float, radius: Float, nsOfDay: Long, palette: EmtPalette, precision: Int = 3) {
        val digits = com.earthmetrictime.EmtInstant.formatClockOfDay(nsOfDay, precision).substring(1)
        val size = radius * (if (precision <= 3) 0.56f else 0.44f)
        val main = Paint(Paint.ANTI_ALIAS_FLAG)
        main.typeface = lightFace
        main.fontFeatureSettings = "tnum"
        main.textSize = size
        main.color = palette.ink
        // Digits beyond the third are half size and quieter: decimals of a milliday.
        val extra = Paint(main)
        extra.textSize = size / 2f
        extra.color = palette.muted
        val head = digits.take(3)
        val tail = digits.drop(3)
        // The point is a disc 0.15 of the digit size across, on the baseline, 0.05 clear of the digits.
        val disc = size * POINT_DIAMETER
        val gap = size * POINT_GAP
        val total = disc + gap + main.measureText(head) + extra.measureText(tail)
        val bounds = android.graphics.Rect()
        main.getTextBounds("0", 0, 1, bounds)
        val baseline = cy + bounds.height() / 2f
        // Centre the digits rather than the whole run, so the point hangs to the left of centre.
        val x = cx - total / 2f - (disc + gap) / 4f
        val dot = Paint(Paint.ANTI_ALIAS_FLAG)
        dot.color = palette.accent
        canvas.drawCircle(x + disc / 2f, baseline - disc / 2f, disc / 2f, dot)
        canvas.drawText(head, x + disc + gap, baseline, main)
        if (tail.isNotEmpty()) canvas.drawText(tail, x + disc + gap + main.measureText(head), baseline, extra)
    }

    /** The point of the reading: a disc this fraction of the digit size across (apps/apple/DESIGN.md). */
    const val POINT_DIAMETER = 0.15f

    /** The clear space between the point and the first digit, as a fraction of the digit size. */
    const val POINT_GAP = 0.05f

    /** A square bitmap of the ring, for surfaces that cannot run drawing code (app widgets). */
    fun bitmap(sizePx: Int, nsOfDay: Long, palette: EmtPalette, spec: DialSpec = DialSpec(), readingPrecision: Int = 0): Bitmap {
        val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        draw(canvas, sizePx / 2f, sizePx / 2f, sizePx / 2f, nsOfDay, palette, spec)
        if (readingPrecision > 0) {
            drawReading(canvas, sizePx / 2f, sizePx / 2f, sizePx / 2f, nsOfDay, palette, readingPrecision)
        }
        return bitmap
    }

    private fun angle(fraction: Float): Float = (-PI / 2 + 2 * PI * fraction).toFloat()

    private fun line(canvas: Canvas, cx: Float, cy: Float, r1: Float, r2: Float, a: Float, paint: Paint) {
        canvas.drawLine(cx + r1 * cos(a), cy + r1 * sin(a), cx + r2 * cos(a), cy + r2 * sin(a), paint)
    }
}
