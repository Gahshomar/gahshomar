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

    // gahshomar.org's pictures (CI artifact `website-shots`; names are the site's contract).
    private fun site(name: String, lang: Lang, start: String) {
        val s = testStore(lang)
        rule.setContent { WearApp(s, TODAY, start = start) }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/website-shots/$name.png")
    }
    @Test fun siteTodayFa() = site("wear-fa", Lang.FA, "today")
    @Test fun siteTodayEn() = site("wear-en", Lang.EN, "today")
    @Test fun siteMonthFa() = site("wear-month-fa", Lang.FA, "month")
    @Test fun siteMonthEn() = site("wear-month-en", Lang.EN, "month")

    // The store listing's watch screenshots (fastlane layout; android.yml uploads them to Play).
    private fun store(lang: Lang, n: Int, start: String) {
        val s = testStore(lang)
        rule.setContent { WearApp(s, TODAY, start = start) }
        rule.waitForIdle()
        val loc = if (lang == Lang.FA) "fa-IR" else "en-US"
        rule.onRoot().captureRoboImage("build/store-shots/$loc/images/wearScreenshots/$n.png")
    }
    @Test fun storeTodayFa() = store(Lang.FA, 1, "today")
    @Test fun storeTodayEn() = store(Lang.EN, 1, "today")
    @Test fun storeMonthFa() = store(Lang.FA, 2, "month")
    @Test fun storeMonthEn() = store(Lang.EN, 2, "month")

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

/** The tile's header icon is today's Persian day, and it is fetched again each day. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class WearTileTest {
    private fun <T> call(s: Any, name: String, arg: Any): T {
        val m = s.javaClass.declaredMethods.first { it.name == name }
        m.isAccessible = true
        @Suppress("UNCHECKED_CAST")
        return (m.invoke(s, arg) as com.google.common.util.concurrent.ListenableFuture<T>).get()
    }

    @Test fun headerIconIsTodaysDay() {
        testStore(Lang.FA)
        val s = org.robolectric.Robolectric.setupService(TodayTileService::class.java)
        val tile: androidx.wear.tiles.TileBuilders.Tile =
            call(s, "onTileRequest", androidx.wear.tiles.RequestBuilders.TileRequest.Builder().build())
        val res: androidx.wear.protolayout.ResourceBuilders.Resources =
            call(s, "onTileResourcesRequest", androidx.wear.tiles.RequestBuilders.ResourcesRequest.Builder().build())
        assertEquals(tile.resourcesVersion, res.version)
        assertEquals("day-" + org.gahshomar.shared.today() + "|" + org.gahshomar.shared.persianDayNumber(org.gahshomar.shared.Fmt(Lang.FA, MonthNames.IRANIAN)), res.version)
        val png = res.idToImageMapping["today_icon"]!!.inlineResource!!.data
        val bmp = android.graphics.BitmapFactory.decodeByteArray(png, 0, png.size)
        assertEquals(48, bmp.width)
        java.io.File("build/screenshots").mkdirs()
        java.io.File("build/screenshots/wear-tile-icon.png").writeBytes(png)
    }
}
