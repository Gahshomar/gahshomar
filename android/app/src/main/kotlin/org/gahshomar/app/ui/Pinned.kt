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
import androidx.compose.ui.text.style.TextOverflow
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
fun PinnedList(s: AppState, table: Boolean, modifier: Modifier = Modifier, split: Boolean = false) {
    val f = s.fmt
    val pins = s.pins
    if (pins.isEmpty()) {
        Text(f.t.noPins, modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
        return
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
    Column(modifier.testTag("pins")) {
        if (table) PinHeader(s, split)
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
                        Column(Modifier.weight(if (split) 1.2f else if (table) 1.3f else 1f)) {
                            // Both dates always show in full: the point of pinning is to see them side by side.
                            Text(f.long(r.date, s.cal), style = MaterialTheme.typography.bodyLarge)
                            Text(
                                if (split) f.wday(r.date) else f.wday(r.date) + f.sep + f.long(r.date, s.cal.other()),
                                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            if (!table) {
                                val line = listOfNotNull(
                                    items.firstOrNull()?.let { it to f.itemTitle(it, s.store.book) },
                                )
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    line.forEach { (it, t) ->
                                        Box(Modifier.size(8.dp).background(dotColor(it.kind), CircleShape))
                                        Spacer(Modifier.width(6.dp))
                                        Text(t, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Spacer(Modifier.width(12.dp))
                                    }
                                }
                            }
                        }
                        if (split) Text(f.long(r.date, s.cal.other()), Modifier.weight(1f).padding(end = 8.dp), style = MaterialTheme.typography.bodyLarge)
                        if (table) {
                            Column(Modifier.weight(if (split) 1.2f else 1f)) {
                                items.take(2).forEach { it ->
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(Modifier.size(8.dp).background(dotColor(it.kind), CircleShape))
                                        Spacer(Modifier.width(6.dp))
                                        Text(f.itemTitle(it, s.store.book), style = MaterialTheme.typography.bodyMedium)
                                    }
                                }
                            }
                        }
                        Text(
                            r.fromPrevious?.let { n -> if (n < 0) f.t.earlier(f.days(n)) else f.days(n) } ?: "",
                            Modifier.weight(if (table) 0.8f else 0.5f).padding(horizontal = 8.dp),
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            textAlign = androidx.compose.ui.text.style.TextAlign.End,
                        )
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

@Composable
private fun PinHeader(s: AppState, split: Boolean) {
    val f = s.fmt
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Spacer(Modifier.width(48.dp))
        val st = MaterialTheme.typography.labelMedium
        val c = MaterialTheme.colorScheme.onSurfaceVariant
        // The date column holds both calendars' dates, so its header names both.
        if (split) {
            Text(f.calName(s.cal), Modifier.weight(1.2f), style = st, color = c)
            Text(f.calName(s.cal.other()), Modifier.weight(1f), style = st, color = c)
        } else {
            Text(f.calName(s.cal) + " / " + f.calName(s.cal.other()), Modifier.weight(1.3f), style = st, color = c)
        }
        Text(f.t.events, Modifier.weight(if (split) 1.2f else 1f), style = st, color = c)
        Text(f.t.fromPrevious, Modifier.weight(0.8f).padding(horizontal = 8.dp), style = st, color = c, textAlign = androidx.compose.ui.text.style.TextAlign.End)
        Spacer(Modifier.width(48.dp))
    }
    HorizontalDivider()
}

