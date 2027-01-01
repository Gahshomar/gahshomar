package org.gahshomar.app

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.TodayGlyph
import org.gahshomar.core.Lang
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * The Today button's icon, a small calendar page with the day number: the number is whole and
 * inside the page's outline at every text size Android has, for every day of a month, in both
 * languages and both sizes of the icon (rule no-overlap-any-width).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class TodayGlyphTest {
    @get:Rule val rule = createComposeRule()

    private data class Case(val lang: Lang, val scale: Float, val day: String)

    /** Every day number of a month in either calendar, and 31 Ordibehesht. */
    private val days = (1..31).map { "2026-12-%02d".format(it) } + "2026-05-21"

    @Test fun theDayNumberIsWholeAtEveryTextSize() {
        val stores = Lang.entries.associateWith { testState(it).store }
        var case by mutableStateOf(Case(Lang.EN, 1f, TODAY))
        rule.setContent {
            val c = case
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, c.scale)) {
                GahshomarTheme(rtl = c.lang == Lang.FA, dark = false) {
                    key(c) {
                        val s = AppState(stores.getValue(c.lang)) { c.day }
                        // The top bar's icon and the smaller one of the button with the word.
                        Row(Modifier.testTag("glyphs").background(Color.White).padding(8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            TodayGlyph(s)
                            TodayGlyph(s, 20.dp)
                        }
                    }
                }
            }
        }
        val dp = rule.density.density
        val problems = mutableListOf<String>()
        val inks = mutableMapOf<Case, List<Int>>()
        for (lang in Lang.entries) for (scale in listOf(1f, 1.15f, 1.3f, 1.5f, 1.8f, 2f)) for (day in days) {
            val c = Case(lang, scale, day)
            rule.runOnIdle { case = c }
            rule.waitForIdle()
            val name = "${lang.name.lowercase()}-${(scale * 100).toInt()}-$day"
            val all = rule.onNodeWithTag("glyphs").fetchSemanticsNode()
            val picture = rule.onNodeWithTag("glyphs").captureToImage().asAndroidBitmap()
            val numbers = rule.onAllNodesWithTag("today-number", useUnmergedTree = true).fetchSemanticsNodes()
            assertEquals(2, numbers.size)
            val ink = mutableListOf<Int>()
            for (n in numbers) {
                val r = mutableListOf<TextLayoutResult>().also { n.config[SemanticsActions.GetTextLayoutResult].action!!(it) }.single()
                val t = r.layoutInput.text.text
                if (r.lineCount != 1 || r.getLineEnd(0) != t.length || r.isLineEllipsized(0)) problems += "$name: \"$t\" is on ${r.lineCount} lines or cut"
                // The page inside its outline of 2 dp, in the picture.
                val page = n.parent!!.boundsInRoot.translate(-all.boundsInRoot.left, -all.boundsInRoot.top)
                val b = (2 * dp).toInt()
                val left = page.left.toInt() + b
                val top = page.top.toInt() + b
                val right = page.right.toInt() - b
                val bottom = page.bottom.toInt() - b
                fun inked(x: Int, y: Int) = picture.getPixel(x, y).let { android.graphics.Color.luminance(it) < 0.75f }
                // Ink at the page's inner edge is a number that reaches the outline or is cut there; the round corners are the outline's own.
                val corner = (3 * dp).toInt()
                val edge = (left + corner until right - corner).any { x -> inked(x, top) || inked(x, bottom - 1) } || (top + corner until bottom - corner).any { y -> inked(left, y) || inked(right - 1, y) }
                if (edge) problems += "$name: \"$t\" reaches the outline of its page of ${(page.width / dp).toInt()} dp"
                var count = 0
                for (y in top until bottom) for (x in left + corner until right - corner) if (inked(x, y)) count++
                if (count == 0) problems += "$name: no number drawn"
                ink += count
            }
            inks[c] = ink
            if (day == TODAY || day == "2026-12-28") rule.onNodeWithTag("glyphs").captureRoboImage("build/screenshots/today-glyph/$name.png")
        }
        assertTrue(problems.joinToString("\n"), problems.isEmpty())
        // It grows with the text size up to 1.3 and is the same from there on.
        for (lang in Lang.entries) for (day in days) {
            fun ink(scale: Float) = inks.getValue(Case(lang, scale, day))
            assertTrue("$lang $day: larger at 1.3 than at 1.0: ${ink(1f)} ${ink(1.3f)}", ink(1.3f).zip(ink(1f)).all { (a, b) -> a > b })
            for (scale in listOf(1.5f, 1.8f, 2f)) assertEquals("$lang $day at $scale: as at 1.3", ink(1.3f), ink(scale))
        }
    }
}
