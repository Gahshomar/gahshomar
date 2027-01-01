package org.gahshomar.app.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.togetherWith
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.ArrowDropUp
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalIconToggleButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.layout.layout
import kotlin.math.roundToInt
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.GridDay
import org.gahshomar.core.Item
import org.gahshomar.core.ItemKind
import org.gahshomar.core.Month
import org.gahshomar.core.daysBetween
import org.gahshomar.core.makeMonth
import org.gahshomar.core.monthWithYear
import org.gahshomar.core.weekdayName
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.TourStep
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.other

val EventDotColor get() = Color(org.gahshomar.shared.EVENT_COLOR)
val OccasionDotColor get() = Color(org.gahshomar.shared.OCCASION_COLOR)
fun dotColor(k: ItemKind) = Color(itemColor(k))

/** Persian / Gregorian: one tap switches the calendar of the month. */
@Composable
fun CalendarSwitch(s: AppState, modifier: Modifier = Modifier) {
    val f = s.fmt
    // When the row is narrow for the text size, the check mark goes so "Gregorian" fits whole.
    val scale = androidx.compose.ui.platform.LocalDensity.current.fontScale
    androidx.compose.foundation.layout.BoxWithConstraints(modifier) {
    val roomy = maxWidth.value / scale >= 250f
    // The labels step down to 10 sp. Where even that is wider than half the switch (the largest text, in a
    // narrow pane with Today beside the switch), the smallest size is the one at which "Gregorian" is whole.
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val label = MaterialTheme.typography.labelLarge
    val names = listOf(CalendarKind.PERSIAN, CalendarKind.GREGORIAN).map { f.calName(it) }
    val half = with(LocalDensity.current) { (maxWidth / 2 - SWITCH_PADDING * 2).toPx() }
    val smallest = remember(measurer, label, names, half, roomy) {
        fun fits(size: Float) = names.all { measurer.measure(it, label.copy(fontSize = size.sp), softWrap = false, maxLines = 1).size.width <= half }
        var size = SWITCH_SMALLEST
        if (!roomy) while (size > 1f && !fits(size)) size -= 0.25f
        size.sp
    }
    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().tourTarget(s, TourStep.Calendar)) {
        listOf(CalendarKind.PERSIAN, CalendarKind.GREGORIAN).forEachIndexed { i, c ->
            SegmentedButton(
                selected = s.cal == c,
                onClick = { s.setCalendar(c) },
                shape = SegmentedButtonDefaults.itemShape(i, 2),
                icon = { if (roomy) SegmentedButtonDefaults.Icon(s.cal == c) },
                contentPadding = if (roomy) SegmentedButtonDefaults.ContentPadding else androidx.compose.foundation.layout.PaddingValues(horizontal = SWITCH_PADDING),
            ) {
                // Large text on a small phone: the label steps down a little rather than being cut.
                Text(
                    f.calName(c), maxLines = 1, softWrap = false,
                    autoSize = androidx.compose.foundation.text.TextAutoSize.StepBased(minFontSize = smallest, maxFontSize = MaterialTheme.typography.labelLarge.fontSize),
                )
            }
        }
    }
    }
}

/** The smallest size of the calendar switch's labels, in sp, where they fit at it. */
private const val SWITCH_SMALLEST = 10f

/** The room beside a label of the calendar switch in a narrow row. */
private val SWITCH_PADDING = 6.dp

/** The largest text size the day number of the "today" icon follows: beyond it two digits leave the page. */
private const val TODAY_GLYPH_LARGEST = 1.3f

/** The "today" icon: a small calendar page with today's day number. */
@Composable
fun TodayGlyph(s: AppState, size: Dp = 22.dp) {
    val n = ymdOf(s.today, s.cal).day.toInt()
    Box(
        Modifier.size(size).border(2.dp, MaterialTheme.colorScheme.onSurfaceVariant, RoundedCornerShape(4.dp)),
        contentAlignment = Alignment.Center,
    ) {
        // Part of an icon: the number grows with the text size as far as the page has room (1.3)
        // and no further. At Android's largest text (2.0) it was cut.
        val d = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides if (d.fontScale > TODAY_GLYPH_LARGEST) Density(d.density, TODAY_GLYPH_LARGEST) else d) {
            Text(s.fmt.num(n), Modifier.testTag("today-number"), fontSize = (size.value * 0.48f).sp, fontWeight = FontWeight.Bold, lineHeight = (size.value * 0.5f).sp)
        }
    }
}

@Composable
fun TodayIconButton(s: AppState) {
    IconButton(onClick = { s.goToday() }, modifier = Modifier.tourTarget(s, TourStep.Today)) {
        Box(Modifier.semantics { contentDescription = s.fmt.t.today }) { TodayGlyph(s) }
    }
}

@Composable
fun TodayButton(s: AppState) {
    OutlinedButton(onClick = { s.goToday() }, modifier = Modifier.tourTarget(s, TourStep.Today)) {
        TodayGlyph(s, 20.dp)
        Spacer(Modifier.width(8.dp))
        Text(s.fmt.t.today)
    }
}

/** Month ⌄ and Year ⌄ (separate one-tap menus), then previous and next month. [narrowArrows]: a little
 *  closer together, for the narrow pane beside a fold. */
@Composable
fun QuickNav(s: AppState, modifier: Modifier = Modifier, narrowArrows: Boolean = false, trailing: @Composable () -> Unit = {}) {
    val f = s.fmt
    var monthOpen by remember { mutableStateOf(false) }
    var yearOpen by remember { mutableStateOf(false) }
    Row(modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        // Wraps the arrows onto a second line rather than squashing a control when the width or
        // the text size runs out.
        FlowRow(
            Modifier.weight(1f).tourTarget(s, TourStep.Month),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Box {
                FilterChip(
                    selected = monthOpen, onClick = { monthOpen = true },
                    label = { Text(f.monthName(s.view.calendar, s.view.month.toInt()), style = MaterialTheme.typography.titleSmall, maxLines = 1) },
                    trailingIcon = { Icon(if (monthOpen) Icons.Filled.ArrowDropUp else Icons.Filled.ArrowDropDown, null) },
                    modifier = Modifier.heightIn(min = 40.dp).semantics { contentDescription = f.t.month + ": " + f.monthTitle(s.view) },
                )
                MonthGridMenu(
                    open = monthOpen, dismiss = { monthOpen = false }, f = f, calendar = s.view.calendar, year = s.view.year,
                    selected = s.view.month.toInt(),
                ) { m ->
                    // A month or a year outside the core's range changes nothing (the core throws there).
                    runCatching { makeMonth(s.view.calendar, s.view.year, m.toUByte()) }.onSuccess { s.showMonth(it) }
                    monthOpen = false
                }
            }
            Spacer(Modifier.width(8.dp))
            Box {
                FilterChip(
                    selected = yearOpen, onClick = { yearOpen = true },
                    label = { Text(f.num(s.view.year), style = MaterialTheme.typography.titleSmall, maxLines = 1) },
                    trailingIcon = { Icon(if (yearOpen) Icons.Filled.ArrowDropUp else Icons.Filled.ArrowDropDown, null) },
                    modifier = Modifier.heightIn(min = 40.dp).semantics { contentDescription = f.t.year + ": " + f.num(s.view.year) },
                )
                YearMenu(yearOpen, { yearOpen = false }, f, s.view.year) { y ->
                    runCatching { monthWithYear(s.view, y) }.onSuccess { s.showMonth(it) }
                    yearOpen = false
                }
            }
            val arrow = if (narrowArrows) Modifier.width(40.dp) else Modifier
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { s.prev() }, arrow) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, f.t.previousMonth) }
                IconButton(onClick = { s.next() }, arrow) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, f.t.nextMonth) }
            }
        }
        trailing()
    }
}

/** The twelve months as a 3×4 grid (never a long list), the current one filled. */
@Composable
fun MonthGridMenu(open: Boolean, dismiss: () -> Unit, f: Fmt, calendar: CalendarKind, year: Int, selected: Int, pick: (Int) -> Unit) {
    DropdownMenu(expanded = open, onDismissRequest = dismiss) {
        MonthGrid12(f, calendar, selected, pick)
    }
}

/** All twelve names in one size: the usual one, or with large text the largest at which the longest
 *  name ("Ordibehesht", «اردیبهشت», "September") still stands whole in its cell. */
@Composable
fun MonthGrid12(f: Fmt, calendar: CalendarKind, selected: Int, pick: (Int) -> Unit) {
    // A set width and not a measured one: a menu asks its content how wide it would like to be.
    val width = 312.dp
    val edge = 8.dp
    val gap = 4.dp
    val high = 44.dp
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val usual = MaterialTheme.typography.labelLarge
    val names = (1..12).map { f.monthName(calendar, it) }
    val style = remember(names, usual, density) {
        // A little clear of the cell's round ends.
        val room = with(density) { ((width - edge * 2 - gap * 2) / 3 - 8.dp).toPx() }
        val tall = with(density) { high.toPx() }
        fun at(k: Float) = if (k < 1f) usual.copy(fontSize = usual.fontSize * k, lineHeight = usual.lineHeight * k) else usual
        /** How much of its cell the name that needs most takes at this size: over 1 does not fit. */
        fun need(k: Float) = names.maxOf { measurer.measure(it, at(k), softWrap = false, maxLines = 1).size.let { s -> maxOf(s.width / room, s.height / tall) } }
        var k = minOf(1f, 1f / need(1f))
        // Letters do not shrink exactly in step with the size.
        while (k > 0.3f && need(k) > 1f) k *= 0.98f
        at(k)
    }
    Column(Modifier.width(width).padding(horizontal = edge), verticalArrangement = Arrangement.spacedBy(gap)) {
        for (r in 0 until 4) {
            Row(horizontalArrangement = Arrangement.spacedBy(gap)) {
                for (c in 0 until 3) {
                    val m = r * 3 + c + 1
                    val on = m == selected
                    Box(
                        Modifier.weight(1f).height(high).clip(CircleShape)
                            .background(if (on) MaterialTheme.colorScheme.primary else Color.Transparent)
                            .clickable(role = Role.Button) { pick(m) }
                            .semantics { this.selected = on },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            names[m - 1], maxLines = 1, softWrap = false, style = style,
                            color = if (on) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface,
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun YearMenu(open: Boolean, dismiss: () -> Unit, f: Fmt, year: Int, pick: (Int) -> Unit) {
    DropdownMenu(expanded = open, onDismissRequest = dismiss, modifier = Modifier.heightIn(max = 480.dp)) {
        val years = (year - 60)..(year + 60)
        val st = rememberLazyListState(initialFirstVisibleItemIndex = 60 - 4)
        LazyColumn(Modifier.width(150.dp).height(472.dp), state = st) {
            itemsIndexed(years.toList()) { _, y ->
                DropdownMenuItem(
                    text = { Text(f.num(y)) },
                    onClick = { pick(y) },
                    leadingIcon = { if (y == year) Icon(Icons.Filled.Check, null) else Spacer(Modifier.size(24.dp)) },
                    modifier = if (y == year) Modifier.background(MaterialTheme.colorScheme.secondaryContainer) else Modifier,
                )
            }
        }
    }
}

/** The month grid: weekday letters, then the days; today ringed, the selected day filled,
 *  dots for events and occasions. Swipe sideways (in reading direction) for other months.
 *  [tapPins]: a tap also pins or unpins the day (the phone's Pinned tab). [less]: by how many pixels the
 *  weeks are cut, down to the selected day's week alone. */
@Composable
fun MonthGridView(s: AppState, cellHeight: Dp = 46.dp, modifier: Modifier = Modifier, tapPins: Boolean = false, less: (() -> Float)? = null) {
    // A week is never lower than a day number's line: at the largest text the low weeks of a short window cut the numbers.
    @Suppress("NAME_SHADOWING")
    val cellHeight = maxOf(cellHeight, with(LocalDensity.current) { MaterialTheme.typography.bodyLarge.lineHeight.toDp() })
    @Suppress("UNUSED_VARIABLE") val r = s.rev
    val f = s.fmt
    val grid = s.grid()
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val threshold = with(LocalDensity.current) { 64.dp.toPx() }
    Column(
        modifier.tourTarget(s, TourStep.Grid).pointerInput(rtl) {
            var dx = 0f
            detectHorizontalDragGestures(
                onDragStart = { dx = 0f },
                onDragEnd = {
                    // Content follows the finger: in left-to-right text the next month comes from the right.
                    if (dx < -threshold) { if (rtl) s.prev() else s.next() }
                    if (dx > threshold) { if (rtl) s.next() else s.prev() }
                },
            ) { _, d -> dx += d }
        },
    ) {
        Row(Modifier.fillMaxWidth()) {
            grid.weekdays.forEach { w ->
                Text(
                    weekdayName(w, f.lang, true).take(1), Modifier.weight(1f).padding(vertical = 6.dp), textAlign = TextAlign.Center,
                    style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurface,
                )
            }
        }
        AnimatedContent(
            targetState = grid,
            transitionSpec = {
                val fwd = initialState.month.firstDay < targetState.month.firstDay
                val dir = if (fwd != rtl) 1 else -1
                slideInHorizontally { it * dir / 3 } togetherWith slideOutHorizontally { -it * dir / 3 }
            },
            contentKey = { it.month },
            label = "month",
            modifier = if (less == null) Modifier else {
                // The selected day's week, or the first one when that day is in another month.
                val week = (grid.days.indexOfFirst { it.date == s.sel && it.inMonth } / 7).coerceAtLeast(0)
                Modifier.clipToBounds().layout { m, c ->
                    val p = m.measure(c)
                    val row = cellHeight.toPx()
                    val cut = less().coerceAtMost(p.height - row)
                    val part = if (p.height > row) cut / (p.height - row) else 0f
                    layout(p.width, p.height - cut.toInt()) { p.place(0, -(week * row * part).roundToInt()) }
                }
            },
        ) { g ->
            Column {
                g.days.chunked(7).forEach { week ->
                    Row(Modifier.fillMaxWidth()) {
                        week.forEach { d -> DayCell(s, d, Modifier.weight(1f).height(cellHeight), tapPins) }
                    }
                }
            }
        }
    }
}

@Composable
private fun DayCell(s: AppState, d: GridDay, modifier: Modifier, tapPins: Boolean = false) {
    val f = s.fmt
    val cs = MaterialTheme.colorScheme
    val sel = d.date == s.sel
    val label = f.long(d.date, s.cal)
    Box(
        modifier.clickable(role = Role.Button, onClickLabel = null) { s.select(d.date); if (tapPins) s.togglePin(d.date) }
            .semantics {
                contentDescription = f.wday(d.date) + " " + label
                selected = sel
                if (d.isToday) stateDescription = f.t.today
            },
        contentAlignment = Alignment.Center,
    ) {
        val circle = (if (sel) Modifier.background(cs.primary, CircleShape) else Modifier)
            .then(if (d.isToday && !sel) Modifier.border(1.dp, cs.primary, CircleShape) else Modifier)
        // Round also in a low row, where 40 dp do not fit.
        Box(Modifier.sizeIn(maxWidth = 40.dp, maxHeight = 40.dp).aspectRatio(1f).then(circle), contentAlignment = Alignment.Center) {
            Text(
                f.num(d.dayOfMonth.toInt()),
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = if (sel || d.isToday) FontWeight.SemiBold else FontWeight.Normal,
                color = when {
                    sel -> cs.onPrimary
                    d.isToday -> cs.primary
                    !d.inMonth -> cs.onSurface.copy(alpha = 0.38f)
                    else -> cs.onSurface
                },
            )
        }
        if (d.hasEvents || d.hasOccasions) {
            Row(Modifier.align(Alignment.BottomCenter).padding(bottom = 1.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                val a = if (d.inMonth) 1f else 0.38f
                if (d.hasEvents) Box(Modifier.size(5.dp).background(EventDotColor.copy(alpha = a), CircleShape))
                if (d.hasOccasions) Box(Modifier.size(5.dp).background(OccasionDotColor.copy(alpha = a), CircleShape))
            }
        }
    }
}

/** The selected day in the month's calendar, the same day in the other one (tap to switch), and Pin. */
@Composable
fun DayLine(s: AppState, modifier: Modifier = Modifier) {
    val f = s.fmt
    val oc = s.cal.other()
    val pinned = s.sel in s.pins
    Column(modifier.fillMaxWidth()) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        // The other calendar's date moves under the day when both do not fit on one line.
        FlowRow(Modifier.weight(1f), itemVerticalAlignment = Alignment.CenterVertically) {
            Text(
                f.wday(s.sel) + " " + f.long(s.sel, s.cal), Modifier.padding(end = 8.dp).tourTarget(s, TourStep.Day).semantics { heading() },
                style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
            )
            Text(
                f.long(s.sel, oc),
                Modifier.clip(RoundedCornerShape(8.dp)).clickable(role = Role.Button) { s.setCalendar(oc) }
                    .padding(vertical = 6.dp, horizontal = 2.dp).tourTarget(s, TourStep.Other)
                    .semantics { contentDescription = f.calName(oc) + ": " + f.long(s.sel, oc) },
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        FilledTonalIconToggleButton(checked = pinned, onCheckedChange = { s.togglePin() }, modifier = Modifier.tourTarget(s, TourStep.Pin)) {
            Icon(if (pinned) Icons.Filled.PushPin else Icons.Outlined.PushPin, if (pinned) f.t.unpin else f.t.pin)
        }
    }
    DateNote(s, Modifier.padding(end = 8.dp, bottom = 8.dp))
    }
}

/** Before 1304 a document of the time may differ by a day: the core's sentence, under the day's
 *  two dates. Nothing from 1304 on. */
@Composable
fun DateNote(s: AppState, modifier: Modifier = Modifier) {
    val note = s.fmt.note(s.sel) ?: return
    Text(note, modifier.testTag("dateNote"), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

/** One row of the events list: dot, title and dates, and the count of days from the selected day. */
@Composable
fun ItemRow(s: AppState, it: Item, compact: Boolean = false) {
    val f = s.fmt
    val book = s.store.book
    val ev = if (it.kind == ItemKind.EVENT) book.get(it.id) else null
    val n = daysBetween(s.sel, it.date)
    val oc = s.cal.other()
    val sub = listOf(
        if (n != 0) f.dm(it.date, s.cal) + f.sep + f.wshort(it.date) + " " + f.dm(it.date, oc) else "",
        if (ev != null) f.years(it.ordinal) else f.t.occasion,
    ).filter { x -> x.isNotEmpty() }.joinToString(f.sep)
    val cd = f.countdown(s.sel, it.date, s.sel == s.today)
    // In a narrow column (the side column of a portrait tablet) the count goes under the dates,
    // so the name keeps the row's width and wraps between words, never cut with "…".
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val narrow = maxWidth < 320.dp
        val countColor = if (n <= 1) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
        Row(
            Modifier.fillMaxWidth().then(if (ev != null) Modifier.clickable(role = Role.Button) { s.edit(ev) } else Modifier)
                .heightIn(min = if (compact) 52.dp else 64.dp).padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(10.dp).background(dotColor(it.kind), CircleShape))
            Spacer(Modifier.width(if (narrow) 12.dp else 16.dp))
            Column(Modifier.weight(1f)) {
                Text(f.itemTitle(it, book), style = MaterialTheme.typography.bodyLarge)
                if (sub.isNotEmpty()) {
                    // Both dates, always in full: it wraps rather than cuts.
                    Text(sub, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (narrow) Text(cd, style = MaterialTheme.typography.labelMedium, color = countColor)
            }
            if (!narrow) {
                Spacer(Modifier.width(12.dp))
                Text(cd, style = MaterialTheme.typography.labelMedium, color = countColor)
            }
        }
    }
}

/** Shown while the example event is there: what it is, and how to remove it. */
@Composable
fun SampleNote(s: AppState, modifier: Modifier = Modifier) {
    @Suppress("UNUSED_VARIABLE") val r = s.rev
    if (!s.store.book.hasSamples()) return
    val f = s.fmt
    Card(modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainer)) {
        Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp)) {
            Icon(Icons.Outlined.Info, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.width(12.dp))
            Text(f.t.sample, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Row(Modifier.fillMaxWidth().padding(end = 8.dp), horizontalArrangement = Arrangement.End) {
            TextButton(onClick = { s.store.book.removeSamples(); s.eventsChanged() }) { Text(f.t.removeSample) }
        }
    }
}

@Composable
fun NothingComingUp(s: AppState) {
    Text(
        s.fmt.t.nothingComingUp, Modifier.fillMaxWidth().padding(24.dp), textAlign = TextAlign.Center,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

@Composable
fun SectionHeader(text: String, modifier: Modifier = Modifier) {
    Text(
        text, modifier.padding(horizontal = 16.dp, vertical = 8.dp).semantics { heading() },
        style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
    )
}

