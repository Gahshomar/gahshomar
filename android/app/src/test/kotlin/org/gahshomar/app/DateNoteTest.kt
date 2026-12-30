package org.gahshomar.app

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.Lang
import org.gahshomar.core.dateNote
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** A day before 1304 has the core's sentence under its two dates, that a document of the time
 *  may differ by a day (rule dates-1290-1303-as-written); a day from 1304 on has none. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class DateNoteTest {
    @get:Rule val rule = createComposeRule()

    private fun check(name: String, lang: Lang) {
        val s = testState(lang)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = false) { GahshomarApp(s) } }
        rule.onNodeWithTag("dateNote").assertDoesNotExist()
        // The coup of 3 Esfand 1299, Monday 21 February 1921; then a day before 1290.
        for (iso in listOf("1921-02-21", "1906-08-05")) {
            s.select(iso)
            rule.waitForIdle()
            val want = dateNote(iso, lang)!!
            assertTrue(want, if (lang == Lang.FA) "یک روز فرق کند" in want else "may differ by a day" in want)
            rule.onNodeWithTag("dateNote").assertIsDisplayed().assertTextEquals(want)
        }
        s.select("1921-02-21")
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
        s.select("1925-03-21")
        rule.waitForIdle()
        rule.onNodeWithTag("dateNote").assertDoesNotExist()
    }

    @Test fun phoneFa() = check("phone-old-date-fa-light", Lang.FA)
    @Test fun phoneEn() = check("phone-old-date-en-light", Lang.EN)
    @Test @Config(qualifiers = TABLET) fun tabletEn() = check("tablet-old-date-en-light", Lang.EN)
    @Test @Config(qualifiers = TABLET_PORTRAIT) fun portraitFa() = check("tablet-portrait-old-date-fa-light", Lang.FA)
    @Test @Config(qualifiers = "w1600dp-h1000dp-land-xhdpi") fun threePanesFa() = check("three-panes-old-date-fa-light", Lang.FA)
}
