package org.gahshomar.wear

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasTestTag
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
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.clock
import org.gahshomar.shared.defaultWeek
import org.gahshomar.shared.mainCalendar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
import kotlin.math.sign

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
    private fun step(en: String, fa: String) = android.util.Log.i("GahshomarFlow", "step: " + if (lang == Lang.FA) fa else en)

    private fun node(m: SemanticsMatcher) = rule.onAllNodes(m, useUnmergedTree = true).onLast()

    @Test fun watchFlows() {
        clock = { "2026-12-19" }
        val store = Store.get(InstrumentationRegistry.getInstrumentation().targetContext)
        store.prefs = Prefs(lang, mainCalendar(lang), true, defaultWeek(lang), MonthNames.IRANIAN)
        android.util.Log.i("GahshomarFlow", "start")
        ActivityScenario.launch(WearActivity::class.java)
        rule.waitUntil(20_000) { runCatching { rule.onAllNodes(androidx.compose.ui.test.isRoot()).fetchSemanticsNodes().isNotEmpty() }.getOrDefault(false) }
        beat(2500)

        // Each step() is written on the video as a caption (scripts/record-flows.sh).
        step("Today, then swipe up to Coming up", "امروز، سپس کشیدن به بالا تا پیش رو")
        rule.onRoot().performTouchInput { swipeUp() }
        beat(1500)
        rule.onRoot().performTouchInput { swipeUp() }
        beat(1500)
        step("Tap Convert: today in both calendars", "زدن روی تبدیل: امروز در هر دو تقویم")
        node(hasText(f.t.convert)).performClick()
        beat(1800)
        says("persian", 28, 9, 1405)

        step("Crown: the chosen part, here the Persian day", "تاج ساعت: بخش برگزیده، اینجا روز شمسی")
        repeat(3) { crown(1) }
        repeat(2) { crown(-1) }
        says("persian", 29, 9, 1405)
        step("Tap the Gregorian month, then turn the crown", "زدن روی ماه میلادی، سپس چرخاندن تاج")
        part("gregorian-month").performTouchInput { click() }
        beat(900)
        repeat(3) { crown(1) }
        says("gregorian", 20, 3, 2026)
        step("Slide a finger up on the Persian year", "کشیدن انگشت به بالا روی سال شمسی")
        slide("persian-year", 4)
        step("Slide a finger down on the Persian month", "کشیدن انگشت به پایین روی ماه شمسی")
        slide("persian-month", -3)
        beat(1800)
    }

    private fun part(tag: String) = rule.onAllNodes(hasTestTag(tag)).onLast()
    private val density get() = InstrumentationRegistry.getInstrumentation().targetContext.resources.displayMetrics.density

    /** One value of the crown: a little more than a picker's height, or one click on an emulator whose crown clicks. */
    private fun crown(n: Int) {
        node(isFocused()).performRotaryScrollInput { rotateToScrollVertically(n * 40 * density) }
        beat(900)
    }

    /** Slides a finger `n` values up (or down) on a part in real time, and lets go. */
    private fun slide(tag: String, n: Int) {
        val before = value(tag)
        val way = -sign(n.toFloat())
        part(tag).performTouchInput { down(center); moveBy(Offset(0f, way * viewConfiguration.touchSlop)) }
        repeat(abs(n) * 8) { part(tag).performTouchInput { moveBy(Offset(0f, way * height / 8f)) }; Thread.sleep(40) }
        repeat(3) { part(tag).performTouchInput { moveBy(Offset.Zero, 100) } } // stands still, so letting go does not throw it
        part(tag).performTouchInput { up() }
        beat(900)
        assertNotEquals("$tag did not move", before, value(tag))
    }

    /** A part's value, from what a screen reader says for it: "Persian, Day, 28". */
    private fun value(tag: String) = part(tag).fetchSemanticsNode().config[SemanticsProperties.ContentDescription].joinToString("").substringAfterLast(if (lang == Lang.FA) "، " else ", ")

    private fun says(cal: String, day: Int, month: Int, year: Int) {
        val kind = if (cal == "persian") CalendarKind.PERSIAN else CalendarKind.GREGORIAN
        assertEquals(listOf(f.num(day), f.monthName(kind, month), f.num(year)), listOf("day", "month", "year").map { value("$cal-$it") })
    }
}
