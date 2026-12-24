package org.gahshomar.app

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.Lang
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * "Saved" is shown once: it is taken from the state as it shows, so a screen rebuilt by a
 * language or theme change does not show it again (it did on Android 8).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h915dp-xxhdpi")
class MessageTest {
    @get:Rule val rule = createComposeRule()

    @Test fun messageIsOneShot() {
        val s = testState(Lang.EN)
        s.store.tourSeen = true
        rule.setContent { GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) } }
        rule.runOnIdle { s.message = "Saved" }
        rule.waitForIdle()
        rule.onNodeWithText("Saved").assertExists()
        assertNull(s.message)
    }

    @Test fun messageDoesNotComeBackAfterSettings() {
        val s = testState(Lang.EN)
        s.store.tourSeen = true
        rule.setContent { GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) } }
        rule.runOnIdle { s.message = "Saved" }
        rule.waitForIdle()
        rule.onNodeWithText("Saved").assertExists()
        rule.runOnIdle { s.settings = true }
        rule.waitForIdle()
        rule.runOnIdle { s.settings = false }
        rule.waitForIdle()
        rule.onNodeWithText("Saved").assertDoesNotExist()
    }

    @Test fun aNewerMessageTakesThePlaceOfTheOneThatShows() {
        val s = testState(Lang.EN)
        s.store.tourSeen = true
        rule.setContent { GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) } }
        rule.runOnIdle { s.message = "Saved" }
        rule.waitForIdle()
        rule.runOnIdle { s.message = "Dates added to Work: 100" }
        rule.waitForIdle()
        rule.onNodeWithText("Dates added to Work: 100").assertExists()
        rule.onNodeWithText("Saved").assertDoesNotExist()
    }
}
