package org.gahshomar.app

import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.UiDevice
import org.gahshomar.core.CalendarKind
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

/**
 * The main things a person does, at a watchable pace, for the review videos: CI records the
 * screen while this runs (`-e lang fa|en`), once per window size. It also fails if a step's
 * control is missing.
 */
@RunWith(AndroidJUnit4::class)
class FlowsTest {
    @get:Rule val rule = createEmptyComposeRule()

    private val lang = if (InstrumentationRegistry.getArguments().getString("lang") == "en") Lang.EN else Lang.FA
    private val f = Fmt(lang, MonthNames.IRANIAN)
    private val t = f.t
    private val device get() = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())

    private fun beat(ms: Long = 1100) {
        rule.waitForIdle()
        Thread.sleep(ms)
    }

    private fun tap(n: SemanticsNodeInteraction, ms: Long = 1100) {
        n.performClick()
        beat(ms)
    }

    private fun node(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).onLast()

    private fun exists(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun day(iso: String, cal: CalendarKind) = node(hasContentDescription(f.long(iso, cal), substring = true))

    @Test fun mainFlows() {
        clock = { "2026-12-19" }
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext
        val store = Store.get(ctx)
        store.prefs = Prefs(lang, mainCalendar(lang), true, defaultWeek(lang), MonthNames.IRANIAN)
        store.tourSeen = false
        ActivityScenario.launch(MainActivity::class.java)
        beat(2500)

        // First run: the tour, a few steps, then skip.
        rule.waitUntil(10_000) { exists(hasTestTag("tour-card")) }
        repeat(4) { tap(node(hasText(t.tourNext)), 1600) }
        tap(node(hasText(t.tourSkip)))

        // Pick Yalda in the grid and pin it.
        tap(day("2026-12-21", CalendarKind.PERSIAN))
        tap(node(hasTestTag("tour-Pin")))

        // Move month by month, then pick a month from the 3x4 grid and a year from the list.
        repeat(3) { tap(node(hasContentDescription(t.nextMonth)), 800) }
        tap(node(hasContentDescription(t.month + ":", substring = true)))
        tap(node(hasText(f.monthName(CalendarKind.PERSIAN, 1))))
        tap(node(hasContentDescription(t.year + ":", substring = true)))
        tap(node(hasText(f.num(1406))))
        // Nowruz 1406, pinned too.
        tap(day("2027-03-21", CalendarKind.PERSIAN))
        tap(node(hasTestTag("tour-Pin")))

        // Switch to the Gregorian month and back, then Today.
        tap(node(hasText(f.calName(CalendarKind.GREGORIAN))), 1500)
        tap(node(hasText(f.calName(CalendarKind.PERSIAN))))
        tap(node(hasTestTag("tour-Today")))

        // The pinned dates: their own tab on phones, under the month on big screens.
        if (exists(hasText(t.pinnedTab))) {
            tap(node(hasText(t.pinnedTab)), 2500)
            tap(node(hasText(t.calendarTab)))
        } else {
            beat(1500)
        }

        // A new yearly event.
        tap(node(hasTestTag("tour-New")))
        node(hasTestTag("title")).performTextInput(if (lang == Lang.FA) "تولد آرش" else "Arash's birthday")
        beat(800)
        tap(node(hasTestTag("save")), 1800)

        // Settings, then back.
        tap(node(hasTestTag("tour-Settings")), 2000)
        device.pressBack()
        beat()
    }
}
