package org.gahshomar.app.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import org.gahshomar.shared.TourStep

/** Marks the control a tour step is about, so the tour can ring exactly that. */
fun Modifier.tourTarget(s: AppState, step: TourStep): Modifier =
    this.testTag("tour-" + step.name).onGloballyPositioned { s.targets[step] = it.boundsInRoot() }

val TOUR_STEPS = TourStep.entries

/**
 * The guided tour: one step at a time, the step's control spotlit and ringed, a rich tooltip
 * beside it with the step's title, "N of M", text, and Skip / Back / Next.
 */
@Composable
fun TourOverlay(s: AppState) {
    val step = s.tour ?: return
    val f = s.fmt
    val i = TOUR_STEPS.indexOf(step)
    val (title, body) = f.t.tour.getValue(step)
    val target = s.targets[step]
    val ring = MaterialTheme.colorScheme.primary
    val density = LocalDensity.current
    val pad = with(density) { 6.dp.toPx() }
    fun finish() { s.tour = null; s.store.tourSeen = true }
    BoxWithConstraints(
        Modifier.fillMaxSize().testTag("tour")
            .clickable(remember { MutableInteractionSource() }, indication = null) { }
            .semantics { paneTitle = title },
    ) {
        val hole = target?.let { Rect(it.left - pad, it.top - pad, it.right + pad, it.bottom + pad) }
        Canvas(Modifier.fillMaxSize().graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
            drawRect(Color.Black.copy(alpha = 0.55f))
            if (hole != null) {
                val r = CornerRadius(minOf(hole.height, hole.width) / 2f, minOf(hole.height, hole.width) / 2f)
                    .let { if (hole.height > 120f) CornerRadius(24f, 24f) else it }
                drawRoundRect(Color.Black, hole.topLeft, hole.size, r, blendMode = BlendMode.Clear)
                drawRoundRect(ring, hole.topLeft - Offset(2f, 2f), Size(hole.width + 4f, hole.height + 4f), r, style = Stroke(width = 3.dp.toPx()))
            }
        }
        var cardH by remember { mutableStateOf(0) }
        var cardW by remember { mutableStateOf(0) }
        val screenW = with(density) { maxWidth.toPx() }
        val margin = with(density) { 16.dp.toPx() }
        val screenH = with(density) { maxHeight.toPx() }
        val gap = with(density) { 12.dp.toPx() }
        // A fold leaves two parts, and the card is whole in one of them.
        val fold = LocalFold.current?.takeIf { it.apart }
        fun parts(size: Float, across: Boolean) = if (fold == null || fold.vertical == across) listOf(0f to size) else with(density) {
            listOf(0f to (fold.middle - fold.clear).toPx(), (fold.middle + fold.clear).toPx() to size)
        }
        val center = hole?.center ?: Offset(screenW / 2f, screenH / 2f)
        val (left, right) = parts(screenW, across = false).let { p -> p.lastOrNull { center.x >= it.first } ?: p.first() }
        // Centred under (or over) the control, kept on screen.
        val x = (center.x - cardW / 2f).coerceIn(left + margin, (right - cardW - margin).coerceAtLeast(left + margin))
        val rows = parts(screenH, across = true)
        // Below the control when there is room, else above it, else in the other part.
        val places = if (hole == null) rows.map { (it.first + it.second - cardH) / 2f }
        else listOf(hole.bottom + gap, hole.top - gap - cardH) + rows.flatMap { listOf(it.second - gap - cardH, it.first + gap) }
        val inside = places.filter { y -> rows.any { y >= it.first && y > gap / 2 && y + cardH < it.second - gap / 2 } }
        val y = inside.firstOrNull { y -> hole == null || y >= hole.bottom || y + cardH <= hole.top } ?: gap.takeIf { rows.size == 1 } ?: inside.lastOrNull() ?: gap
        val widest = with(density) { (right - left).toDp() } - 32.dp
        Card(
            Modifier.align(androidx.compose.ui.AbsoluteAlignment.TopLeft).widthIn(max = minOf(360.dp, widest)).fillMaxWidth()
                .absoluteOffset { IntOffset(x.toInt(), y.toInt()) }.onSizeChanged { cardH = it.height; cardW = it.width }
                .semantics { liveRegion = LiveRegionMode.Polite }.testTag("tour-card"),
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
            elevation = CardDefaults.cardElevation(defaultElevation = 6.dp),
        ) {
            Column(Modifier.padding(start = 16.dp, end = 8.dp, top = 12.dp, bottom = 4.dp)) {
                Row(Modifier.padding(end = 8.dp)) {
                    Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
                    Text(
                        f.t.tourCount(f.num(i + 1), f.num(TOUR_STEPS.size)),
                        style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Spacer(Modifier.padding(top = 4.dp))
                Text(body, Modifier.padding(end = 8.dp), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    if (i < TOUR_STEPS.size - 1) TextButton(onClick = ::finish) { Text(f.t.tourSkip) }
                    Spacer(Modifier.weight(1f))
                    if (i > 0) TextButton(onClick = { s.tour = TOUR_STEPS[i - 1] }) { Text(f.t.tourBack) }
                    TextButton(onClick = { if (i == TOUR_STEPS.size - 1) finish() else s.tour = TOUR_STEPS[i + 1] }) {
                        Text(if (i == TOUR_STEPS.size - 1) f.t.tourDone else f.t.tourNext)
                    }
                }
            }
        }
    }
}

