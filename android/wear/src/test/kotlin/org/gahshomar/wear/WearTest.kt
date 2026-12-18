package org.gahshomar.wear

import android.content.Context
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import com.google.android.gms.wearable.DataMap
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.defaultWeek
import org.gahshomar.shared.mainCalendar
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

const val TODAY = "2026-12-18"
const val SAMPLES = """[{"id":"s1","title":"تولد سارا","titleEn":"Sara's birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":"","sample":true},{"id":"s3","title":"سالگرد پدربزرگ","titleEn":"Baba Bozorg's memorial","cal":"persian","m":11,"d":3,"y":1380,"alarm":3,"note":"","sample":true}]"""

fun testStore(lang: Lang): Store {
    val ctx = ApplicationProvider.getApplicationContext<Context>()
    val sp = ctx.getSharedPreferences("test-" + System.nanoTime(), Context.MODE_PRIVATE)
    sp.edit().putString("events", SAMPLES).commit()
    return Store.forTest(sp, listOf("en-US")).also {
        it.prefs = Prefs(lang, mainCalendar(lang), true, defaultWeek(lang), MonthNames.IRANIAN)
    }
}

/** Pictures of the watch screens (round, 227dp), in Persian and English, into wear/build/screenshots/. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w227dp-h227dp-round-watch-xhdpi")
class WearScreenshots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String) {
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
    }

    @Test fun todayFa() {
        val s = testStore(Lang.FA)
        rule.setContent { WearApp(s, TODAY) }
        shot("wear-today-fa")
    }

    @Test fun todayEn() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, TODAY) }
        shot("wear-today-en")
    }

    @Test fun monthEn() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, TODAY, start = "month") }
        shot("wear-month-en")
    }

    @Test fun monthFa() {
        val s = testStore(Lang.FA)
        rule.setContent { WearApp(s, TODAY, start = "month") }
        shot("wear-month-fa")
    }

    @Test fun monthsFa() {
        val s = testStore(Lang.FA)
        val f = Fmt(Lang.FA, MonthNames.IRANIAN)
        rule.setContent { WearTheme(true) { androidx.wear.compose.material3.AppScaffold { MonthScreen(s, f, TODAY, CalendarKind.PERSIAN, 0, startInMonths = true) } } }
        shot("wear-months-fa")
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class WearDataTest {
    @Test fun glanceShowsPersianDateAndNextItem() {
        testStore(Lang.EN)
        val g = Glance(ApplicationProvider.getApplicationContext(), TODAY)
        assertEquals("27 Azar 1405", g.fmt.persianLong(TODAY))
        assertEquals("Yalda", g.title(g.nextOccasion!!).substringBefore(" "))
        assertEquals("s1", g.items.first().id)
    }

    @Test fun phoneStateReplacesEventsAndLanguage() {
        val s = testStore(Lang.EN)
        val map = DataMap().apply {
            putString("events", """[{"id":"p1","title":"x","cal":"persian","m":1,"d":1,"alarm":-1,"note":""}]""")
            putString("lang", "FA")
            putString("names", "AFGHAN")
            putString("week", "SATURDAY")
            putBoolean("occasions", false)
        }
        applyPhoneState(ApplicationProvider.getApplicationContext(), map)
        assertEquals(listOf("p1"), s.book.events().map { it.id })
        assertEquals(Lang.FA, s.prefs.lang)
        assertEquals(CalendarKind.PERSIAN, s.prefs.calendar)
        assertEquals(MonthNames.AFGHAN, s.prefs.names)
        assertEquals(false, s.prefs.occasions)
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class WearRejectTest {
    @Test fun badPhoneStateKeepsEvents() {
        val s = testStore(Lang.EN)
        val before = s.book.events().map { it.id }
        val map = DataMap().apply { putString("events", """[{"id":"p1","title":"x","cal":"persian","m":13,"d":1,"alarm":-1,"note":""}]""") }
        applyPhoneState(ApplicationProvider.getApplicationContext(), map)
        assertEquals(before, s.book.events().map { it.id })
    }
}
