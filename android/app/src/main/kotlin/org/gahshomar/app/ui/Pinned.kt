package org.gahshomar.app.ui

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.DragIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import org.gahshomar.core.pinRows
import org.gahshomar.shared.other

/**
 * The pinned dates in the user's order, each in both calendars with its events and the days
 * from the row above. Drag a row's handle, or press and hold the row, to move it.
 * `table` adds an Events column (big screens); phones put the events under the dates.
 * `split` (three panes) gives each calendar's date its own column.
 */
@Composable
fun PinnedList(s: AppState, board: Boolean, modifier: Modifier = Modifier, split: Boolean = false) = BoxWithConstraints(modifier) {
    val columns = pinColumns(s, maxWidth, board, split)
    val f = s.fmt
    val pins = s.pins
    if (pins.isEmpty()) {
        Text(f.t.noPins, Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
        return@BoxWithConstraints
    }
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val drag = remember { PinDrag(scope) }
    val view = remember { BringIntoViewRequester() }
    var width by remember { mutableFloatStateOf(0f) }
    // The list changed under a held row (its date was unpinned): let go of it.
    if (drag.pins != pins) { drag.finish(); drag.pins = pins }
    drag.saved = { s.pins }
    drag.save = s::setPinOrder
    drag.tick = { haptic.performHapticFeedback(if (it == PinDrag.Tick.Lift) HapticFeedbackType.GestureThresholdActivate else HapticFeedbackType.SegmentFrequentTick) }
    DisposableEffect(drag) { onDispose { drag.finish() } }
    // A row held at the page's edge scrolls the page, also when the finger rests.
    LaunchedEffect(drag.lifted) {
        while (drag.lifted != null) {
            withFrameNanos {}
            drag.rect(width)?.let { view.bringIntoView(it); drag.aim() }
        }
    }
    Column(Modifier.testTag("pins")) {
        if (board) PinHeader(s, columns)
        Column(
            Modifier.bringIntoViewRequester(view)
                .onSizeChanged { width = it.width.toFloat() }
                .onGloballyPositioned { drag.listTop = it.positionInRoot().y },
        ) {
        // Read here and not while drawing, so that the offsets go in the same frame as the new order comes.
        val moving = drag.lifted != null
        pinRows(pins).forEachIndexed { i, r -> key(r.date) {
            val lifted = drag.lifted == r.date
            val held = lifted && !drag.landing
            val aside by animateFloatAsState(if (lifted || !moving) 0f else drag.offset(i), if (!moving) snap() else spring(stiffness = Spring.StiffnessMediumLow), label = "aside")
            val raised by animateDpAsState(if (held) 6.dp else 0.dp, label = "raised")
            val items = s.itemsOn(r.date)
            Box(
                Modifier.zIndex(if (lifted) 1f else 0f)
                    .onSizeChanged { drag.heights[r.date] = it.height.toFloat() }
                    .graphicsLayer { translationY = if (!moving) 0f else if (lifted) drag.offset(i) else aside }
                    .then(if (lifted) Modifier.shadow(raised, RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceContainerHighest, RoundedCornerShape(12.dp)) else Modifier)
                    .testTag("pin-" + r.date)
                    .semantics {
                        customActions = listOfNotNull(
                            if (i > 0) CustomAccessibilityAction(f.t.moveUp) { val l = pins.toMutableList(); l.add(i - 1, l.removeAt(i)); s.setPinOrder(l); true } else null,
                            if (i < pins.size - 1) CustomAccessibilityAction(f.t.moveDown) { val l = pins.toMutableList(); l.add(i + 1, l.removeAt(i)); s.setPinOrder(l); true } else null,
                        )
                    },
            ) {
                Row(Modifier.fillMaxWidth().heightIn(min = 72.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(48.dp).testTag("handle-" + r.date).then(drag.handle(r.date)), contentAlignment = Alignment.Center) {
                        Icon(Icons.Filled.DragIndicator, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Row(
                        Modifier.weight(1f).clickable { s.select(r.date); s.tab = Tab.Calendar }.then(drag.hold(r.date)).heightIn(min = 72.dp).padding(vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val gone = r.fromPrevious?.let { n -> if (n < 0) f.t.earlier(f.days(n)) else f.days(n) }
                        Column(columns.date?.let { Modifier.width(it) } ?: Modifier.weight(1f)) {
                            // Both dates always show in full: the point of pinning is to see them side by side.
                            Text(f.long(r.date, s.cal), style = MaterialTheme.typography.bodyLarge)
                            Text(
                                if (columns.other != null) f.wday(r.date) else f.wday(r.date) + f.sep + f.long(r.date, s.cal.other()),
                                style = if (columns.small) MaterialTheme.typography.bodySmall else MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            if (!columns.events) {
                                val line = listOfNotNull(
                                    items.firstOrNull()?.let { it to f.itemTitle(it, s.store.book) },
                                )
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    line.forEach { (it, t) ->
                                        Box(Modifier.size(8.dp).background(dotColor(it.kind), CircleShape))
                                        Spacer(Modifier.width(6.dp))
                                        // A long name goes on to the next line, whole; the row grows with it.
                                        Text(t, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        Spacer(Modifier.width(12.dp))
                                    }
                                }
                                // Beside the dates there would be no room for them on one line.
                                if (columns.previous == null && gone != null)
                                    Text(gone, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                        columns.other?.let { Text(f.long(r.date, s.cal.other()), Modifier.width(it), style = MaterialTheme.typography.bodyLarge) }
                        if (columns.events) {
                            Column(Modifier.weight(1f)) {
                                items.take(EVENTS_SHOWN).forEach { it ->
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(Modifier.size(8.dp).background(dotColor(it.kind), CircleShape))
                                        Spacer(Modifier.width(6.dp))
                                        Text(f.itemTitle(it, s.store.book), style = MaterialTheme.typography.bodyMedium)
                                    }
                                }
                            }
                        }
                        // The first row of a phone's list has no days to say: its dates and event name take that room too.
                        columns.previous?.takeIf { gone != null || columns.events }?.let {
                            Text(
                                gone ?: "", Modifier.width(it),
                                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                                textAlign = androidx.compose.ui.text.style.TextAlign.End,
                            )
                        }
                        IconButton(onClick = { s.togglePin(r.date) }) { Icon(Icons.Filled.Close, f.t.remove) }
                    }
                }
                if (i < pins.size - 1 && !lifted) HorizontalDivider(Modifier.align(Alignment.BottomStart).padding(start = 48.dp))
            }
        } }
        }
        // With a single date: how to go on. In line with the dates, after the handle.
        if (pins.size == 1) Text(
            f.t.onePin, Modifier.padding(start = 48.dp, end = 16.dp, top = 8.dp, bottom = 16.dp).testTag("onePin"),
            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

/**
 * The columns that have room, each as wide as its longest text, so that every date stays on one
 * line: "Thursday · 31 Ordibehesht 1405". [date] null takes what is left; [other] is the second
 * calendar's own column; without [events] they stand under the dates, and without [previous] so do the days between.
 * [small]: the second line in smaller type, where it would otherwise not fit, as beside a fold.
 */
private class PinColumns(val date: Dp?, val other: Dp?, val events: Boolean, val previous: Dp?, val small: Boolean = false)

/** The narrowest useful column of event names, in dp at normal text size. */
private const val EVENTS_MIN = 88f

/** How many events a row of the table names. */
private const val EVENTS_SHOWN = 2

/** The coloured dot before an event's name, with the space after it. */
private val EVENT_DOT = 14.dp

/** Where a name may go on to the next line. */
private val WORD_GAP = Regex("\\s+")

@Composable
private fun pinColumns(s: AppState, width: Dp, board: Boolean, split: Boolean): PinColumns {
    val f = s.fmt
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val type = MaterialTheme.typography
    @Composable fun widest(style: TextStyle, texts: List<String>) =
        with(density) { (texts.maxOfOrNull { measurer.measure(it, style, softWrap = false, maxLines = 1).size.width } ?: 0).toDp() } + 1.dp
    val dates = s.pins
    val own = widest(type.bodyLarge, dates.map { f.long(it, s.cal) })
    val wday = widest(type.bodyMedium, dates.map(f::wday))
    val both = widest(type.bodyMedium, dates.map { f.wday(it) + f.sep + f.long(it, s.cal.other()) })
    val other = widest(type.bodyLarge, dates.map { f.long(it, s.cal.other()) })
    val gone = widest(type.bodyMedium, pinRows(dates).mapNotNull { r -> r.fromPrevious?.let { n -> if (n < 0) f.t.earlier(f.days(n)) else f.days(n) } })
    val head = if (board) widest(type.labelMedium, listOf(f.t.fromPrevious)) else 0.dp
    // The drag handle and the button to remove a date, one at each end.
    val room = width - 96.dp
    val previous = maxOf(gone, head) + 16.dp
    // The Events column is never narrower than the longest word of the names in it, beside their dot: a
    // narrower one broke the name inside its words ("Grandmothe/r"), at large text after every few letters.
    val word = widest(type.bodyMedium, dates.flatMap { d -> s.itemsOn(d).take(EVENTS_SHOWN).flatMap { f.itemTitle(it, s.store.book).split(WORD_GAP) } }) + EVENT_DOT
    val events = maxOf(with(density) { EVENTS_MIN.sp.toDp() }, word)
    val gap = 16.dp
    val first = maxOf(own, wday, if (board) widest(type.labelMedium, listOf(f.calName(s.cal))) else 0.dp)
    val merged = maxOf(own, both, if (board) widest(type.labelMedium, listOf(f.calName(s.cal) + " / " + f.calName(s.cal.other()))) else 0.dp)
    return when {
        split && first + other + gap * 2 + events + previous <= room -> PinColumns(first + gap, other + gap, true, previous)
        board && merged + gap + events + previous <= room -> PinColumns(merged + gap, null, true, previous)
        merged + previous <= room -> PinColumns(null, null, false, previous)
        else -> PinColumns(null, null, false, null, small = merged > room)
    }
}

@Composable
private fun PinHeader(s: AppState, columns: PinColumns) {
    val f = s.fmt
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Spacer(Modifier.width(48.dp))
        val st = MaterialTheme.typography.labelMedium
        val c = MaterialTheme.colorScheme.onSurfaceVariant
        // A date column that holds both calendars' dates names both.
        Text(
            f.calName(s.cal) + if (columns.other == null) " / " + f.calName(s.cal.other()) else "",
            columns.date?.let { Modifier.width(it) } ?: Modifier.weight(1f), style = st, color = c,
        )
        columns.other?.let { Text(f.calName(s.cal.other()), Modifier.width(it), style = st, color = c) }
        if (columns.events) Text(f.t.events, Modifier.weight(1f), style = st, color = c)
        columns.previous?.let { Text(f.t.fromPrevious, Modifier.width(it), style = st, color = c, textAlign = androidx.compose.ui.text.style.TextAlign.End) }
        Spacer(Modifier.width(48.dp))
    }
    HorizontalDivider()
}

