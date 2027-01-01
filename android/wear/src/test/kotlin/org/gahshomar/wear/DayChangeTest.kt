package org.gahshomar.wear

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performRotaryScrollInput
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import org.gahshomar.core.Lang
import org.gahshomar.shared.clock
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper
import java.util.concurrent.TimeUnit

private const val NEXT_DAY = "2026-12-19"

/** What the Today screen says on [TODAY] and on the day after: weekday, day and month, year. */
private fun shown(lang: Lang, day: String) = when (lang to day) {
    Lang.EN to TODAY -> listOf("Friday", "27 Azar", "1405")
    Lang.EN to NEXT_DAY -> listOf("Saturday", "28 Azar", "1405")
    Lang.FA to TODAY -> listOf("جمعه", "۲۷ آذر", "۱۴۰۵")
    else -> listOf("شنبه", "۲۸ آذر", "۱۴۰۵")
}

/** The watch app turns to the new day by itself: at midnight while it is open, and when it comes back to the front. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w227dp-h227dp-round-watch-xhdpi")
class DayChangeTest {
    @get:Rule val rule = createEmptyComposeRule()
    private val realClock = clock

    @Before fun onTheFirstDay() { clock = { TODAY } }
    @After fun realClockAgain() { clock = realClock }

    private fun open(lang: Lang): ActivityScenario<WearActivity> {
        testStore(lang)
        return ActivityScenario.launch(WearActivity::class.java).also { shows(lang, TODAY) }
    }

    private fun shows(lang: Lang, day: String) {
        rule.waitForIdle()
        val other = if (day == TODAY) NEXT_DAY else TODAY
        shown(lang, day).forEach { rule.onNodeWithText(it).assertExists() }
        shown(lang, other).take(2).forEach { rule.onNodeWithText(it).assertDoesNotExist() }
    }

    /** Open over midnight: the app's own timer turns the day, with no touch. */
    private fun openOverMidnight(lang: Lang) {
        open(lang).use {
            // Not yet midnight: the day stays.
            ShadowLooper.idleMainLooper(1, TimeUnit.SECONDS)
            shows(lang, TODAY)
            clock = { NEXT_DAY }
            ShadowLooper.idleMainLooper(millisToMidnight() + 60_000, TimeUnit.MILLISECONDS)
            shows(lang, NEXT_DAY)
        }
    }
    @Test fun openOverMidnightEn() = openOverMidnight(Lang.EN)
    @Test fun openOverMidnightFa() = openOverMidnight(Lang.FA)

    /** The timer is set again after each midnight: the second night turns the day too. */
    @Test fun theNightAfterToo() {
        open(Lang.EN).use {
            clock = { NEXT_DAY }
            ShadowLooper.idleMainLooper(millisToMidnight() + 60_000, TimeUnit.MILLISECONDS)
            shows(Lang.EN, NEXT_DAY)
            clock = { TODAY }
            ShadowLooper.idleMainLooper(25, TimeUnit.HOURS)
            shows(Lang.EN, TODAY)
        }
    }

    /** The system's midnight notice, a clock set by hand and a new time zone each turn the day while the app is open. */
    @Test fun theSystemSaysTheDayChanged() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        open(Lang.FA).use {
            var day = TODAY
            for (action in listOf(Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED)) {
                day = if (day == TODAY) NEXT_DAY else TODAY
                clock = { day }
                ctx.sendBroadcast(Intent(action))
                shows(Lang.FA, day)
            }
        }
    }

    /** In the background over midnight (behind another window, or off the screen): the new day is there on return. */
    private fun backOverMidnight(lang: Lang, away: Lifecycle.State) {
        open(lang).use {
            it.moveToState(away)
            clock = { NEXT_DAY }
            it.moveToState(Lifecycle.State.RESUMED)
            shows(lang, NEXT_DAY)
        }
    }
    @Test fun pausedOverMidnightEn() = backOverMidnight(Lang.EN, Lifecycle.State.STARTED)
    @Test fun pausedOverMidnightFa() = backOverMidnight(Lang.FA, Lifecycle.State.STARTED)
    @Test fun stoppedOverMidnightEn() = backOverMidnight(Lang.EN, Lifecycle.State.CREATED)
    @Test fun stoppedOverMidnightFa() = backOverMidnight(Lang.FA, Lifecycle.State.CREATED)

    /** Off the screen, the app neither listens nor keeps a timer. */
    @Test fun nothingRunsWhileStopped() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        open(Lang.EN).use {
            it.moveToState(Lifecycle.State.CREATED)
            val app = org.robolectric.Shadows.shadowOf(ctx as android.app.Application)
            assertEquals(emptyList<String>(), app.registeredReceivers.map { r -> r.broadcastReceiver.javaClass.name }.filter { n -> n.startsWith("org.gahshomar") })
            var asked = 0
            clock = { asked++; NEXT_DAY }
            ShadowLooper.idleMainLooper(25, TimeUnit.HOURS)
            assertEquals(0, asked)
        }
    }

    /** Coming up counts from the new day: Sara's birthday on 28 Azar is "tomorrow", then "today". */
    @Test fun comingUpFollows() {
        val f = org.gahshomar.shared.Fmt(Lang.EN, org.gahshomar.core.MonthNames.IRANIAN)
        fun row(day: String) = "28 Azar" + f.sep + f.countdownShort(day, NEXT_DAY)
        open(Lang.EN).use {
            rule.onNode(hasScrollToIndexAction()).performScrollToIndex(2)
            rule.onNodeWithText(row(TODAY)).assertExists()
            clock = { NEXT_DAY }
            ShadowLooper.idleMainLooper(millisToMidnight() + 60_000, TimeUnit.MILLISECONDS)
            rule.waitForIdle()
            rule.onNodeWithText(row(NEXT_DAY)).assertExists()
            rule.onNodeWithText(row(TODAY)).assertDoesNotExist()
        }
    }
}

/** The converter over midnight: it moves along with today, but keeps a date the user chose. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w227dp-h227dp-round-watch-xhdpi")
class ConverterDayChangeTest {
    @get:Rule val rule = createComposeRule()
    private val day = mutableStateOf(TODAY)

    private fun says(persian: String, gregorian: String, weekday: String) {
        rule.waitForIdle()
        fun text(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().config[SemanticsProperties.ContentDescription].joinToString("").substringAfterLast(", ")
        assertEquals(persian, listOf("day", "month", "year").joinToString(" ") { text("persian-$it") })
        assertEquals(gregorian, listOf("day", "month", "year").joinToString(" ") { text("gregorian-$it") })
        assertEquals(weekday, rule.onNodeWithTag("weekday").fetchSemanticsNode().config[SemanticsProperties.Text].joinToString("") { it.text })
    }

    @Test fun openedOnTodayItFollows() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, day.value) }
        rule.onNode(hasScrollToIndexAction()).performTouchInput { repeat(8) { swipeUp() } }
        rule.onNodeWithText("Convert").performSemanticsAction(SemanticsActions.OnClick)
        says("27 Azar 1405", "18 December 2026", "Friday")
        rule.runOnIdle { day.value = NEXT_DAY }
        says("28 Azar 1405", "19 December 2026", "Saturday")
    }

    /** Opened from a Coming up row, the date is the row's, before and after midnight. */
    @Test fun aChosenDateStays() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, day.value) }
        rule.onNode(hasScrollToIndexAction()).performScrollToIndex(2)
        rule.onNodeWithText("Yalda", substring = true).performClick()
        says("30 Azar 1405", "21 December 2026", "Monday")
        rule.runOnIdle { day.value = NEXT_DAY }
        says("30 Azar 1405", "21 December 2026", "Monday")
    }

    /** Turned away from today by hand, the date stays where the user left it. */
    @Test fun aTurnedDateStays() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, day.value) }
        rule.onNode(hasScrollToIndexAction()).performTouchInput { repeat(8) { swipeUp() } }
        rule.onNodeWithText("Convert").performSemanticsAction(SemanticsActions.OnClick)
        says("27 Azar 1405", "18 December 2026", "Friday")
        @OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
        repeat(3) {
            rule.onNode(androidx.compose.ui.test.isFocused()).performRotaryScrollInput { rotateToScrollVertically(80f) }
            rule.waitForIdle()
        }
        says("30 Azar 1405", "21 December 2026", "Monday")
        rule.runOnIdle { day.value = NEXT_DAY }
        says("30 Azar 1405", "21 December 2026", "Monday")
    }
}
