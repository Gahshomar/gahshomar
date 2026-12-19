package org.gahshomar.wear

import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performRotaryScrollInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.clock
import org.gahshomar.shared.defaultWeek
import org.gahshomar.shared.mainCalendar
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The watch app's flows at a watchable pace, for the review videos CI records (`-e lang fa|en`). */
@OptIn(ExperimentalTestApi::class)
@RunWith(AndroidJUnit4::class)
class WearFlowsTest {
    @get:Rule val rule = createEmptyComposeRule()

    private val lang = if (InstrumentationRegistry.getArguments().getString("lang") == "en") Lang.EN else Lang.FA
    private val f = Fmt(lang, MonthNames.IRANIAN)

    private fun beat(ms: Long = 1200) {
        rule.waitForIdle()
        Thread.sleep(ms)
    }

    /** Logs a caption: the recording script writes it on the video from this moment on. */
    private fun step(caption: String) = android.util.Log.i("GahshomarFlow", "step: $caption")

    /** The month screen's title ("Month Year ⌄", or "Year ⌄" over the 12 months). */
    private fun title(containing: String = "") =
        node(hasText("⌄", substring = true).let { if (containing.isEmpty()) it else it.and(hasText(containing, substring = true)) })

    private fun node(m: SemanticsMatcher) = rule.onAllNodes(m, useUnmergedTree = true).onLast()

    private fun crown(px: Float) {
        rule.onAllNodes(isFocused()).onLast().performRotaryScrollInput { rotateToScrollVertically(px) }
        beat(900)
    }

    @Test fun watchFlows() {
        clock = { "2026-12-19" }
        val store = Store.get(InstrumentationRegistry.getInstrumentation().targetContext)
        store.prefs = Prefs(lang, mainCalendar(lang), true, defaultWeek(lang), MonthNames.IRANIAN)
        android.util.Log.i("GahshomarFlow", "start")
        ActivityScenario.launch(WearActivity::class.java)
        rule.waitUntil(20_000) { runCatching { rule.onAllNodes(androidx.compose.ui.test.isRoot()).fetchSemanticsNodes().isNotEmpty() }.getOrDefault(false) }
        beat(2500)

        // Each step() is written on the video as a caption (scripts/record-flows.sh).
        step("Today, then swipe up to Coming up")
        rule.onRoot().performTouchInput { swipeUp() }
        beat(1500)
        rule.onRoot().performTouchInput { swipeUp() }
        beat(1500)
        step("Tap Month")
        node(hasText(f.t.widgetMonth)).performClick()
        beat(1800)

        val cal = mainCalendar(lang)
        val (y0, y1) = if (lang == Lang.EN) 2027 to 2028 else 1405 to 1406
        step("Crown: next month"); crown(120f)
        step("Crown: next month"); crown(120f)
        step("Crown: back a month"); crown(-120f)
        step("Tap the title: the year and its 12 months")
        title().performClick()
        beat(1800)
        title(f.num(y0)).assertExists()
        node(androidx.compose.ui.test.hasContentDescription(f.t.months)).assertExists()
        step("Crown: next year (${y0} to ${y1})")
        crown(120f)
        beat(1200)
        title(f.num(y1)).assertExists()
        step("Crown: back a year")
        crown(-120f)
        beat(1200)
        title(f.num(y0)).assertExists()
        step("Crown: next year again")
        crown(120f)
        beat(1200)
        step("Tap ${f.monthName(cal, 1)}")
        node(hasText(f.monthName(cal, 1).let { if (lang == Lang.EN) it.take(3) else it })).performClick()
        beat(1800)
        title(f.monthName(cal, 1)).assertExists()
        step("Tap the title, then Today")
        title().performClick()
        beat(1200)
        node(hasText(f.t.today)).performClick()
        beat(2000)
    }
}
