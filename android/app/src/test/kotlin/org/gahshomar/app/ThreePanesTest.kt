package org.gahshomar.app

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeRight
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Windows of 1440 dp and wider: month | pinned dates | the selected day, both handles resize. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = WIDE)
class ThreePanesTest {
    @get:Rule val rule = createComposeRule()

    private fun show(lang: Lang, dark: Boolean = false) = testState(lang).also { s ->
        s.select("2026-12-21")
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
    }

    @Test fun threePanesWithBothDateColumns() {
        val s = show(Lang.EN)
        rule.onNodeWithTag("three-panes").assertIsDisplayed()
        // Each calendar's date in its own column, and each column named.
        for (cal in CalendarKind.entries) {
            // (also on the calendar switch, so: at least two)
            assertTrue(rule.onAllNodesWithText(s.fmt.calName(cal)).fetchSemanticsNodes().size >= 2)
            for (p in s.pins) assertTrue(rule.onAllNodesWithText(s.fmt.long(p, cal), substring = true).fetchSemanticsNodes().isNotEmpty())
        }
        rule.onNodeWithText(s.fmt.t.onThisDay).assertIsDisplayed()
        rule.onNodeWithText(s.fmt.t.editorNew).assertIsDisplayed()
    }

    @Test fun handlesResizeAndAreRemembered() {
        val s = show(Lang.EN)
        val before = s.store.monthWidth
        rule.onNodeWithTag("divider-month").performTouchInput { swipeRight(startX = centerX, endX = centerX + 200f) }
        rule.waitForIdle()
        assertTrue("month pane width saved: ${s.store.monthWidth}", s.store.monthWidth > before)
        val side = s.store.sideWidth
        rule.onNodeWithTag("divider").performTouchInput { swipeRight(startX = centerX, endX = centerX + 150f) }
        rule.waitForIdle()
        assertTrue("day pane narrower: ${s.store.sideWidth} < $side", s.store.sideWidth in 1f..(if (side > 0f) side else 376f) - 1f)
    }

    @Test fun shotFa() { show(Lang.FA); rule.onRoot().captureRoboImage("build/screenshots/tablet-wide-fa-light.png") }
    @Test fun shotEn() { show(Lang.EN, dark = true); rule.onRoot().captureRoboImage("build/screenshots/tablet-wide-en-dark.png") }
}

const val WIDE = "w1600dp-h1000dp-land-xhdpi"
