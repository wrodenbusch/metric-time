package org.earthmetrictime.app.ui

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.earthmetrictime.app.R
import org.earthmetrictime.app.widget.ClockWidgetProvider
import org.earthmetrictime.app.widget.DateWidgetProvider
import org.earthmetrictime.face.LocalEmtClock

/** The short explainer. Its examples are the reading at the moment the screen was opened. */
@Composable
fun LearnScreen(modifier: Modifier = Modifier) {
    val clock = LocalEmtClock.current
    val t = remember { clock.now() }
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        ScreenTitle(stringResource(R.string.learn_title))
        Section(stringResource(R.string.learn_1_h), stringResource(R.string.learn_1_b))
        Section(stringResource(R.string.learn_2_h), stringResource(R.string.learn_2_b))
        Section(
            stringResource(R.string.learn_3_h),
            stringResource(
                R.string.learn_3_b,
                t.formatClock(), t.formatTime(), t.formatStamp(3),
                t.weekYear.toString(), t.day.toString(), t.formatStamp(5),
            ),
        )
        Section(stringResource(R.string.learn_4_h), stringResource(R.string.learn_4_b))
        Section(stringResource(R.string.learn_5_h), stringResource(R.string.learn_5_b))
        Section(stringResource(R.string.learn_6_h), stringResource(R.string.learn_6_b))
        Section(stringResource(R.string.learn_7_h), stringResource(R.string.learn_7_b))
        AddWidgets()
        Spacer(Modifier.height(4.dp))
    }
}

@Composable
private fun Section(heading: String, body: String) {
    Column {
        Text(
            heading,
            Modifier.semantics { heading() },
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.onBackground,
        )
        Spacer(Modifier.height(4.dp))
        Text(body, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** Offers to pin the widgets, on launchers that support it (the launcher shows its own confirmation). */
@Composable
private fun AddWidgets() {
    val context = LocalContext.current
    val manager = remember { AppWidgetManager.getInstance(context) }
    if (manager == null || !manager.isRequestPinAppWidgetSupported) return
    Column {
        Section(stringResource(R.string.widget_add_heading), stringResource(R.string.widget_add_body))
        Spacer(Modifier.height(8.dp))
        FilledTonalButton(onClick = {
            manager.requestPinAppWidget(ComponentName(context, ClockWidgetProvider::class.java), null, null)
        }) { Text(stringResource(R.string.widget_add_clock)) }
        Spacer(Modifier.height(4.dp))
        FilledTonalButton(onClick = {
            manager.requestPinAppWidget(ComponentName(context, DateWidgetProvider::class.java), null, null)
        }) { Text(stringResource(R.string.widget_add_date)) }
    }
}
