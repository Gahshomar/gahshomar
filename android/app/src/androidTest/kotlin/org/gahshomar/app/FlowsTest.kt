package org.gahshomar.app

import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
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
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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
    private var f = Fmt(lang, MonthNames.IRANIAN)
    private val t get() = f.t
    private val device get() = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())

    private fun beat(ms: Long = 1100) {
        rule.waitForIdle()
        Thread.sleep(ms)
    }

    /** Each step is written on the video as a caption (scripts/record-flows.sh). */
    private fun step(caption: String) = android.util.Log.i("GahshomarFlow", "step: $caption")

    private fun tap(n: SemanticsNodeInteraction, ms: Long = 1100) {
        // Small screens: bring it into view first (Settings rows can sit below the fold).
        runCatching { n.performScrollTo() }
        rule.waitForIdle()
        n.performClick()
        beat(ms)
    }

    private fun node(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).onLast()

    private fun exists(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    /** A day cell, whichever calendar the grid shows. */
    @Suppress("UNUSED_PARAMETER")
    private fun day(iso: String, cal: CalendarKind) = node(
        hasContentDescription(f.long(iso, CalendarKind.PERSIAN), substring = true) or
            hasContentDescription(f.long(iso, CalendarKind.GREGORIAN), substring = true),
    )

    @Test fun mainFlows() {
        clock = { "2026-12-19" }
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext
        val store = Store.get(ctx)
        store.prefs = Prefs(lang, mainCalendar(lang), true, defaultWeek(lang), MonthNames.IRANIAN)
        store.tourSeen = false
        android.util.Log.i("GahshomarFlow", "start")
        ActivityScenario.launch(MainActivity::class.java)
        beat(2500)

        // First run: the tour, a few steps, then skip.
        step("First run: the tour, a few steps, then Skip")
        rule.waitUntil(10_000) { exists(hasTestTag("tour-card")) }
        repeat(4) { tap(node(hasText(t.tourNext)), 1600) }
        tap(node(hasText(t.tourSkip)))

        // Pick Yalda in the grid and pin it.
        step("Tap Yalda (30 Azar) in the grid, then Pin")
        tap(day("2026-12-21", CalendarKind.PERSIAN))
        tap(node(hasTestTag("tour-Pin")))

        // Move month by month, then pick a month from the 3x4 grid and a year from the list.
        step("Next month x3, then the month menu (3x4 grid)")
        repeat(3) { tap(node(hasContentDescription(t.nextMonth)), 800) }
        tap(node(hasContentDescription(t.month + ":", substring = true)))
        // Nowruz: Farvardin 1406 in Persian, March 2027 in English (each language's own calendar).
        val main = mainCalendar(lang)
        tap(node(hasText(f.monthName(main, if (main == CalendarKind.PERSIAN) 1 else 3))))
        step("Year menu: pick the next year")
        tap(node(hasContentDescription(t.year + ":", substring = true)))
        tap(node(hasText(f.num(if (main == CalendarKind.PERSIAN) 1406 else 2027))))
        // Nowruz 1406, pinned too.
        step("Tap Nowruz (1 Farvardin 1406), then Pin")
        tap(day("2027-03-21", CalendarKind.PERSIAN))
        tap(node(hasTestTag("tour-Pin")))

        // Switch to the Gregorian month and back, then Today.
        step("Switch to Gregorian and back, then Today")
        tap(node(hasText(f.calName(CalendarKind.GREGORIAN))), 1500)
        tap(node(hasText(f.calName(CalendarKind.PERSIAN))))
        tap(node(hasTestTag("tour-Today")))

        // The pinned dates: their own tab on phones, under the month on big screens.
        step("Pinned dates: both calendars, days between")
        if (exists(hasText(t.pinnedTab))) {
            tap(node(hasText(t.pinnedTab)), 2500)
            tap(node(hasText(t.calendarTab)))
        } else {
            beat(1500)
        }

        // A new yearly event.
        step("New yearly event: type a title, Save")
        tap(node(hasTestTag("tour-New")))
        node(hasTestTag("title")).performTextInput(if (lang == Lang.FA) "تولد آرش" else "Arash's birthday")
        beat(800)
        tap(node(hasTestTag("save")), 1800)

        settings(store)
    }

    private fun count(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().size

    private fun openSettings() = tap(node(hasTestTag("tour-Settings")), 1800)
    private fun closeSettings() = tap(node(hasContentDescription(t.back)), 1800)
    private fun choose(row: String, option: String) {
        tap(node(hasText(row)), 1200)
        tap(node(hasText(option)), 1200)
    }

    /** Every setting, changed on camera; each change is checked where it shows, then undone. */
    private fun settings(store: Store) {
        val yalda = if (lang == Lang.FA) "یلدا" else "Yalda"
        tap(day("2026-12-21", CalendarKind.PERSIAN))

        // Cultural occasions off: Yalda leaves the day, the list and the grid; then on again.
        step("Settings: cultural occasions off, Yalda disappears; then on")
        val before = count(hasText(yalda, substring = true))
        assertTrue("Yalda is not on screen", before > 0)
        openSettings()
        tap(node(hasText(t.occasions)), 1500)
        closeSettings()
        beat(1200)
        assertTrue("Yalda still shows with occasions off", count(hasText(yalda, substring = true)) < before)
        openSettings()
        tap(node(hasText(t.occasions)), 1500)
        closeSettings()
        assertEquals(before, count(hasText(yalda, substring = true)))

        // Afghan month names: Azar becomes Qaws in the month title; then back to Iranian names.
        step("Settings: Afghan month names (Azar becomes Qaws); then back")
        val afghan = Fmt(lang, MonthNames.AFGHAN).monthName(CalendarKind.PERSIAN, 9)
        val iranian = f.monthName(CalendarKind.PERSIAN, 9)
        openSettings()
        choose(t.monthNames, t.namesAfghan)
        closeSettings()
        beat(800)
        assertTrue("No Afghan month name", count(hasText(afghan, substring = true)) > 0)
        assertEquals(0, count(hasText(iranian, substring = true)))
        openSettings()
        choose(t.monthNames, t.namesIranian)
        closeSettings()
        assertTrue(count(hasText(iranian, substring = true)) > 0)

        // Week start: the grid's first column changes; then back.
        step("Settings: week starts on another day; then back")
        val week = store.prefs.week
        val other = if (week == org.gahshomar.core.Weekday.SUNDAY) 0 else 2
        openSettings()
        choose(t.weekStart, t.weekDays[other])
        closeSettings()
        beat(1200)
        assertTrue(store.prefs.week != week)
        openSettings()
        choose(t.weekStart, t.weekDays[listOf(org.gahshomar.core.Weekday.SATURDAY, org.gahshomar.core.Weekday.MONDAY, org.gahshomar.core.Weekday.SUNDAY).indexOf(week)])
        closeSettings()
        assertEquals(week, store.prefs.week)

        // Language: the whole app switches; then back.
        step("Settings: language switches the whole app; then back")
        val otherLang = if (lang == Lang.FA) Lang.EN else Lang.FA
        openSettings()
        choose(t.language, if (otherLang == Lang.FA) "فارسی" else "English")
        f = Fmt(otherLang, MonthNames.IRANIAN)
        beat(800)
        assertTrue("Settings did not switch language", count(hasText(t.settings)) > 0)
        closeSettings()
        beat(1500)
        assertTrue(count(hasText(t.calendarTab)) + count(hasContentDescription(t.nextMonth)) > 0)
        openSettings()
        choose(t.language, if (lang == Lang.FA) "فارسی" else "English")
        f = Fmt(lang, MonthNames.IRANIAN)
        closeSettings()
        assertTrue(count(hasContentDescription(t.nextMonth)) > 0)

        // Dark theme follows the system: switched on the device, the app follows; then light.
        // The activity is rebuilt on each switch, and waitForIdle can then hang: wait for the
        // month controls to come back instead.
        for ((cmd, night) in listOf("yes" to true, "no" to false)) {
            step(if (night) "Dark mode on the device: the app follows" else "Light mode again")
            device.executeShellCommand("cmd uimode night $cmd")
            Thread.sleep(1500)
            rule.waitUntil(15_000) { runCatching { count(hasContentDescription(t.nextMonth)) > 0 }.getOrDefault(false) }
            val mode = androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext
                .resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK
            assertTrue(mode == if (night) android.content.res.Configuration.UI_MODE_NIGHT_YES else android.content.res.Configuration.UI_MODE_NIGHT_NO)
            Thread.sleep(if (night) 2500 else 1500)
        }

        // Show the tour again from Settings.
        step("Settings: show the tour again")
        openSettings()
        tap(node(hasText(t.tourAgain)), 1800)
        assertTrue(count(hasTestTag("tour-card")) > 0)
        tap(node(hasText(t.tourSkip)))
    }
}
