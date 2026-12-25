package org.gahshomar.app

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.glance.ComingUpWidget
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.TodayWidget
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.Lang
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * The pictures gahshomar.org shows, into build/website-shots/ (CI artifact `website-shots`;
 * names and contents are the site's contract, site/tools/sources.json). Public samples only.
 */
private const val DIR = "build/website-shots"

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
// 923 dp of screen less the 53 dp (140 px) status bar that site/tools/run.py adds above the picture
@Config(sdk = [35], qualifiers = "w411dp-h870dp-420dpi")
class WebsitePhoneShots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String, lang: Lang) {
        val s = testState(lang, PUBLIC_SAMPLES, OWN_DATES)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = false) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("$DIR/$name.png")
    }

    @Test fun phoneFa() = shot("and-phone-fa", Lang.FA)
    @Test fun phoneEn() = shot("and-phone-en", Lang.EN)
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = TABLET)
class WebsiteTabletShots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String, lang: Lang) {
        val s = testState(lang, PUBLIC_SAMPLES, OWN_DATES).also { it.select("2026-12-21") }
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = false) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("$DIR/$name.png")
    }

    @Test fun tabletFa() = shot("tablet-fa", Lang.FA)
    @Test fun tabletEn() = shot("tablet-en", Lang.EN)
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class WebsiteWidgetShots {
    private fun shot(name: String, lang: Lang, w: androidx.glance.appwidget.GlanceAppWidget, size: DpSize) {
        val texts = renderWidget("$DIR/$name.png", lang, w, size, PUBLIC_SAMPLES)
        org.junit.Assert.assertFalse(texts.toString(), texts.any { "Kian" in it || "کیان" in it })
    }

    @Test fun monthFa() = shot("and-wmonth-fa", Lang.FA, MonthWidget(), DpSize(360.dp, 380.dp))
    @Test fun monthEn() = shot("and-wmonth-en", Lang.EN, MonthWidget(), DpSize(360.dp, 380.dp))
    @Test fun comingFa() = shot("and-coming-fa", Lang.FA, ComingUpWidget(), DpSize(360.dp, 170.dp))
    @Test fun comingEn() = shot("and-coming-en", Lang.EN, ComingUpWidget(), DpSize(360.dp, 170.dp))
    @Test fun tileFa() = shot("tile-fa", Lang.FA, TodayWidget(), DpSize(170.dp, 170.dp))
    @Test fun tileEn() = shot("tile-en", Lang.EN, TodayWidget(), DpSize(170.dp, 170.dp))
}
