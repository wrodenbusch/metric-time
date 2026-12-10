package com.earthmetrictime.wear

import android.content.Context
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.degrees
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.LayoutElementBuilders.Arc
import androidx.wear.protolayout.LayoutElementBuilders.ArcLine
import androidx.wear.protolayout.LayoutElementBuilders.Box
import androidx.wear.protolayout.LayoutElementBuilders.Column
import androidx.wear.protolayout.LayoutElementBuilders.FontStyle
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import androidx.wear.protolayout.LayoutElementBuilders.SpanText
import androidx.wear.protolayout.LayoutElementBuilders.Spannable
import androidx.wear.protolayout.LayoutElementBuilders.Text
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.face.DialRenderer
import com.earthmetrictime.face.EmtPalette
import com.earthmetrictime.face.EmtSpeech
import com.earthmetrictime.face.EmtText
import com.google.common.util.concurrent.ListenableFuture

/**
 * The tile: the day ring, `.534`, the date and the weekday line.
 *
 * Like the complication it is a **timeline**: one layout per milliday for the next
 * [EmtTile.ENTRIES] millidays, each valid for exactly its 86.4 s, so the system swaps them at
 * the right moment without running this app. The tile is rebuilt every 20 minutes
 * (`freshnessIntervalMillis`) while it is in use. If the timeline ever runs out, the last entry —
 * which has no reading in it, only the word "emt" — is shown instead of a stale time.
 */
class EmtTileService : TileService() {
    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> =
        CallbackToFutureAdapter.getFuture { completer ->
            completer.set(EmtTile.tile(this, EmtInstant.now()))
            "emt tile"
        }

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest,
    ): ListenableFuture<ResourceBuilders.Resources> =
        CallbackToFutureAdapter.getFuture { completer ->
            completer.set(ResourceBuilders.Resources.Builder().setVersion(EmtTile.RESOURCES_VERSION).build())
            "emt tile resources"
        }
}

object EmtTile {
    const val RESOURCES_VERSION = "1"

    /** 30 millidays = 43.2 minutes of readings per build, refreshed every 20 minutes. */
    const val ENTRIES = 30
    const val FRESHNESS_MILLIS = 20 * 60 * 1000L

    private val palette = EmtPalette.Watch

    fun tile(context: Context, now: EmtInstant): TileBuilders.Tile {
        val first = now.truncatedTo(3)
        val timeline = TimelineBuilders.Timeline.Builder()
        for (i in 0 until ENTRIES) {
            val start = first.plusMillidays(i.toLong())
            timeline.addTimelineEntry(
                TimelineBuilders.TimelineEntry.Builder()
                    .setLayout(LayoutElementBuilders.Layout.Builder().setRoot(layout(context, start)).build())
                    .setValidity(
                        TimelineBuilders.TimeInterval.Builder()
                            .setStartMillis(start.toEpochMillis())
                            .setEndMillis(start.plusMillidays(1).toEpochMillis())
                            .build(),
                    )
                    .build(),
            )
        }
        // The default entry (no validity): used only when none of the timed ones applies.
        timeline.addTimelineEntry(
            TimelineBuilders.TimelineEntry.Builder()
                .setLayout(LayoutElementBuilders.Layout.Builder().setRoot(layout(context, null)).build())
                .build(),
        )
        return TileBuilders.Tile.Builder()
            .setResourcesVersion(RESOURCES_VERSION)
            .setFreshnessIntervalMillis(FRESHNESS_MILLIS)
            .setTileTimeline(timeline.build())
            .build()
    }

    private fun numerals(size: Float, color: Int, weight: Int = LayoutElementBuilders.FONT_WEIGHT_NORMAL) =
        FontStyle.Builder().setSize(sp(size)).setColor(argb(color)).setWeight(weight).build()

    /** The layout for the milliday starting at [t]; with null, the reading-less fallback. */
    fun layout(context: Context, t: EmtInstant?): LayoutElement {
        val open = ModifiersBuilders.Clickable.Builder()
            .setId("open")
            .setOnClick(
                ActionBuilders.LaunchAction.Builder()
                    .setAndroidActivity(
                        ActionBuilders.AndroidActivity.Builder()
                            .setPackageName(context.packageName)
                            .setClassName(WearActivity::class.java.name)
                            .build(),
                    )
                    .build(),
            )
            .build()
        val box = Box.Builder()
            .setWidth(expand())
            .setHeight(expand())
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .setPadding(ModifiersBuilders.Padding.Builder().setAll(dp(5f)).build())
                    .setClickable(open)
                    .setSemantics(
                        ModifiersBuilders.Semantics.Builder()
                            .setContentDescription(
                                if (t == null) context.getString(R.string.stale)
                                else EmtSpeech.stamp(t) + ", " + EmtText.dayLineShort(context, t),
                            )
                            .build(),
                    )
                    .build(),
            )

        // The day: a hairline ring all the way round.
        box.addContent(ring(0f, 360f, 4f, palette.hairline))
        if (t != null) {
            val sweep = 360f * DialRenderer.fraction(t.nsOfDay)
            // The day so far, then the ember point at its tip (a very short, thick, round-capped arc).
            if (sweep > 0f) box.addContent(ring(0f, sweep, 4f, palette.accent))
            box.addContent(ring(sweep - 0.5f, 1f, 10f, palette.background))
            box.addContent(ring(sweep - 0.05f, 0.1f, 7f, palette.accent))
        }

        val column = Column.Builder()
        if (t != null) {
            column.addContent(
                Spannable.Builder()
                    .addSpan(SpanText.Builder().setText(".").setFontStyle(numerals(46f, palette.accent)).build())
                    .addSpan(
                        SpanText.Builder().setText(t.formatClock().substring(1))
                            .setFontStyle(numerals(46f, palette.ink, LayoutElementBuilders.FONT_WEIGHT_NORMAL)).build(),
                    )
                    .build(),
            )
            column.addContent(Text.Builder().setText(t.formatDate()).setFontStyle(numerals(16f, palette.ink)).build())
            column.addContent(
                Text.Builder().setText(EmtText.dayLineShort(context, t)).setFontStyle(numerals(12f, palette.muted)).build(),
            )
        } else {
            column.addContent(Text.Builder().setText("emt").setFontStyle(numerals(24f, palette.muted)).build())
            column.addContent(
                Text.Builder().setText(context.getString(R.string.stale)).setFontStyle(numerals(12f, palette.muted)).build(),
            )
        }
        box.addContent(column.build())
        return box.build()
    }

    private fun ring(startDegrees: Float, lengthDegrees: Float, thicknessDp: Float, color: Int): LayoutElement =
        Arc.Builder()
            .setAnchorAngle(degrees(startDegrees))
            .setAnchorType(LayoutElementBuilders.ARC_ANCHOR_START)
            .addContent(
                ArcLine.Builder()
                    .setLength(degrees(lengthDegrees))
                    .setThickness(dp(thicknessDp))
                    .setColor(argb(color))
                    .setStrokeCap(LayoutElementBuilders.STROKE_CAP_ROUND)
                    .build(),
            )
            .build()
}
