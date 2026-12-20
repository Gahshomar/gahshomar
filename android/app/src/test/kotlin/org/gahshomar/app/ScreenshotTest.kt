package org.gahshomar.app

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import com.github.takahirom.roborazzi.ExperimentalRoborazziApi
import com.github.takahirom.roborazzi.captureRoboImage
import com.github.takahirom.roborazzi.captureScreenRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.Lang
import org.gahshomar.shared.TourStep
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.RobolectricTestRunner

/**
 * Pictures of every screen, in Persian and English, light and dark, for the visual review
 * before each release. They land in app/build/screenshots/.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class PhoneScreenshots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String, lang: Lang, dark: Boolean, setup: (AppState) -> Unit = {}) {
        val s = testState(lang)
        setup(s)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
    }

    @Test fun calendarFa() = shot("phone-calendar-fa-light", Lang.FA, false)
    @Test fun calendarEn() = shot("phone-calendar-en-dark", Lang.EN, true)
    @Test fun pinnedFa() = shot("phone-pinned-fa-light", Lang.FA, false) { it.tab = Tab.Pinned }
    @Test fun pinnedEn() = shot("phone-pinned-en-dark", Lang.EN, true) { it.tab = Tab.Pinned }
    @Test fun editorEn() = shot("phone-editor-en-light", Lang.EN, false) { it.edit(it.store.book.get("s1")!!) }
    @Test fun editorFa() = shot("phone-editor-fa-dark", Lang.FA, true) { it.newEvent() }
    @Test fun exportEn() = shot("phone-export-en-light", Lang.EN, false) { it.exporting = true }
    @Test fun settingsFa() = shot("phone-settings-fa-light", Lang.FA, false) { it.settings = true }
    @Test fun settingsEn() = shot("phone-settings-en-dark", Lang.EN, true) { it.settings = true }
    /** The week-start list open, dialog included: Saturday, Sunday, Monday. */
    @OptIn(ExperimentalRoborazziApi::class)
    private fun weekOpen(name: String, lang: Lang, dark: Boolean) {
        val s = testState(lang)
        s.settings = true
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onNodeWithText(s.fmt.t.weekStart).performClick()
        rule.waitForIdle()
        captureScreenRoboImage("build/screenshots/$name.png")
    }

    @Test fun weekStartFa() = weekOpen("phone-settings-week-open-fa-light", Lang.FA, false)
    @Test fun weekStartEn() = weekOpen("phone-settings-week-open-en-dark", Lang.EN, true)
    @Test fun tourFirstFa() = shot("phone-tour-fa-1", Lang.FA, false) { it.tour = TourStep.Calendar }
    @Test fun tourEventsEn() = shot("phone-tour-en-7", Lang.EN, true) { it.tour = TourStep.Events }
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = TABLET)
class TabletScreenshots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String, lang: Lang, dark: Boolean, setup: (AppState) -> Unit = {}) {
        val s = testState(lang)
        setup(s)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
    }

    @Test fun boardFa() = shot("tablet-board-fa-light", Lang.FA, false) { it.select("2026-12-21") }
    @Test fun boardEn() = shot("tablet-board-en-dark", Lang.EN, true) { it.select("2026-12-21") }
    @Test fun editorEn() = shot("tablet-editor-en-light", Lang.EN, false) { it.newEvent() }
    @Test fun tourPinsFa() = shot("tablet-tour-fa-11", Lang.FA, false) { it.tour = TourStep.Pins }
}

const val PHONE = "w412dp-h915dp-xxhdpi"
const val TABLET = "w1280dp-h800dp-land-xhdpi"
