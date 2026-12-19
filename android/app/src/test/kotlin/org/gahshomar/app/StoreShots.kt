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

/**
 * The store listing's screenshots, into build/store-shots/<locale>/images/ in fastlane's layout.
 * CI copies them into fastlane/metadata/android before it uploads to Google Play. Public samples
 * only. Phones: at most 2:1 (Play refuses taller pictures), so 411x820 dp.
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
        val s = testState(lang, PUBLIC_SAMPLES).also { it.setCalendar(if (dark) CalendarKind.GREGORIAN else CalendarKind.PERSIAN) }.also(setup)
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
        val s = testState(lang, PUBLIC_SAMPLES).also {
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
