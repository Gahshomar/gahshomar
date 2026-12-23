package org.gahshomar.app

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.Weekday
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.strings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

private val PINS = listOf("2027-05-04", "2026-12-25", "2027-03-21")
private val PREFS = Prefs(Lang.EN, CalendarKind.PERSIAN, false, Weekday.SUNDAY, MonthNames.AFGHAN)

/**
 * Two halves run by scripts/kept-after-update.sh, which kills the app and installs it again as an
 * update in between: [change] uses the app, [kept] finds everything again.
 */
@RunWith(AndroidJUnit4::class)
class KeptTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test fun change() {
        val s = rule.activity.let { androidx.lifecycle.ViewModelProvider(it)[StateHolder::class.java].state }
        val t = strings(s.prefs.lang)
        rule.waitUntil(10_000) { rule.onAllNodesWithTag("tour-card", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
        rule.onNodeWithText(t.tourSkip).performClick()
        rule.runOnIdle {
            s.setPinOrder(emptyList())
            PINS.reversed().forEach { s.togglePin(it) }
            s.setPinOrder(PINS)
            s.updatePrefs(PREFS)
            s.store.sideWidth = 311f
            s.store.monthWidth = 512f
            val sample = s.store.book.events().single()
            s.store.remove(sample.id)
            assertEquals(null, s.store.upsert(sample.copy(id = "mine", title = "Kept day", titleEn = null, sample = false)))
        }
        rule.waitForIdle()
    }

    @Test fun kept() {
        val store = Store.get(rule.activity)
        assertEquals(PINS, store.pins)
        assertEquals(PREFS, store.prefs)
        assertEquals(listOf("Kept day"), store.book.events().map { it.title })
        assertEquals(311f, store.sideWidth)
        assertEquals(512f, store.monthWidth)
        assertTrue(store.tourSeen)
        assertTrue(rule.onAllNodesWithTag("tour-card", useUnmergedTree = true).fetchSemanticsNodes().isEmpty())
        rule.onNodeWithText(strings(Lang.EN).pinnedTab).performClick()
        rule.onNodeWithTag("pins").assertIsDisplayed()
    }
}
