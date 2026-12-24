package org.gahshomar.app

import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.gahshomar.shared.Store
import org.gahshomar.shared.strings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * On a real emulator: the Rust core loads, the first run opens the tour, and a new yearly event
 * is saved, listed and kept. The app icon's menu has the shortcuts it should.
 */
@RunWith(AndroidJUnit4::class)
class SmokeTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test fun firstRunTourThenNewEvent() {
        val store = Store.get(rule.activity)
        val t = strings(store.prefs.lang)
        rule.waitUntil(10_000) { rule.onAllNodesWithTag("tour-card", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
        rule.onNodeWithText(t.tourSkip).performClick()
        rule.waitForIdle()
        assertTrue(store.tourSeen)
        assertTrue(store.book.events().size == 1)

        rule.onNodeWithTag("tour-New").performClick()
        rule.onNodeWithTag("title").performTextInput("Smoke test day")
        rule.onNodeWithTag("save").performClick()
        rule.waitForIdle()
        assertTrue(store.book.events().any { it.title == "Smoke test day" || it.titleEn == "Smoke test day" })
        rule.onNodeWithTag("calendar").performScrollToNode(androidx.compose.ui.test.hasText("Smoke test day"))
        rule.onNodeWithText("Smoke test day").assertExists()

        // The app icon's menu: a new yearly event and today, no pinned dates (rule app-icon-menu).
        val shortcuts = rule.activity.getSystemService(android.content.pm.ShortcutManager::class.java)
        assertEquals(listOf("new_event"), shortcuts.manifestShortcuts.map { it.id })
        assertEquals(listOf("today"), shortcuts.dynamicShortcuts.map { it.id })
    }
}
