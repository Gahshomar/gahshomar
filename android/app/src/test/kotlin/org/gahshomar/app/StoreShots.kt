package org.gahshomar.app

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The user's own events, so no example note; titled in the picture's language. */
private fun storeEvents(lang: Lang) = PUBLIC_SAMPLES.replace("\"sample\":true", "\"sample\":false").let {
    if (lang == Lang.FA) it else it.replace(Regex(""""title":"[^"]*","titleEn":"([^"]*)""""), "\"title\":\"$1\"")
}

/**
 * Plain captures at the store's sizes, into build/store-shots/<locale>/images/. The listing's
 * pictures are made from them by hand, in the store design, and are not on GitHub. Public
 * samples only. Phones: at most 2:1 (Play refuses taller pictures), so 411x820 dp.
 */
private fun storePath(lang: Lang, kind: String, n: Int) =
    "build/store-shots/${if (lang == Lang.FA) "fa-IR" else "en-US"}/images/$kind/$n.png"

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h820dp-420dpi")
class StorePhoneShots {
    @get:Rule val rule = createComposeRule()

    private fun shot(lang: Lang, n: Int, dark: Boolean, setup: (AppState) -> Unit = {}) {
        // The Persian month first in both languages (what the app is for); the dark one Gregorian.
        val s = testState(lang, storeEvents(lang), OWN_DATES).also { it.setCalendar(if (dark) CalendarKind.GREGORIAN else CalendarKind.PERSIAN) }.also(setup)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(storePath(lang, "phoneScreenshots", n))
    }

    // A compose rule takes one screen per test.
    @Test fun calendarFa() = shot(Lang.FA, 1, false)
    @Test fun calendarEn() = shot(Lang.EN, 1, false)
    @Test fun pinnedFa() = shot(Lang.FA, 2, false) { it.tab = Tab.Pinned }
    @Test fun pinnedEn() = shot(Lang.EN, 2, false) { it.tab = Tab.Pinned }
    @Test fun editorFa() = shot(Lang.FA, 3, false) { it.newEvent() }
    @Test fun editorEn() = shot(Lang.EN, 3, false) { it.newEvent() }
    @Test fun darkFa() = shot(Lang.FA, 4, true)
    @Test fun darkEn() = shot(Lang.EN, 4, true)
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = TABLET)
class StoreTabletShots {
    @get:Rule val rule = createComposeRule()

    private fun shot(lang: Lang, n: Int, dark: Boolean) {
        val s = testState(lang, storeEvents(lang), OWN_DATES).also {
            it.setCalendar(if (dark) CalendarKind.GREGORIAN else CalendarKind.PERSIAN)
            it.select("2026-12-21")
        }
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(storePath(lang, "tenInchScreenshots", n))
    }

    @Test fun lightFa() = shot(Lang.FA, 1, false)
    @Test fun lightEn() = shot(Lang.EN, 1, false)
    @Test fun darkFa() = shot(Lang.FA, 2, true)
    @Test fun darkEn() = shot(Lang.EN, 2, true)
}

/**
 * Raw captures for the other windows Play asks for (answer 9866151, read 2026-12-24). fastlane
 * uploads none of these; the store pages are made from them. Foldables: opened 1:1, opened 4:3 on
 * its side, folded 10:16. Chromebook: 16:9. Android XR: 8:5, at least 1920x1200.
 */
private const val SQUARE = "w840dp-h840dp-xhdpi"
private const val FOLD_LAND = "w960dp-h720dp-land-xhdpi"
private const val FOLDED = "w480dp-h768dp-port-400dpi"
private const val CHROMEBOOK = "w1280dp-h720dp-land-xhdpi"
private const val CHROMEBOOK_FULL = "w1920dp-h1080dp-land-mdpi"
private const val XR = "w1280dp-h800dp-land-xhdpi"
private const val XR_WIDE = "w1600dp-h1000dp-land-xhdpi"

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class StoreWindowShots {
    @get:Rule val rule = createComposeRule()

    private fun shot(lang: Lang, kind: String, n: Int, dark: Boolean = false, setup: (AppState) -> Unit = {}) {
        val s = testState(lang, storeEvents(lang), OWN_DATES).also {
            it.setCalendar(if (dark) CalendarKind.GREGORIAN else CalendarKind.PERSIAN)
            it.select("2026-12-21")
        }.also(setup)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(storePath(lang, kind, n))
    }

    @Test @Config(qualifiers = SQUARE) fun fold1Fa() = shot(Lang.FA, "foldScreenshots", 1)
    @Test @Config(qualifiers = SQUARE) fun fold1En() = shot(Lang.EN, "foldScreenshots", 1)
    @Test @Config(qualifiers = SQUARE) fun fold2Fa() = shot(Lang.FA, "foldScreenshots", 2, dark = true)
    @Test @Config(qualifiers = SQUARE) fun fold2En() = shot(Lang.EN, "foldScreenshots", 2, dark = true)
    @Test @Config(qualifiers = FOLD_LAND) fun fold3Fa() = shot(Lang.FA, "foldScreenshots", 3)
    @Test @Config(qualifiers = FOLD_LAND) fun fold3En() = shot(Lang.EN, "foldScreenshots", 3)
    @Test @Config(qualifiers = FOLDED) fun fold4Fa() = shot(Lang.FA, "foldScreenshots", 4)
    @Test @Config(qualifiers = FOLDED) fun fold4En() = shot(Lang.EN, "foldScreenshots", 4)
    @Test @Config(qualifiers = FOLDED) fun fold5Fa() = shot(Lang.FA, "foldScreenshots", 5) { it.tab = Tab.Pinned }
    @Test @Config(qualifiers = FOLDED) fun fold5En() = shot(Lang.EN, "foldScreenshots", 5) { it.tab = Tab.Pinned }
    @Test @Config(qualifiers = CHROMEBOOK) fun chromebook1Fa() = shot(Lang.FA, "chromebookScreenshots", 1)
    @Test @Config(qualifiers = CHROMEBOOK) fun chromebook1En() = shot(Lang.EN, "chromebookScreenshots", 1)
    @Test @Config(qualifiers = CHROMEBOOK) fun chromebook2Fa() = shot(Lang.FA, "chromebookScreenshots", 2, dark = true)
    @Test @Config(qualifiers = CHROMEBOOK) fun chromebook2En() = shot(Lang.EN, "chromebookScreenshots", 2, dark = true)
    @Test @Config(qualifiers = CHROMEBOOK) fun chromebook3Fa() = shot(Lang.FA, "chromebookScreenshots", 3) { it.newEvent() }
    @Test @Config(qualifiers = CHROMEBOOK) fun chromebook3En() = shot(Lang.EN, "chromebookScreenshots", 3) { it.newEvent() }
    @Test @Config(qualifiers = CHROMEBOOK_FULL) fun chromebook4Fa() = shot(Lang.FA, "chromebookScreenshots", 4)
    @Test @Config(qualifiers = CHROMEBOOK_FULL) fun chromebook4En() = shot(Lang.EN, "chromebookScreenshots", 4)
    @Test @Config(qualifiers = XR) fun xr1Fa() = shot(Lang.FA, "xrScreenshots", 1)
    @Test @Config(qualifiers = XR) fun xr1En() = shot(Lang.EN, "xrScreenshots", 1)
    @Test @Config(qualifiers = XR) fun xr2Fa() = shot(Lang.FA, "xrScreenshots", 2, dark = true)
    @Test @Config(qualifiers = XR) fun xr2En() = shot(Lang.EN, "xrScreenshots", 2, dark = true)
    @Test @Config(qualifiers = XR) fun xr3Fa() = shot(Lang.FA, "xrScreenshots", 3) { it.newEvent() }
    @Test @Config(qualifiers = XR) fun xr3En() = shot(Lang.EN, "xrScreenshots", 3) { it.newEvent() }
    @Test @Config(qualifiers = XR_WIDE) fun xr4Fa() = shot(Lang.FA, "xrScreenshots", 4)
    @Test @Config(qualifiers = XR_WIDE) fun xr4En() = shot(Lang.EN, "xrScreenshots", 4)
}
