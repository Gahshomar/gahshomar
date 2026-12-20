package org.gahshomar.app

import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.Lang
import org.gahshomar.shared.TourStep
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The phone's Pinned tab: the month grid is on top, and a tap on a day pins or unpins it. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class PinnedTabTest {
    @get:Rule val rule = createComposeRule()

    @Test fun tapOnADayPinsAndUnpinsIt() {
        val s = testState(Lang.EN)
        s.tab = Tab.Pinned
        rule.setContent { GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) } }
        val day = "2026-12-24"
        val cell = rule.onNode(hasContentDescription(s.fmt.long(day, s.cal), substring = true))
        assertFalse(day in s.pins)
        cell.performClick()
        rule.waitForIdle()
        assertTrue(day in s.pins)
        rule.onRoot().captureRoboImage("build/screenshots/phone-pinned-en-after-tap.png")
        cell.performClick()
        rule.waitForIdle()
        assertFalse(day in s.pins)
    }
}

/** Landscape phones: rail, grid beside the list; the tour's New step rings the rail's button. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w915dp-h411dp-land-xxhdpi")
class PhoneLandscapeScreenshots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String, lang: Lang, dark: Boolean = false, setup: (org.gahshomar.app.ui.AppState) -> Unit) {
        val s = testState(lang)
        setup(s)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
        if (lang == Lang.FA) assertPersianDigits(rule)
    }

    @Test fun tourNewFa() = shot("phone-land-tour-new-fa", Lang.FA) { it.tour = TourStep.New }
    @Test fun tourNewEn() = shot("phone-land-tour-new-en", Lang.EN) { it.tour = TourStep.New }
    @Test fun calendarFa() = shot("phone-land-calendar-fa", Lang.FA) {}
    @Test fun pinnedEn() = shot("phone-land-pinned-en", Lang.EN) { it.tab = Tab.Pinned }
    @Test fun calendarFaDark() = shot("phone-land-calendar-fa-dark", Lang.FA, dark = true) {}
    @Test fun calendarEnDark() = shot("phone-land-calendar-en-dark", Lang.EN, dark = true) {}
    @Test fun pinnedFaDark() = shot("phone-land-pinned-fa-dark", Lang.FA, dark = true) { it.tab = Tab.Pinned }
    @Test fun pinnedEnDark() = shot("phone-land-pinned-en-dark", Lang.EN, dark = true) { it.tab = Tab.Pinned }
}
