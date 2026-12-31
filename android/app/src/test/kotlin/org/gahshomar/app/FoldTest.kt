package org.gahshomar.app

import android.graphics.Rect
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.Fold
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.LocalFold
import org.gahshomar.app.ui.Tab
import org.gahshomar.app.ui.foldOf
import org.gahshomar.core.Lang
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private val OWN = listOf("2026-05-21", "2026-12-28", "2027-01-03", "2027-01-11")

/** The foldables board: no text and no control on the fold, open flat, as a book and as a small laptop. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w1400dp-h1000dp-xhdpi")
class FoldTest {
    @get:Rule val rule = createComposeRule()

    private fun show(name: String, w: Int, h: Int, fold: Fold, lang: Lang, scale: Float = 1f, dark: Boolean = false): AppState {
        val s = testState(lang, pins = OWN)
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, scale), LocalFold provides fold) {
                Box(Modifier.requiredSize(w.dp, h.dp).testTag("frame")) { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
            }
        }
        rule.waitForIdle()
        rule.onNodeWithTag("frame").captureRoboImage("build/screenshots/fold/$name-${lang.name.lowercase()}-${(scale * 100).toInt()}.png")
        return s
    }

    private fun all(n: SemanticsNode): List<SemanticsNode> = listOf(n) + n.children.flatMap { all(it) }

    /** What is written or can be tapped and touches the strip that stays free around the fold. */
    private fun onFold(fold: Fold): List<String> {
        val frame = rule.onNodeWithTag("frame", useUnmergedTree = true).fetchSemanticsNode()
        val o = frame.boundsInRoot; val d = rule.density.density
        val from = (fold.middle - fold.clear).value * d + 1; val to = (fold.middle + fold.clear).value * d - 1
        return all(frame).filter {
            val b = it.boundsInRoot
            val (a, z) = if (fold.vertical) b.left - o.left to b.right - o.left else b.top - o.top to b.bottom - o.top
            !b.isEmpty && a < to && z > from && (it.config.contains(SemanticsActions.OnClick) || it.config.contains(SemanticsProperties.Text))
        }.map { it.config.getOrNull(SemanticsProperties.Text)?.joinToString { t -> t.text } ?: it.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString() ?: "?" }
    }

    private fun book(lang: Lang, scale: Float = 1f, dark: Boolean = false, w: Int = 820) {
        val fold = Fold((w / 2).dp, 0.dp, vertical = true, halfOpen = false)
        show(if (w == 820) "book" else "book-$w", w, 840, fold, lang, scale, dark)
        assertEquals(emptyList<String>(), onFold(fold))
        // The two panes, and no handle to pull the border off the fold.
        rule.onNodeWithTag("pins").assertExists()
        rule.onNodeWithTag("divider").assertDoesNotExist()
    }
    @Test fun bookEn() = book(Lang.EN)
    @Test fun bookFa() = book(Lang.FA)
    @Test fun bookSmallEn() = book(Lang.EN, dark = true, w = 792)
    @Test fun bookSmallFa() = book(Lang.FA, w = 792)
    @Test fun bookEnLarge() = book(Lang.EN, 1.3f, dark = true)
    @Test fun bookFaLarge() = book(Lang.FA, 1.3f, dark = true)

    /** Where a pane would be too narrow beside the fold, one pane shows at a time. */
    @Test fun narrowBook() {
        val fold = Fold(374.dp, 0.dp, vertical = true, halfOpen = false)
        val s = show("book-narrow", 748, 748, fold, Lang.EN)
        rule.onNodeWithTag("calendar").assertIsDisplayed()
        rule.onNodeWithTag("pins").assertDoesNotExist()
        rule.runOnIdle { s.tab = Tab.Pinned }
        rule.onNodeWithTag("pins").assertExists()
    }

    private fun tabletop(lang: Lang, scale: Float = 1f, dark: Boolean = false, w: Int = 820, h: Int = 792) {
        val fold = Fold((h / 2).dp, 0.dp, vertical = false, halfOpen = true)
        val s = show("tabletop" + if (w != 820) "-$w" else "", w, h, fold, lang, scale, dark)
        rule.onNodeWithTag("tabletop").assertIsDisplayed()
        assertEquals(emptyList<String>(), onFold(fold))
        rule.onNodeWithTag("pins").assertIsDisplayed()
        // Every day is whole, with its dots. With large text the month may scroll.
        if (scale == 1f) for (g in s.grid().days) {
            val day = rule.onNode(hasContentDescription(s.fmt.wday(g.date) + " " + s.fmt.long(g.date, s.cal))).fetchSemanticsNode()
            assertEquals("${g.date} is cut", day.size.height.toFloat(), day.boundsInRoot.height, 1f)
        }
    }
    @Test fun tabletopEn() = tabletop(Lang.EN)
    @Test fun tabletopFa() = tabletop(Lang.FA)
    @Test fun tabletopEnLarge() = tabletop(Lang.EN, 1.3f, dark = true)
    @Test fun tabletopFaLarge() = tabletop(Lang.FA, 1.3f, dark = true)
    @Test fun tabletopLow() = tabletop(Lang.EN, w = 841, h = 673)
    @Test fun tabletopLowFa() = tabletop(Lang.FA, dark = true, w = 841, h = 673)

    /** Lying open and flat, a fold across changes nothing. */
    @Test fun flatAcross() {
        show("flat-across", 820, 792, Fold(396.dp, 0.dp, vertical = false, halfOpen = false), Lang.EN)
        rule.onNodeWithTag("tabletop").assertDoesNotExist()
        rule.onNodeWithTag("divider").assertIsDisplayed()
    }

    @Test fun foldFromTheWindow() {
        val d = Density(2f)
        assertEquals(Fold(410.dp, 10.dp, vertical = true, halfOpen = false), foldOf(Rect(810, 0, 830, 1600), vertical = true, halfOpen = false, density = d))
        assertEquals(Fold(396.dp, 0.dp, vertical = false, halfOpen = true), foldOf(Rect(0, 792, 1640, 792), vertical = false, halfOpen = true, density = d))
    }
}

/** The event editor and Add to my calendar are on one side of the fold. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w820dp-h840dp-port-xhdpi")
class FoldDialogTest {
    @get:Rule val rule = createComposeRule()

    private fun check(name: String, fold: Fold, lang: Lang, open: (AppState) -> Unit) {
        val s = testState(lang, pins = OWN)
        rule.setContent { CompositionLocalProvider(LocalFold provides fold) { GahshomarTheme(rtl = lang == Lang.FA, dark = lang == Lang.FA) { GahshomarApp(s) } } }
        rule.runOnIdle { open(s) }
        rule.waitForIdle()
        val dialog = rule.onNode(isDialog())
        dialog.captureRoboImage("build/screenshots/fold/$name-${lang.name.lowercase()}.png")
        val d = rule.density.density
        val from = (fold.middle - fold.clear).value * d + 1; val to = (fold.middle + fold.clear).value * d - 1
        fun all(n: SemanticsNode): List<SemanticsNode> = listOf(n) + n.children.flatMap { all(it) }
        val seen = all(rule.onNode(isDialog(), useUnmergedTree = true).fetchSemanticsNode()).filter { it.config.contains(SemanticsProperties.Text) || it.config.contains(SemanticsProperties.ContentDescription) }.map { it.boundsInRoot }.filter { !it.isEmpty }
        assertTrue("an empty dialog", seen.size > 4)
        for (b in seen) assertTrue("$b on the fold", if (fold.vertical) b.right <= from || b.left >= to else b.bottom <= from || b.top >= to)
    }
    private val book = Fold(410.dp, 0.dp, vertical = true, halfOpen = false)
    private val across = Fold(396.dp, 0.dp, vertical = false, halfOpen = true)
    @Test fun editorBookEn() = check("book-editor", book, Lang.EN) { it.newEvent() }
    @Test fun editorBookFa() = check("book-editor", book, Lang.FA) { it.newEvent() }
    @Test fun exportBookEn() = check("book-export", book, Lang.EN) { it.exporting = true }
    @Test fun exportBookFa() = check("book-export", book, Lang.FA) { it.exporting = true }
    @Test @Config(qualifiers = "w820dp-h792dp-land-xhdpi") fun editorTabletopEn() = check("tabletop-editor", across, Lang.EN) { it.newEvent() }
    @Test @Config(qualifiers = "w820dp-h792dp-land-xhdpi") fun editorTabletopFa() = check("tabletop-editor", across, Lang.FA) { it.newEvent() }
    @Test @Config(qualifiers = "w820dp-h792dp-land-xhdpi") fun exportTabletopEn() = check("tabletop-export", across, Lang.EN) { it.exporting = true }
    @Test @Config(qualifiers = "w820dp-h792dp-land-xhdpi") fun exportTabletopFa() = check("tabletop-export", across, Lang.FA) { it.exporting = true }
}

/** The phone's Pinned tab: scrolling a long list shrinks the month to one week, which stays on top. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h800dp-xhdpi")
class PinnedScrollTest {
    @get:Rule val rule = createComposeRule()

    private fun day(s: AppState, iso: String) = rule.onNode(hasContentDescription(s.fmt.long(iso, s.cal), substring = true))
    private fun height(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot.height / rule.density.density
    private fun swipe(dy: Float) {
        rule.onNodeWithTag("pinned").performTouchInput {
            val y = if (dy < 0) height * 0.9f else height * 0.5f
            down(Offset(centerX, y)); repeat(10) { moveBy(Offset(0f, dy * density / 10)); advanceEventTime(30) }
            advanceEventTime(300); up()
        }
        rule.waitForIdle()
    }

    private fun shrinks(lang: Lang, dark: Boolean = false) {
        val s = testState(lang, pins = OWN + listOf("2027-02-05", "2027-02-20", "2027-03-02", "2027-04-10"))
        s.tab = Tab.Pinned
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        val name = "build/screenshots/pinned-scroll-${lang.name.lowercase()}"
        rule.onRoot().captureRoboImage("$name-1-top.png")
        val full = height("pinnedTop")
        // Half way it goes on to the nearer end.
        swipe(-60f)
        assertEquals(full, height("pinnedTop"), 1f)
        swipe(-150f)
        val week = height("pinnedTop")
        assertTrue("$week is not four weeks lower than $full", full - week >= 158f)
        day(s, s.sel).assertIsDisplayed()
        rule.onRoot().captureRoboImage("$name-2-week.png")
        swipe(-300f)
        assertEquals(week, height("pinnedTop"), 1f)
        day(s, s.sel).assertIsDisplayed()
        rule.onRoot().captureRoboImage("$name-3-end.png")
        swipe(390f); swipe(390f); swipe(390f)
        assertEquals(full, height("pinnedTop"), 1f)
    }
    @Test fun shrinksEn() = shrinks(Lang.EN)
    @Test fun shrinksFa() = shrinks(Lang.FA, dark = true)

    /** A list that fits leaves the month as it is. */
    @Test @Config(qualifiers = "w411dp-h915dp-xhdpi") fun shortListStays() {
        val s = testState(Lang.EN, pins = OWN.take(2))
        s.tab = Tab.Pinned
        rule.setContent { GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) } }
        rule.waitForIdle()
        val full = height("pinnedTop")
        swipe(-300f)
        assertEquals(full, height("pinnedTop"), 1f)
    }
}
