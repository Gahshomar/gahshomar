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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.AppScaffold
import androidx.wear.compose.material3.ColorScheme
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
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

/** Today and Coming up first; the edge button opens the month. */
@Composable
fun WearApp(store: Store, day: String = today(), start: String = "today") {
    val rev by store.rev.collectAsState()
    val prefs = remember(rev) { store.prefs }
    val fmt = remember(prefs) { Fmt(prefs.lang, prefs.names) }
    WearTheme(prefs.lang == Lang.FA) {
        AppScaffold {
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
    val items = remember(rev, day) { store.book.comingUp(day, store.prefs.occasions).take(8) }
    val ymd = ymdOf(day, CalendarKind.PERSIAN)
    // Rows shrink and narrow as they near the round edge (Wear's list morphing), so the edge never cuts one.
    val spec = rememberTransformationSpec()
    val screenH = LocalConfiguration.current.screenHeightDp
    ScreenScaffold(
        scrollState = state,
        edgeButton = { EdgeButton(onClick = openMonth, buttonSize = EdgeButtonSize.Small) { Text(fmt.t.widgetMonth) } },
    ) { padding ->
        TransformingLazyColumn(state = state, contentPadding = padding, modifier = Modifier.fillMaxSize()) {
            item {
                // Persian script needs taller lines: the year shares the date's line, so the first
                // screen has the same height in both languages.
                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(fmt.wday(day), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
                    if (fmt.rtl) {
                        Text(fmt.dm(day, CalendarKind.PERSIAN) + " " + fmt.num(ymd.year), style = MaterialTheme.typography.displaySmall, textAlign = TextAlign.Center)
                    } else {
                        Text(fmt.dm(day, CalendarKind.PERSIAN), style = MaterialTheme.typography.displaySmall, textAlign = TextAlign.Center)
                        Text(fmt.num(ymd.year), style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
            item { ListHeader(Modifier.fillMaxWidth().transformedHeight(this, spec), transformation = SurfaceTransformation(spec)) { Text(fmt.t.comingUp) } }
            if (items.isEmpty()) {
                item { Text(fmt.t.nothingComingUp, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth()) }
            }
            items.forEachIndexed { n, i ->
                item {
                    Row(
                        Modifier.fillMaxWidth().transformedHeight(this, spec)
                            .graphicsLayer { with(spec) { applyContainerTransformation(scrollProgress) } }
                            .padding(horizontal = 6.dp).clip(RoundedCornerShape(24.dp)).background(MaterialTheme.colorScheme.surfaceContainer).padding(horizontal = 14.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(8.dp).clip(CircleShape).background(Color(itemColor(i.kind))))
                        Spacer(Modifier.width(8.dp))
                        Text(fmt.itemTitle(i, store.book), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
                        Spacer(Modifier.width(6.dp))
                        Text(fmt.countdownShort(day, i.date), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                // Room after the next item, so at rest the first screen ends with it and the round
                // edge cuts nothing; the later ones come into view as the list scrolls.
                if (n == 0 && items.size > 1) item { Spacer(Modifier.height((screenH * 0.2f).dp)) }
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
                .padding(top = 22.dp, bottom = 14.dp, start = 22.dp, end = 22.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val title = if (months) fmt.num(view.year) else fmt.monthTitle(view)
            Text(
                title + " ⌄",
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.clip(RoundedCornerShape(12.dp)).clickable { months = !months }.padding(horizontal = 8.dp, vertical = 2.dp)
                    .semantics { contentDescription = if (months) fmt.t.months else title },
            )
            Spacer(Modifier.height(4.dp))
            if (months) {
                MonthsOfYear(fmt, view) { view = it; months = false }
                Spacer(Modifier.height(6.dp))
                Text(
                    fmt.t.today,
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onPrimary,
                    modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.primary)
                        .clickable { view = monthOf(cal, day); months = false }.padding(horizontal = 16.dp, vertical = 6.dp),
                )
            } else {
                Grid(store, fmt, view, day, rev)
            }
        }
    }
}

@Composable
private fun MonthsOfYear(fmt: Fmt, view: Month, pick: (Month) -> Unit) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        for (r in 0 until 4) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                for (c in 0 until 3) {
                    val m = r * 3 + c + 1
                    val sel = m == view.month.toInt()
                    val name = fmt.monthName(view.calendar, m).let { if (fmt.lang == Lang.EN) it.take(3) else it }
                    Box(
                        Modifier.weight(1f).height(28.dp).clip(RoundedCornerShape(14.dp))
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

@Composable
private fun Grid(store: Store, fmt: Fmt, view: Month, day: String, rev: Int) {
    val grid = remember(view, rev, day) { store.book.monthGrid(view, store.prefs.week, day, store.prefs.occasions) }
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
                Box(Modifier.weight(1f).height(22.dp), contentAlignment = Alignment.Center) {
                    if (d.inMonth) {
                        val bg = if (d.isToday) MaterialTheme.colorScheme.primary else Color.Transparent
                        Box(Modifier.size(21.dp).clip(CircleShape).background(bg), contentAlignment = Alignment.Center) {
                            Text(
                                fmt.num(d.dayOfMonth.toInt()), fontSize = 11.sp,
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
