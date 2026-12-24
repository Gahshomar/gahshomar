package org.gahshomar.app

import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.semantics.SemanticsActions
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ApplicationProvider
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.Lang
import org.gahshomar.shared.Store
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Desktop windows: the mouse and the keyboard do what a finger does. */
@OptIn(ExperimentalTestApi::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w1280dp-h720dp-land-mdpi")
class DesktopTest {
    @get:Rule val rule = createComposeRule()

    private lateinit var keys: InputModeManager
    private fun show() = testState(Lang.EN).also { s ->
        rule.setContent {
            keys = LocalInputModeManager.current
            GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) }
        }
        rule.waitForIdle()
    }

    @Test fun tabAndEnterReachAndPickADay() {
        val s = show()
        val day = hasContentDescription(s.fmt.long("2026-12-24", s.cal), substring = true)
        // The first key press ends touch mode on a device; a test has to say so.
        rule.runOnIdle { keys.requestInputMode(InputMode.Keyboard) }
        var steps = 0
        while (rule.onAllNodes(isFocused() and day).fetchSemanticsNodes().isEmpty() && steps++ < 80) {
            rule.onRoot().performKeyInput { pressKey(Key.Tab) }
            rule.waitForIdle()
        }
        rule.onNode(day and isFocused()).assertIsFocused()
        rule.onRoot().performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals("2026-12-24", s.sel)
    }

    @Test fun arrowKeysResizeThePane() {
        val s = show()
        rule.onNodeWithTag("divider").performSemanticsAction(SemanticsActions.RequestFocus)
        rule.onNodeWithTag("divider").performKeyInput { pressKey(Key.DirectionLeft) }
        rule.waitForIdle()
        assertEquals(384f, s.store.sideWidth, 1f)
        rule.onNodeWithTag("divider").performKeyInput { pressKey(Key.DirectionRight); pressKey(Key.DirectionRight) }
        rule.waitForIdle()
        assertEquals(336f, s.store.sideWidth, 1f)
    }

    @Test fun mousePicksADayAndReordersPins() {
        val s = show()
        rule.onNode(hasContentDescription(s.fmt.long("2026-12-24", s.cal), substring = true)).performMouseInput { click() }
        rule.waitForIdle()
        assertEquals("2026-12-24", s.sel)
        val before = s.pins
        rule.onNodeWithTag("handle-" + before[0], useUnmergedTree = true).performMouseInput {
            moveTo(center); press()
            repeat(20) { moveBy(androidx.compose.ui.geometry.Offset(0f, 4f)) }
            release()
        }
        rule.waitForIdle()
        assertEquals(listOf(before[1], before[0], before[2]), s.pins)
    }
}

/** The real activity in a window that changes size: it is not restarted, and what was open stays. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w1280dp-h720dp-land-mdpi")
class ResizeTest {
    init { Store.get(ApplicationProvider.getApplicationContext()).tourSeen = true }
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test fun resizingKeepsTheActivity() {
        val activity = rule.activity
        rule.onNodeWithTag("divider").assertExists()
        for (size in listOf("w500dp-h400dp", "w400dp-h900dp", "w1024dp-h720dp", "w884dp-h884dp", "w1920dp-h1000dp")) {
            RuntimeEnvironment.setQualifiers("+$size")
            rule.activityRule.scenario.onActivity { it.onConfigurationChanged(it.resources.configuration) }
            rule.waitForIdle()
            assertSame(activity, rule.activity)
        }
        val info = activity.packageManager.getActivityInfo(activity.componentName, 0)
        val own = android.content.pm.ActivityInfo.CONFIG_SCREEN_SIZE or android.content.pm.ActivityInfo.CONFIG_SMALLEST_SCREEN_SIZE or
            android.content.pm.ActivityInfo.CONFIG_SCREEN_LAYOUT or android.content.pm.ActivityInfo.CONFIG_ORIENTATION or android.content.pm.ActivityInfo.CONFIG_DENSITY
        assertTrue("the window's changes restart the app", info.configChanges and own == own)
    }
}

/** The Persian app on an English device: every window it opens starts right to left. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "en-" + PHONE)
class DialogWindowTest {
    init {
        val s = Store.get(ApplicationProvider.getApplicationContext())
        s.tourSeen = true; s.prefs = s.prefs.copy(lang = Lang.FA)
    }
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test fun formOpensRightToLeftWithReadableStatusBar() {
        assertEquals(android.view.View.LAYOUT_DIRECTION_RTL, rule.activity.resources.configuration.layoutDirection)
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("tour-New").performSemanticsAction(SemanticsActions.OnClick)
        // The very first frame: the close button is at the right, Save at the left.
        val closeButton = rule.onAllNodes(hasContentDescription("انصراف"))
        for (i in 0 until 10) { rule.mainClock.advanceTimeByFrame(); if (closeButton.fetchSemanticsNodes().isNotEmpty()) break }
        val close = closeButton[0].fetchSemanticsNode().positionInRoot.x
        val save = rule.onNodeWithTag("save").fetchSemanticsNode().positionInRoot.x
        assertTrue("mirrored: close at $close, save at $save", close > save)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        val dialog = org.robolectric.shadows.ShadowDialog.getLatestDialog().window!!
        assertTrue(androidx.core.view.WindowCompat.getInsetsController(dialog, dialog.decorView).isAppearanceLightStatusBars)
    }

    @Test fun aNewLanguageTurnsTheWindow() {
        rule.runOnIdle { ViewModelProvider(rule.activity)[StateHolder::class.java].state.run { settings = true; updatePrefs(prefs.copy(lang = Lang.EN)) } }
        rule.waitForIdle()
        rule.activityRule.scenario.onActivity {
            assertEquals(android.view.View.LAYOUT_DIRECTION_LTR, it.resources.configuration.layoutDirection)
            assertTrue("Settings stays open", ViewModelProvider(it)[StateHolder::class.java].state.settings)
        }
    }
}
