package org.gahshomar.app

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.Lang
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The first run: only today is pinned, with a line about pinning another date, which goes with the second. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class OnePinTest {
    @get:Rule val rule = createComposeRule()

    private fun check(name: String, lang: Lang, dark: Boolean) {
        val s = testState(lang, pins = listOf(TODAY))
        s.tab = Tab.Pinned // big screens show the pinned dates anyway
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.onNodeWithTag("onePin").performScrollTo().assertIsDisplayed()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
        if (lang == Lang.FA) assertPersianDigits(rule)
        s.togglePin("2026-12-28")
        rule.waitForIdle()
        rule.onNodeWithTag("onePin").assertDoesNotExist()
    }

    @Test fun phoneFaLight() = check("phone-one-pin-fa-light", Lang.FA, false)
    @Test fun phoneEnDark() = check("phone-one-pin-en-dark", Lang.EN, true)
    @Test @Config(qualifiers = TABLET) fun tabletFaDark() = check("tablet-one-pin-fa-dark", Lang.FA, true)
    @Test @Config(qualifiers = TABLET) fun tabletEnLight() = check("tablet-one-pin-en-light", Lang.EN, false)
    @Test @Config(qualifiers = TABLET_PORTRAIT) fun portraitFaLight() = check("tablet-portrait-one-pin-fa-light", Lang.FA, false)
    @Test @Config(qualifiers = "w1600dp-h1000dp-land-xhdpi") fun threePanesEnLight() = check("three-panes-one-pin-en-light", Lang.EN, false)
}
