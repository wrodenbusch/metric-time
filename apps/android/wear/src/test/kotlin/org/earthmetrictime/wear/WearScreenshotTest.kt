package com.earthmetrictime.wear

import android.graphics.Color
import android.widget.FrameLayout
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.tiles.renderer.TileRenderer
import com.earthmetrictime.EmtInstant
import com.earthmetrictime.face.EmtClock
import com.earthmetrictime.face.LocalEmtClock
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowLooper
import java.time.ZoneId
import java.util.concurrent.TimeUnit

/**
 * The watch app and the tile, rendered on the JVM at `2026@346.534` on a 227 dp round screen.
 * Record with `tools/dgradle :wear:recordRoborazziDebug`.
 */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w227dp-h227dp-small-notlong-round-watch-xhdpi-keyshidden-nonav")
class WearScreenshotTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val now = EmtInstant.parse("2026@346.53412")
    private val out = "../screenshots/wear"
    private val round = RoborazziOptions(recordOptions = RoborazziOptions.RecordOptions(applyDeviceCrop = true))

    @Test
    fun watchApp() {
        compose.setContent {
            CompositionLocalProvider(
                LocalEmtClock provides EmtClock.fixed(now),
                LocalWatchZone provides ZoneId.of("America/New_York"),
            ) { WatchApp() }
        }
        compose.onNodeWithContentDescription("five thirty-four E M T").assertIsDisplayed()
        compose.onRoot().captureRoboImage("$out/watch-app.png", roborazziOptions = round)
    }

    private fun tile(name: String, t: EmtInstant?) {
        val activity = Robolectric.buildActivity(ComponentActivity::class.java).setup().get()
        val parent = FrameLayout(activity).apply { setBackgroundColor(Color.BLACK) }
        activity.setContentView(parent)
        val layout = LayoutElementBuilders.Layout.Builder().setRoot(EmtTile.layout(activity, t)).build()
        val resources = ResourceBuilders.Resources.Builder().setVersion(EmtTile.RESOURCES_VERSION).build()
        val renderer = TileRenderer(activity, { it.run() }, { })
        val future = renderer.inflateAsync(layout, resources, parent)
        ShadowLooper.idleMainLooper()
        future.get(10, TimeUnit.SECONDS)
        ShadowLooper.idleMainLooper()
        parent.captureRoboImage("$out/$name.png", roborazziOptions = round)
    }

    @Test fun tile() = tile("tile", now)
    @Test fun tileFallback() = tile("tile-fallback", null)
}
