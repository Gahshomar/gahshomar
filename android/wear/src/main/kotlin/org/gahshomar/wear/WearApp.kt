package org.gahshomar.wear

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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
import org.gahshomar.core.Month
import org.gahshomar.core.makeMonth
import org.gahshomar.core.monthOf
import org.gahshomar.core.nextMonth
import org.gahshomar.core.prevMonth
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.mainCalendar
import org.gahshomar.shared.today
import kotlin.math.abs

class WearActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { WearApp(Store.get(this)) }
    }

    override fun onResume() {
        super.onResume()
        pullPhoneState(this)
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

/** Today and Coming up first; the edge button opens the month. */
@Composable
fun WearApp(store: Store, day: String = today(), start: String = "today") {
    val rev by store.rev.collectAsState()
    val prefs = remember(rev) { store.prefs }
    val fmt = remember(prefs) { Fmt(prefs.lang, prefs.names) }
    WearTheme(prefs.lang == Lang.FA) {
        // The clock in the UI language's digits (Persian digits in Persian).
        AppScaffold(timeText = { WearTimeText(fmt) }) {
            val nav = rememberSwipeDismissableNavController()
            SwipeDismissableNavHost(navController = nav, startDestination = start) {
                composable("today") { TodayScreen(store, fmt, day, rev) { nav.navigate("month") } }
                composable("month") { MonthScreen(store, fmt, day, mainCalendar(prefs.lang), rev) }
            }
        }
    }
}

@Composable
fun TodayScreen(store: Store, fmt: Fmt, day: String, rev: Int, openMonth: () -> Unit) {
    val state = rememberTransformingLazyColumnState()
    val spec = rememberTransformationSpec()
    val items = remember(rev, day) { store.book.comingUp(day, store.prefs.occasions).take(8) }
    val ymd = ymdOf(day, CalendarKind.PERSIAN)
    ScreenScaffold(
        scrollState = state,
        edgeButton = { EdgeButton(onClick = openMonth, buttonSize = EdgeButtonSize.Small) { Text(fmt.t.widgetMonth) } },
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
                    Text(fmt.dm(day, CalendarKind.PERSIAN), style = MaterialTheme.typography.displaySmall, textAlign = TextAlign.Center)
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
                        onClick = openMonth,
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

/**
 * The month in the UI language's own calendar. The title switches to the 12 months of the year
 * (3x4); the crown or bezel moves a month at a time, or a year at a time in the months view.
 */
@Composable
fun MonthScreen(store: Store, fmt: Fmt, day: String, cal: CalendarKind, rev: Int, startInMonths: Boolean = false) {
    var view by remember(cal) { mutableStateOf(monthOf(cal, day)) }
    var months by remember { mutableStateOf(startInMonths) }
    val focus = remember { FocusRequester() }
    var spin by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Unit) { focus.requestFocus() }
    ScreenScaffold {
        Column(
            Modifier.fillMaxSize()
                .onRotaryScrollEvent {
                    spin += it.verticalScrollPixels
                    if (abs(spin) > 60f) {
                        val fwd = spin > 0
                        spin = 0f
                        view = if (months) makeMonth(cal, view.year + if (fwd) 1 else -1, view.month)
                        else if (fwd) nextMonth(view) else prevMonth(view)
                    }
                    true
                }
                .focusRequester(focus)
                .focusable()
                .padding(top = 22.dp, bottom = 8.dp, start = 22.dp, end = 22.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val title = if (months) fmt.num(view.year) else fmt.monthTitle(view)
            Text(
                title + " ⌄",
                // Near the top of a small round screen there is less width for "September 2026".
                style = MaterialTheme.typography.titleSmall.let { if (LocalConfiguration.current.screenWidthDp < 210) it.copy(fontSize = 12.sp, letterSpacing = 0.sp) else it },
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.clip(RoundedCornerShape(12.dp)).clickable { months = !months }.padding(horizontal = 4.dp, vertical = 2.dp)
                    .semantics { contentDescription = if (months) fmt.t.months else title },
            )
            Spacer(Modifier.height(4.dp))
            if (months) {
                MonthsOfYear(fmt, view, Modifier.weight(1f, fill = false)) { view = it; months = false }
                Spacer(Modifier.height(6.dp))
                Text(
                    fmt.t.today,
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onPrimary,
                    modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.primary)
                        .clickable { view = monthOf(cal, day); months = false }.padding(horizontal = 16.dp, vertical = 4.dp),
                )
            } else {
                Grid(store, fmt, view, day, rev)
            }
        }
    }
}

/** The rows share the height left above Today, so Today is never cut on a small watch. */
@Composable
private fun MonthsOfYear(fmt: Fmt, view: Month, modifier: Modifier, pick: (Month) -> Unit) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        for (r in 0 until 4) {
            Row(Modifier.fillMaxWidth().weight(1f, fill = false), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                for (c in 0 until 3) {
                    val m = r * 3 + c + 1
                    val sel = m == view.month.toInt()
                    val name = fmt.monthName(view.calendar, m).let { if (fmt.lang == Lang.EN) it.take(3) else it }
                    Box(
                        Modifier.weight(1f).heightIn(max = 28.dp).fillMaxHeight().clip(RoundedCornerShape(14.dp))
                            .background(if (sel) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceContainer)
                            .clickable { pick(makeMonth(view.calendar, view.year, m.toUByte())) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(name, fontSize = 11.sp, maxLines = 1, color = if (sel) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface)
                    }
                }
            }
        }
    }
}

/** Room above the first week: the clock, the title and the weekday letters. */
private const val WEEKS_TOP = 74f

/**
 * One day's width and height: the largest at which the outer days of the last week stay inside the
 * round screen. Small watches and months of six weeks get slightly smaller days.
 */
internal fun dayCell(screen: Float, weeks: Int): Pair<Float, Float> {
    val r = screen / 2
    val full = (screen - 44) / 7
    val scale = (100 downTo 60).map { it / 100f }.firstOrNull { k ->
        val x = 3 * full * k + 7 // the outer day's text
        val y = WEEKS_TOP + (weeks - 0.5f) * 22 * k + 10 - r
        x * x + y * y <= r * r
    } ?: 0.6f
    return full * scale to 22 * scale
}

@Composable
private fun Grid(store: Store, fmt: Fmt, view: Month, day: String, rev: Int) {
    val grid = remember(view, rev, day) { store.book.monthGrid(view, store.prefs.week, day, store.prefs.occasions) }
    val (w, h) = dayCell(LocalConfiguration.current.screenWidthDp.toFloat(), grid.days.size / 7)
    Column(Modifier.width((w * 7).dp)) {
        Row(Modifier.fillMaxWidth()) {
            grid.weekdays.forEach { w ->
                Text(
                    org.gahshomar.core.weekdayName(w, fmt.lang, true).take(1),
                    fontSize = 10.sp, textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f),
                )
            }
        }
        grid.days.chunked(7).forEach { week ->
            Row(Modifier.fillMaxWidth()) {
                week.forEach { d ->
                    Box(Modifier.weight(1f).height(h.dp), contentAlignment = Alignment.Center) {
                        if (d.inMonth) {
                            val bg = if (d.isToday) MaterialTheme.colorScheme.primary else Color.Transparent
                            Box(Modifier.requiredSize((h - 1).dp).background(bg, CircleShape), contentAlignment = Alignment.Center) {
                                Text(
                                    fmt.num(d.dayOfMonth.toInt()), modifier = Modifier.wrapContentHeight(unbounded = true), fontSize = 11.sp,
                                    fontWeight = if (d.isToday) FontWeight.Bold else FontWeight.Normal,
                                    color = if (d.isToday) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface,
                                )
                            }
                            if (d.hasEvents || d.hasOccasions) {
                                Box(
                                    Modifier.align(Alignment.BottomCenter).size(3.dp).clip(CircleShape)
                                        .background(Color(if (d.hasEvents) org.gahshomar.shared.EVENT_COLOR else org.gahshomar.shared.OCCASION_COLOR)),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
