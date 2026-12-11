package org.earthmetrictime.app

import android.app.Application
import android.graphics.Color
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.earthmetrictime.EmtInstant
import org.earthmetrictime.app.data.Prefs
import org.earthmetrictime.app.data.Reminder
import org.earthmetrictime.app.ui.EmtTheme
import org.earthmetrictime.app.ui.LocalZone
import org.earthmetrictime.app.widget.EmtWidgets
import org.earthmetrictime.face.EmtClock
import org.earthmetrictime.face.LocalEmtClock
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.ZoneId

/**
 * Renders the real screens and widgets on the JVM (Robolectric native graphics + Roborazzi) at a
 * fixed instant, `2026@346.534`, as seen from New York. The PNGs are committed under
 * `apps/android/screenshots/phone/` so the app can be looked at without a device.
 *
 * Record with `tools/dgradle :app:recordRoborazziDebug`.
 */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w412dp-h915dp-420dpi")
class ScreenshotTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val app: Application = ApplicationProvider.getApplicationContext()
    private val now = EmtInstant.parse("2026@346.53412")
    private val zone = ZoneId.of("America/New_York")
    private val out = "../screenshots/phone"

    private fun screen(name: String, dark: Boolean, tab: Tab, before: () -> Unit = {}) {
        before()
        compose.setContent { Fixed(dark) { EmtApp(initialTab = tab) } }
        compose.onRoot().captureRoboImage("$out/$name.png")
    }

    @Composable
    private fun Fixed(dark: Boolean, content: @Composable () -> Unit) {
        CompositionLocalProvider(LocalEmtClock provides EmtClock.fixed(now), LocalZone provides zone) {
            EmtTheme(dark = dark, content = content)
        }
    }

    @Test fun clockLight() = screen("clock-light", false, Tab.CLOCK)
    @Test fun clockDark() = screen("clock-dark", true, Tab.CLOCK)
    @Test fun clockFiveDigits() = screen("clock-five-digits-dark", true, Tab.CLOCK) { Prefs(app).seconds = true }

    @Test
    @Config(qualifiers = "w915dp-h412dp-420dpi")
    fun clockLandscape() = screen("clock-landscape-light", false, Tab.CLOCK)

    @Test fun convertLight() = screen("convert-light", false, Tab.CONVERT)
    @Test fun convertDark() = screen("convert-dark", true, Tab.CONVERT)
    @Test fun myDayLight() = screen("my-day-light", false, Tab.DAY)
    @Test fun myDayDark() = screen("my-day-dark", true, Tab.DAY)
    @Test fun learnLight() = screen("learn-light", false, Tab.LEARN)

    private fun sampleReminders() {
        Prefs(app).reminders = listOf(
            Reminder(1, 600, "Stand-up call", true),
            Reminder(2, 750, "Tea", true),
            Reminder(3, 100, "Backups start", false),
        )
    }

    @Test fun remindersLight() = screen("reminders-light", false, Tab.REMIND) { sampleReminders() }
    @Test fun remindersDark() = screen("reminders-dark", true, Tab.REMIND) { sampleReminders() }

    /** TalkBack: the face reads as "five thirty-four E M T", the stamp as words. */
    @Test
    fun theClockScreenSpeaks() {
        compose.setContent { Fixed(false) { EmtApp() } }
        compose.onNodeWithContentDescription("five thirty-four E M T").assertIsDisplayed()
        compose.onNodeWithContentDescription("2026 at day 346, five thirty-four E M T").assertIsDisplayed()
        compose.onNodeWithContentDescription("Day dial: 53 percent of the day has elapsed").assertIsDisplayed()
        compose.onNodeWithContentDescription("Thursday, week 50, quarter 4").assertIsDisplayed()
    }

    // ---------- widgets ----------

    private fun widgets(name: String, night: Boolean) {
        RuntimeEnvironment.setQualifiers(if (night) "+night" else "+notnight")
        val activity = Robolectric.buildActivity(ComponentActivity::class.java).setup().get()
        val density = activity.resources.displayMetrics.density
        fun dp(v: Int) = (v * density).toInt()
        // A stand-in for a home screen: a wallpaper colour, a 2×2 clock and a 4×1 date.
        val column = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(if (night) Color.rgb(38, 44, 58) else Color.rgb(176, 190, 204))
            setPadding(dp(24), dp(24), dp(24), dp(24))
        }
        fun add(view: View, w: Int, h: Int) = column.addView(
            view, LinearLayout.LayoutParams(dp(w), dp(h)).apply { bottomMargin = dp(20) },
        )
        add(EmtWidgets.clockViews(activity, now, dp(150)).apply(activity, column), 162, 162)
        add(EmtWidgets.dateViews(activity, now).apply(activity, column), 330, 76)
        add(EmtWidgets.clockViews(activity, now, dp(80), precision = 2).apply(activity, column), 92, 92)
        val date = column.getChildAt(1)
        activity.setContentView(column, FrameLayout.LayoutParams(dp(378), dp(440)))
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        column.captureRoboImage("$out/$name.png")

        // The same rendering, at the sample reading .534, is what the launcher's "add widget" dialog
        // shows: the clock face as the widget layout's initial image, and the date widget as its
        // preview image on Android 11 and older. These files are regenerated here, never hand-made.
        if (System.getProperty("roborazzi.test.record") == "true") {
            val res = "src/main/res/drawable${if (night) "-night" else ""}-nodpi"
            val face = org.earthmetrictime.face.DialRenderer.bitmap(
                400, now.truncatedTo(3).nsOfDay, org.earthmetrictime.face.EmtPalette.of(night),
                org.earthmetrictime.face.DialSpec(stroke = 0.05f), readingPrecision = 3,
            )
            java.io.File("$res/widget_clock_sample.png").outputStream().use {
                face.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
            }
            date.captureRoboImage("$res/widget_date_sample.png")
        }
    }

    @Test fun widgetsLight() = widgets("widgets-light", night = false)
    @Test fun widgetsDark() = widgets("widgets-dark", night = true)
}
