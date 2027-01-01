package org.gahshomar.app

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.Lang
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private const val A = TODAY
private const val B = "2027-01-03"
private const val C = "2027-01-11"
private const val NAMED = "2026-12-21" // an occasion, whose name makes the row taller on a phone
private const val LONG = "2026-05-21" // the day of the event with the long name, on a phone a row of several lines

/** Moving a pinned date: the row stays under the finger however slow, still or long the drag
 *  is, nothing hangs between two places, and the row lands where it was let go. */
abstract class PinDragTests(private val tab: Tab, private val lang: Lang, private val dark: Boolean = false) {
    @get:Rule val rule = createComposeRule()

    private fun open(pins: List<String> = listOf(A, B, C), events: String = SAMPLES): AppState {
        val s = testState(lang, events = events, pins = pins)
        s.tab = tab
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        return s
    }

    private fun row(d: String): Rect = rule.onNodeWithTag("pin-$d", useUnmergedTree = true).fetchSemanticsNode().let {
        Rect(it.positionInRoot, androidx.compose.ui.geometry.Size(it.size.width.toFloat(), it.size.height.toFloat()))
    }
    private fun handle(d: String): Offset = rule.onNodeWithTag("handle-$d", useUnmergedTree = true).fetchSemanticsNode().let {
        it.positionInRoot + Offset(it.size.width / 2f, it.size.height / 2f)
    }
    private fun pause(ms: Long) = rule.mainClock.advanceTimeBy(ms)
    private fun down(p: Offset) { rule.onRoot().performTouchInput { down(p) }; pause(32) }
    private fun by(dy: Float) { rule.onRoot().performTouchInput { moveBy(Offset(0f, dy)) }; pause(16) }
    private fun up() { rule.onRoot().performTouchInput { up() }; pause(1500) }

    /** Moves in small steps and checks on each one that the row follows the finger. */
    private fun follow(d: String, dy: Float, steps: Int) {
        val start = row(d).top
        repeat(steps) {
            by(dy / steps)
            assertEquals("step $it", start + dy / steps * (it + 1), row(d).top, 1.5f)
        }
    }

    /** Every row in its place, one under the other. */
    private fun atRest(vararg order: String) {
        order.toList().zipWithNext { a, b -> assertEquals("$a over $b", row(a).bottom, row(b).top, 1.5f) }
    }

    @Test fun slowDragPastTwoRowsAndBack() {
        val s = open()
        val h = row(A).height
        down(handle(A))
        follow(A, h * 1.9f, 60)
        rule.onRoot().captureRoboImage("build/screenshots/${javaClass.simpleName}-held.png")
        follow(A, -h * 1.0f, 40)
        up()
        assertEquals(listOf(B, A, C), s.pins)
        atRest(B, A, C)
        rule.onRoot().captureRoboImage("build/screenshots/${javaClass.simpleName}-landed.png")
    }

    /** Every row glides to its place: none is drawn at its old place again, not even for one frame. */
    @Test fun noRowJumpsWhenTheDraggedOneLands() {
        val s = open()
        val h = row(A).height
        down(handle(A)); follow(A, h * 1.2f, 20)
        rule.onRoot().performTouchInput { up() }
        val all = listOf(A, B, C)
        var before = all.map { row(it).top }
        repeat(90) { frame ->
            rule.mainClock.advanceTimeByFrame()
            val now = all.map { row(it).top }
            all.indices.forEach { assertEquals("frame $frame after letting go: ${all[it]} jumps", before[it], now[it], h * 0.3f) }
            before = now
        }
        assertEquals(listOf(B, A, C), s.pins)
    }

    @Test fun quickDragUp() {
        val s = open()
        val dy = row(A).top - row(C).top
        down(handle(C)); by(dy / 2); by(dy / 2); up()
        assertEquals(listOf(C, A, B), s.pins)
        atRest(C, A, B)
    }

    @Test fun aFingerHeldStillKeepsTheRow() {
        val s = open()
        val h = row(A).height
        down(handle(A))
        pause(2000) // longer than a long press, before the first move
        follow(A, h * 0.8f, 20)
        val held = row(A).top
        pause(5000)
        assertEquals(held, row(A).top, 1f)
        follow(A, h * 0.3f, 10)
        up()
        assertEquals(listOf(B, A, C), s.pins)
        atRest(B, A, C)
    }

    @Test fun longPressOnTheRowMovesItAndIsNotATap() {
        val s = open()
        val h = row(B).height
        val selected = s.sel
        down(row(B).center); pause(800)
        follow(B, h * 0.9f, 25)
        pause(1000)
        up()
        assertEquals(listOf(A, C, B), s.pins)
        down(row(A).center); pause(800); up()
        assertEquals(listOf(A, C, B), s.pins)
        assertEquals(selected, s.sel)
        assertEquals(tab, s.tab)
        atRest(A, C, B)
    }

    @Test fun aTouchTakenAwayLandsTheRow() {
        val s = open()
        val h = row(A).height
        down(handle(A))
        follow(A, h * 0.9f, 10)
        rule.onRoot().performTouchInput { cancel() }
        pause(1500)
        assertEquals(listOf(B, A, C), s.pins)
        atRest(B, A, C)
    }

    @Test fun aSecondDragRightAfterTheFirst() {
        val s = open()
        val h = row(A).height
        down(handle(A)); by(h); rule.onRoot().performTouchInput { up() }; pause(48)
        down(handle(C)); by(-h); up()
        assertEquals(listOf(B, C, A), s.pins)
        atRest(B, C, A)
    }

    @Test fun aSecondFingerTakesOver() {
        val s = open()
        val h = row(A).height
        down(handle(A)); by(h * 0.3f)
        val c = row(C)
        rule.onRoot().performTouchInput { down(1, handle(C)) }; pause(32)
        rule.onRoot().performTouchInput { moveBy(0, Offset(0f, h)) }; pause(400)
        assertEquals(c.top, row(C).top, 1.5f)
        rule.onRoot().performTouchInput { up(0) }; pause(400)
        rule.onRoot().performTouchInput { moveBy(1, Offset(0f, -h)) }; pause(16)
        rule.onRoot().performTouchInput { up(1) }; pause(1500)
        assertEquals(listOf(A, C, B), s.pins)
        atRest(A, C, B)
    }

    @Test fun unpinningAHeldDateLetsGo() {
        val s = open()
        down(handle(A)); by(40f)
        rule.runOnUiThread { s.togglePin(A) }
        pause(300); up()
        assertEquals(listOf(B, C), s.pins)
        atRest(B, C)
    }

    /** Drops A past B, well short of its place, and changes the list while the row still glides. */
    private fun whileLanding(after: Long, expected: List<String>, change: (AppState) -> Unit) {
        val s = open()
        down(handle(A)); by(row(A).height * 0.6f)
        rule.onRoot().performTouchInput { up() }; pause(after)
        rule.runOnUiThread { change(s) }
        pause(1500)
        assertEquals("after $after ms", expected, s.pins)
        if (expected.isNotEmpty()) atRest(*expected.toTypedArray())
    }

    @Test fun aDateRemovedWhileTheRowLandsStaysRemoved() = whileLanding(100, listOf(B, A)) { it.togglePin(C) }
    @Test fun theLandingDateRemovedStaysRemoved() = whileLanding(100, listOf(B, C)) { it.togglePin(A) }
    @Test fun aDateAddedWhileTheRowLandsStays() = whileLanding(100, listOf(B, A, C, "2027-01-05")) { it.togglePin("2027-01-05") }
    @Test fun clearAllWhileTheRowLandsClearsAll() = whileLanding(48, emptyList()) { it.setPinOrder(emptyList()) }

    @Test fun aStillFingerAtTheEdgeScrollsThePage() {
        val pins = (1..14).map { "2027-05-%02d".format(it) }
        val s = open(pins)
        rule.mainClock.autoAdvance = true
        rule.onNodeWithTag("pin-" + pins[0]).performScrollTo()
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        val before = row(pins.last()).top
        val bottom = rule.onRoot().fetchSemanticsNode().size.height.toFloat()
        val p = handle(pins[0])
        down(p)
        by((bottom - p.y) * 0.5f); by((bottom - p.y) * 0.5f - 2f)
        pause(8000)
        assertTrue("the page scrolled", row(pins.last()).top < before - 400f)
        assertTrue("the whole row shows: ${row(pins[0])}", row(pins[0]).bottom <= bottom + 1f)
        up()
        assertEquals(pins.drop(1) + pins[0], s.pins)
        atRest(*s.pins.toTypedArray())
    }

    @Test fun rowsOfDifferentHeights() {
        val s = open(listOf(A, NAMED, C, "2027-01-05"))
        val end = row("2027-01-05").bottom - row(A).bottom
        down(handle(A)); follow(A, end, 50); up()
        assertEquals(listOf(NAMED, C, "2027-01-05", A), s.pins)
        atRest(NAMED, C, "2027-01-05", A)
    }

    /** A row made tall by a long event name: others pass it, and it passes others, by the handle. */
    @Test fun aRowWithALongEventName() {
        val s = open(listOf(A, LONG, C), SAMPLES_AND_LONG)
        if (tab == Tab.Pinned) assertTrue("the long name makes its row taller: ${row(LONG)} / ${row(A)}", row(LONG).height > row(A).height + 10f)
        down(handle(A)); follow(A, row(C).bottom - row(A).bottom, 50); up()
        assertEquals(listOf(LONG, C, A), s.pins)
        atRest(LONG, C, A)
        down(handle(LONG)); follow(LONG, row(C).height * 0.7f, 20); up()
        assertEquals(listOf(C, LONG, A), s.pins)
        atRest(C, LONG, A)
    }
}

@RunWith(RobolectricTestRunner::class) @GraphicsMode(GraphicsMode.Mode.NATIVE) @Config(sdk = [35], qualifiers = PHONE)
class PinDragPhoneTest : PinDragTests(Tab.Pinned, Lang.EN)

@RunWith(RobolectricTestRunner::class) @GraphicsMode(GraphicsMode.Mode.NATIVE) @Config(sdk = [35], qualifiers = TABLET_PORTRAIT)
class PinDragTabletPortraitTest : PinDragTests(Tab.Calendar, Lang.EN, dark = true)

@RunWith(RobolectricTestRunner::class) @GraphicsMode(GraphicsMode.Mode.NATIVE) @Config(sdk = [35], qualifiers = TABLET)
class PinDragTabletTest : PinDragTests(Tab.Calendar, Lang.FA)

@RunWith(RobolectricTestRunner::class) @GraphicsMode(GraphicsMode.Mode.NATIVE) @Config(sdk = [35], qualifiers = "w1600dp-h900dp-land-xhdpi")
class PinDragThreePanesTest : PinDragTests(Tab.Calendar, Lang.EN)
