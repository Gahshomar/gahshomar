package org.gahshomar.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitLongPressOrCancellation
import androidx.compose.foundation.gestures.drag
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.pointer.changedToUp
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * Moving one pinned date to another place. Compose has no reorderable list of its own.
 *
 * The rows keep their order on screen for the whole drag and are only drawn elsewhere: the
 * lifted one under the finger, the ones it passed one place back. The new order is saved once,
 * when the row has landed. Reordering the rows during the drag would take the touch away from
 * the row that has it.
 */
class PinDrag(private val scope: CoroutineScope) {
    /** What the list shows, the saved list right now, and how to save a new order and tick. */
    var pins: List<String> = emptyList()
    var saved: () -> List<String> = { pins }
    var save: (List<String>) -> Unit = {}
    var tick: (Tick) -> Unit = {}

    enum class Tick { Lift, Pass }

    /** The row off its place: under the finger, or landing. */
    var lifted by mutableStateOf<String?>(null); private set
    var landing by mutableStateOf(false); private set

    /** The list's top on screen, which moves when the page scrolls under the finger. */
    var listTop by mutableFloatStateOf(0f)

    /** Each date's row height: a long event name makes its row taller. */
    val heights = mutableStateMapOf<String, Float>()

    private var from = 0
    private var top by mutableFloatStateOf(0f) // the lifted row's top on screen
    private var land by mutableFloatStateOf(0f)
    private var target by mutableIntStateOf(0)
    private var job: Job? = null

    private fun h(i: Int): Float = heights[pins.getOrNull(i)] ?: 0f
    private fun slot(i: Int): Float { var y = 0f; for (k in 0 until i) y += h(k); return y }

    /** How far the lifted row is from its place, kept inside the list. */
    private val shift: Float get() {
        if (landing) return land
        val home = slot(from)
        return (top - listTop - home).coerceIn(-home, (slot(pins.size) - h(from) - home).coerceAtLeast(-home))
    }

    fun start(date: String) {
        finish()
        from = pins.indexOf(date)
        if (from < 0) return
        target = from
        landing = false
        top = listTop + slot(from)
        lifted = date
        tick(Tick.Lift)
    }

    /** The finger on [date] moved. A finger on a row that another one took over moves nothing. */
    fun by(date: String, dy: Float) { if (lifted == date && !landing) { top += dy; aim() } }

    /** Where the row would land now: it passes a neighbour when its edge passes that one's middle. */
    fun aim() {
        if (lifted == null || landing) return
        val y = slot(from) + shift
        val t = from + (from + 1 until pins.size).count { y + h(from) > slot(it) + h(it) / 2 } -
            (0 until from).count { y < slot(it) + h(it) / 2 }
        if (t != target) { target = t; tick(Tick.Pass) }
    }

    /** The finger is up, or the system took the touch: the row glides to its place. */
    fun drop(date: String) {
        if (lifted != date || landing) return
        aim()
        val start = shift
        val end = if (target > from) slot(target) + h(target) - h(from) - slot(from) else slot(target) - slot(from)
        land = start
        landing = true
        job = scope.launch {
            Animatable(start).animateTo(end, spring(stiffness = Spring.StiffnessMediumLow, visibilityThreshold = 0.5f)) { land = value }
            finish()
        }
    }

    /**
     * Ends at once: a landing row's order is saved, a row still held goes back. [landing] and the
     * offsets stay until the next drag: the list may be drawn once more before its rows are in the
     * new order, and the row must not show at its old place then.
     */
    fun finish() {
        val date = lifted ?: return
        val done = landing
        job?.cancel(); job = null
        lifted = null
        if (!done || target == from) return
        // A date removed or added while the row was landing stays removed or added.
        val now = saved()
        val moved = pins.toMutableList().apply { remove(date); add(target, date) }
        pins = moved.filter { it in now } + now.filter { it !in moved }
        if (pins != now) save(pins)
    }

    /** How far row [i] is drawn from its place, while a row is lifted. */
    fun offset(i: Int): Float = when {
        i == from -> shift
        i in (from + 1)..target -> -h(from)
        i in target until from -> h(from)
        else -> 0f
    }

    /** The lifted row in the list, to scroll the page when it is held at an edge. */
    fun rect(width: Float): Rect? =
        if (lifted == null || landing) null else (slot(from) + shift).let { Rect(0f, it, width, it + h(from)) }

    /** On a handle: the row lifts at the first touch. */
    fun handle(date: String) = Modifier.pointerInput(date) {
        awaitEachGesture {
            val down = awaitFirstDown()
            down.consume()
            start(date)
            follow(date) { drag(down.id) { by(date, it.positionChange().y); it.consume() } }
        }
    }

    /** On the rest of the row: it lifts after a long press, so a tap still opens the day. */
    fun hold(date: String) = Modifier.pointerInput(date) {
        awaitEachGesture {
            val down = awaitFirstDown() // not on the remove button, which takes its own touch
            val press = awaitLongPressOrCancellation(down.id) ?: return@awaitEachGesture
            start(date)
            follow(date) {
                drag(press.id) { by(date, it.positionChange().y); it.consume() }
                // The lift of the finger ends the drag; it is not a tap on the row.
                currentEvent.changes.forEach { if (it.changedToUp()) it.consume() }
            }
        }
    }

    /** However the touch ends, also when it is taken away, the row lands. */
    private inline fun follow(date: String, gesture: () -> Unit) { try { gesture() } finally { drop(date) } }
}
