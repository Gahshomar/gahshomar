package org.gahshomar.app

import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onNodeWithTag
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
        if (lang == Lang.FA) assertPersianDigits(rule)
    }

    @Test fun calendarFa() = shot("phone-calendar-fa-light", Lang.FA, false)
    @Test fun calendarEn() = shot("phone-calendar-en-dark", Lang.EN, true)
    @Test fun calendarDarkFa() = shot("phone-calendar-fa-dark", Lang.FA, true)
    @Test fun calendarLightEn() = shot("phone-calendar-en-light", Lang.EN, false)
    @Test @Config(qualifiers = "w360dp-h640dp-420dpi") fun calendarCompactEn() = shot("phone-compact-calendar-en-dark", Lang.EN, true)
    @Test @Config(qualifiers = "w360dp-h640dp-420dpi") fun calendarCompactFa() = shot("phone-compact-calendar-fa-dark", Lang.FA, true)
    @Test fun pinnedFa() = shot("phone-pinned-fa-light", Lang.FA, false) { it.tab = Tab.Pinned }
    @Test fun pinnedEn() = shot("phone-pinned-en-dark", Lang.EN, true) { it.tab = Tab.Pinned }
    @Test fun editorEn() = shot("phone-editor-en-light", Lang.EN, false) { it.edit(it.store.book.get("s1")!!) }
    @Test fun editorFa() = shot("phone-editor-fa-dark", Lang.FA, true) { it.newEvent() }
    @Test fun editorWithYearFa() = shot("phone-editor-fa-year-light", Lang.FA, false) { it.edit(it.store.book.get("s1")!!) }
    @Test fun exportEn() = shot("phone-export-en-light", Lang.EN, false) { it.exporting = true }
    @Test fun exportFa() = shot("phone-export-fa-dark", Lang.FA, true) { it.exporting = true }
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
        if (lang == Lang.FA) assertPersianDigits(rule)
    }

    @Test fun boardFa() = shot("tablet-board-fa-light", Lang.FA, false) { it.select("2026-12-21") }
    @Test fun boardEn() = shot("tablet-board-en-dark", Lang.EN, true) { it.select("2026-12-21") }
    @Test fun editorEn() = shot("tablet-editor-en-light", Lang.EN, false) { it.newEvent() }
    @Test fun exportEn() = shot("tablet-export-en-light", Lang.EN, false) { it.exporting = true }
    @Test fun exportFa() = shot("tablet-export-fa-dark", Lang.FA, true) { it.exporting = true }
    @Test fun tourPinsFa() = shot("tablet-tour-fa-11", Lang.FA, false) { it.tour = TourStep.Pins }
}

/** Portrait tablets get the board too (rule big-screen-board), in light and dark. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = TABLET_PORTRAIT)
class TabletPortraitScreenshots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String, lang: Lang, dark: Boolean) {
        val s = testState(lang)
        s.select("2026-12-21")
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onNodeWithTag("pins").assertExists()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
        if (lang == Lang.FA) assertPersianDigits(rule)
    }

    @Test fun boardFaDark() = shot("tablet-portrait-board-fa-dark", Lang.FA, true)
    @Test fun boardEnDark() = shot("tablet-portrait-board-en-dark", Lang.EN, true)
    @Test fun boardEnLight() = shot("tablet-portrait-board-en-light", Lang.EN, false)
}

const val PHONE = "w412dp-h915dp-xxhdpi"
const val TABLET = "w1280dp-h800dp-land-xhdpi"
const val TABLET_PORTRAIT = "w800dp-h1280dp-port-xhdpi"

/** Rule persian-digits-and-separator: no Latin digit and no "·" in any text of a Persian screen. */
fun assertPersianDigits(rule: ComposeContentTestRule) {
    fun texts(n: SemanticsNode): List<String> =
        (n.config.getOrNull(SemanticsProperties.Text)?.map { it.text } ?: emptyList()) + n.children.flatMap { texts(it) }
    val bad = rule.onAllNodes(isRoot(), useUnmergedTree = true).fetchSemanticsNodes()
        .flatMap { texts(it) }.filter { t -> t.any { it in '0'..'9' } || '·' in t }
    if (bad.isNotEmpty()) throw AssertionError("Latin digits or \"·\" in Persian text: $bad")
}
