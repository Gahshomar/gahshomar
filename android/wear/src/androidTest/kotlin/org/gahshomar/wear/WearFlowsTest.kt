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

        // Today, then scroll through Coming up and back.
        rule.onRoot().performTouchInput { swipeUp() }
        beat(1500)
        rule.onRoot().performTouchInput { swipeUp() }
        beat(1500)
        node(hasText(f.t.widgetMonth)).performClick()
        beat(1800)

        // The month: the crown turns months, the title opens the 12 months, the crown turns years.
        crown(120f); beat(900); crown(120f); beat(900); crown(-120f); beat(900)
        rule.onAllNodes(hasText("⌄", substring = true), useUnmergedTree = true).onLast().performClick()
        beat(1500)
        crown(120f)
        beat(1500)
        node(hasText(f.monthName(mainCalendar(lang), 1).let { if (lang == Lang.EN) it.take(3) else it })).performClick()
        beat(1500)
        rule.onAllNodes(hasText("⌄", substring = true), useUnmergedTree = true).onLast().performClick()
        beat(1200)
        node(hasText(f.t.today)).performClick()
        beat(2000)
    }
}
