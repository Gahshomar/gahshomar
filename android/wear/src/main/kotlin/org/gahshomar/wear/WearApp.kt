package org.gahshomar.wear

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.AppScaffold
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.TimeText
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import androidx.wear.compose.material3.timeTextCurvedText
import androidx.wear.compose.material3.ColorScheme
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.dynamicColorScheme
import androidx.wear.compose.navigation.SwipeDismissableNavHost
import androidx.wear.compose.navigation.composable
import androidx.wear.compose.navigation.rememberSwipeDismissableNavController
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.today

class WearActivity : ComponentActivity() {
    /** The day on screen: read again on every resume, at midnight, and when the clock or the time zone is changed. */
    private var day by mutableStateOf(today())
    private val handler = Handler(Looper.getMainLooper())
    private val atMidnight = Runnable { readDay() }
    private val clockChanged = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = readDay()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { WearApp(Store.get(this), day) }
    }

    /** Reads the day and waits for the next midnight, counted from the clock as it is now. */
    private fun readDay() {
        day = today()
        handler.removeCallbacks(atMidnight)
        handler.postDelayed(atMidnight, millisToMidnight())
    }

    override fun onStart() {
        super.onStart()
        // The system's own midnight notice too: the timer above stands still while the watch sleeps.
        val changes = IntentFilter().apply {
            addAction(Intent.ACTION_DATE_CHANGED); addAction(Intent.ACTION_TIME_CHANGED); addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }
        ContextCompat.registerReceiver(this, clockChanged, changes, ContextCompat.RECEIVER_NOT_EXPORTED)
        readDay()
    }

    override fun onResume() {
        super.onResume()
        readDay()
        pullPhoneState(this)
    }

    override fun onStop() {
        super.onStop()
        unregisterReceiver(clockChanged)
        handler.removeCallbacks(atMidnight)
    }
}

@Composable
fun WearTheme(rtl: Boolean, content: @Composable () -> Unit) {
    val context = LocalContext.current
    MaterialTheme(colorScheme = dynamicColorScheme(context) ?: ColorScheme()) {
        CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr, content = content)
    }
}

/** The clock at the top, in the UI language's digits. */
@Composable
fun WearTimeText(fmt: Fmt) = TimeText { time -> timeTextCurvedText(fmt.digits(time)) }

/** Today and Coming up first; the edge button opens the converter on today, a row on its date. */
@Composable
fun WearApp(store: Store, day: String = today(), start: String = "today") {
    val rev by store.rev.collectAsState()
    val prefs = remember(rev) { store.prefs }
    val fmt = remember(prefs) { Fmt(prefs.lang, prefs.names) }
    WearTheme(prefs.lang == Lang.FA) {
        // The clock in the UI language's digits (Persian digits in Persian).
        AppScaffold(timeText = { WearTimeText(fmt) }) {
            val nav = rememberSwipeDismissableNavController()
            // Read inside the screens: a screen that is already open has to see the new day too.
            val now by rememberUpdatedState(day)
            SwipeDismissableNavHost(navController = nav, startDestination = start) {
                composable("today") { TodayScreen(store, fmt, now, rev) { nav.navigate("convert/$it") } }
                composable("convert/{date}") { ConverterScreen(fmt, it.arguments?.getString("date") ?: now, now) }
            }
        }
    }
}

@Composable
fun TodayScreen(store: Store, fmt: Fmt, day: String, rev: Int, convert: (String) -> Unit) {
    val state = rememberTransformingLazyColumnState()
    val spec = rememberTransformationSpec()
    val items = remember(rev, day) { store.book.comingUp(day, store.prefs.occasions).take(8) }
    val ymd = ymdOf(day, CalendarKind.PERSIAN)
    ScreenScaffold(
        scrollState = state,
        edgeButton = { EdgeButton(onClick = { convert(day) }, buttonSize = EdgeButtonSize.Small) { Text(fmt.t.convert) } },
    ) { padding ->
        TransformingLazyColumn(state = state, contentPadding = padding, modifier = Modifier.fillMaxSize()) {
            // The first screen is the Persian date alone, centred (canvas board: "scroll for Coming
            // up"): the list starts below it, so nothing sits half under the round edge at rest.
            item {
                val screen = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp.dp
                Column(
                    Modifier.fillMaxWidth().height(screen - padding.calculateTopPadding()),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
                ) {
                    Text(fmt.wday(day), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
                    // "31 Ordibehesht" stays whole on one line: smaller letters on a small watch or with large text.
                    BasicText(
                        fmt.dm(day, CalendarKind.PERSIAN), Modifier.padding(horizontal = 14.dp), maxLines = 1, softWrap = false,
                        style = MaterialTheme.typography.displaySmall.copy(color = MaterialTheme.colorScheme.onBackground, textAlign = TextAlign.Center),
                        autoSize = TextAutoSize.StepBased(minFontSize = 14.sp, maxFontSize = MaterialTheme.typography.displaySmall.fontSize, stepSize = 0.5.sp),
                    )
                    Text(fmt.num(ymd.year), style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            // A plain title rather than ListHeader, whose tall padding pushed the first row onto the round edge.
            item { Text(fmt.t.comingUp, style = MaterialTheme.typography.titleSmall, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(top = 6.dp, bottom = 4.dp)) }
            if (items.isEmpty()) {
                item { Text(fmt.t.nothingComingUp, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth()) }
            }
            items.forEach { i ->
                item {
                    // Two lines, and Wear's own edge transformation: rows shrink as they scroll
                    // past the round edge instead of being cut by it.
                    Button(
                        onClick = { convert(i.date) },
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                        transformation = SurfaceTransformation(spec),
                        colors = ButtonDefaults.filledTonalButtonColors(),
                        icon = { Box(Modifier.size(8.dp).clip(CircleShape).background(Color(itemColor(i.kind)))) },
                        secondaryLabel = {
                            Text(fmt.dm(i.date, CalendarKind.PERSIAN) + fmt.sep + fmt.countdownShort(day, i.date))
                        },
                        // Names and dates wrap, never cut with "…" (rule no-overlap-any-width).
                        label = { Text(fmt.itemTitle(i, store.book)) },
                    )
                }
            }
        }
    }
}
