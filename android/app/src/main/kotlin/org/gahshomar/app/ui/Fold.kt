package org.gahshomar.app.ui

import android.app.Activity
import android.graphics.Rect
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.rememberTextMeasurer
import org.gahshomar.core.weekdayName
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import kotlinx.coroutines.flow.map
import org.gahshomar.shared.TourStep

/** A foldable's fold inside the window: [middle] is its distance from the window's left (a [vertical] fold) or top. */
data class Fold(val middle: Dp, val size: Dp, val vertical: Boolean, val halfOpen: Boolean) {
    /** Nothing is drawn this far on both sides of the middle. */
    val clear get() = maxOf(size, 24.dp) / 2
}

/** The fold the main screen, the tour and the dialogs keep free: one from top to bottom, or across when half open. */
val Fold.apart get() = vertical || halfOpen

val LocalFold = compositionLocalOf<Fold?> { null }

fun foldOf(bounds: Rect, vertical: Boolean, halfOpen: Boolean, density: Density) = with(density) {
    if (vertical) Fold(bounds.exactCenterX().toDp(), bounds.width().toDp(), true, halfOpen)
    else Fold(bounds.exactCenterY().toDp(), bounds.height().toDp(), false, halfOpen)
}

/** The window's fold, or null; it follows the device while it folds. */
@Composable
fun rememberFold(activity: Activity): Fold? {
    val density = LocalDensity.current
    val feature by remember(activity) {
        WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity).map { it.displayFeatures.filterIsInstance<FoldingFeature>().firstOrNull() }
    }.collectAsStateWithLifecycle(null)
    return feature?.let { foldOf(it.bounds, it.orientation == FoldingFeature.Orientation.VERTICAL, it.state == FoldingFeature.State.HALF_OPENED, density) }
}

/** With a vertical fold the two panes meet on it; these are the least they need there. */
private val MAIN_AT_FOLD = 296.dp
private val SIDE_AT_FOLD = 320.dp

/** The widths of the pane with the month and of the pane with the selected day at a vertical fold. */
fun Fold.panes(window: Dp, before: Dp, after: Dp, rtl: Boolean): Pair<Dp, Dp> {
    val left = middle - clear
    val right = window - middle - clear
    return if (rtl) (right - before) to (left - after) else (left - before) to (right - after)
}

/** False where one of the two panes would be too narrow: such a window shows one pane at a time. */
fun Fold.hasTwoPanes(window: Dp, rtl: Boolean) = panes(window, RAIL, 0.dp, rtl).let { (main, side) -> main >= MAIN_AT_FOLD && side >= SIDE_AT_FOLD }

/** Half open with the fold across, like a small laptop: the month and the selected day stand up, the controls,
 *  the pinned dates and the buttons lie flat. */
@Composable
internal fun Tabletop(s: AppState, snack: SnackbarHostState, fold: Fold) {
    val f = s.fmt
    Scaffold(snackbarHost = { SnackbarHost(snack) }) { pad ->
        val dir = LocalLayoutDirection.current
        val sides = PaddingValues(start = pad.calculateStartPadding(dir) + 12.dp, end = pad.calculateEndPadding(dir) + 12.dp)
        Column(Modifier.fillMaxSize().padding(sides).testTag("tabletop")) {
            Row(Modifier.fillMaxWidth().height(fold.middle - fold.clear).padding(top = pad.calculateTopPadding())) {
                BoxWithConstraints(Modifier.weight(1.4f).fillMaxHeight()) {
                    val weeks = s.grid().days.size / 7
                    // The row of weekday letters; Persian ones are higher.
                    val head = with(LocalDensity.current) {
                        rememberTextMeasurer().measure(s.grid().weekdays.joinToString("") { weekdayName(it, f.lang, true).take(1) }, MaterialTheme.typography.labelLarge).size.height.toDp()
                    } + 14.dp
                    val cell = ((maxHeight - head) / weeks).coerceAtLeast(44.dp)
                    Column(Modifier.verticalScroll(rememberScrollState())) {
                        MonthGridView(s, cellHeight = cell)
                    }
                }
                Spacer(Modifier.width(12.dp))
                SideColumn(s, Modifier.weight(1f).fillMaxHeight().padding(top = 8.dp), actions = false)
            }
            Spacer(Modifier.height(fold.clear * 2))
            Row(verticalAlignment = Alignment.CenterVertically) {
                MenuButton(s)
                CalendarSwitch(s, Modifier.weight(1f).padding(end = 12.dp))
                QuickNav(s, Modifier.weight(1.65f)) { Spacer(Modifier.width(8.dp)); TodayButton(s) }
            }
            Row(Modifier.weight(1f).padding(bottom = pad.calculateBottomPadding() + 8.dp)) {
                PinsCard(s, Modifier.weight(2f).fillMaxHeight()) {
                    PinnedList(s, board = true, modifier = Modifier.verticalScroll(rememberScrollState()))
                }
                Spacer(Modifier.width(16.dp))
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                    Text(f.wday(s.sel) + " " + f.long(s.sel, s.cal), Modifier.padding(vertical = 4.dp), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    PinButton(s)
                    FilledTonalButton(onClick = { s.newEvent() }, Modifier.tourTarget(s, TourStep.New)) {
                        Icon(Icons.Filled.Add, null, Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text(f.t.editorNew)
                    }
                    ExportButton(s)
                }
            }
        }
    }
}
