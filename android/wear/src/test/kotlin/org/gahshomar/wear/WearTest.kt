package org.gahshomar.wear

import android.content.Context
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollToIndex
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
/** Wednesday 30 Ordibehesht 1405, about the widest date there is. */
const val LONG_DATE = "2026-05-20"
const val SAMPLES = """[{"id":"s1","title":"تولد سارا","titleEn":"Sara's birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":"","sample":true},{"id":"s3","title":"سالگرد پدربزرگ","titleEn":"Baba Bozorg's memorial","cal":"persian","m":11,"d":3,"y":1380,"alarm":3,"note":"","sample":true}]"""

fun testStore(lang: Lang, events: String = SAMPLES): Store {
    val ctx = ApplicationProvider.getApplicationContext<Context>()
    val sp = ctx.getSharedPreferences("test-" + System.nanoTime(), Context.MODE_PRIVATE)
    sp.edit().putString("events", events).commit()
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
        assertNothingCutAtRest()
    }

    @Test fun todayEn() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, TODAY) }
        shot("wear-today-en")
        assertNothingCutAtRest()
    }

    /** Rule no-overlap-any-width (round watches): at rest no text is cut by the screen's edge or
     *  its round corners. Text wholly off screen (further down the list) is fine. */
    private fun assertNothingCutAtRest() {
        val root = rule.onRoot().fetchSemanticsNode()
        val size = root.size
        val r = size.width / 2f
        fun all(n: androidx.compose.ui.semantics.SemanticsNode): List<androidx.compose.ui.semantics.SemanticsNode> = listOf(n) + n.children.flatMap { all(it) }
        val bad = all(root).filter { it.config.contains(androidx.compose.ui.semantics.SemanticsProperties.Text) }.mapNotNull { n ->
            val b = n.boundsInRoot
            if (b.bottom <= 0f || b.top >= size.height) return@mapNotNull null
            val label = n.config[androidx.compose.ui.semantics.SemanticsProperties.Text].joinToString { it.text }
            val corners = listOf(b.topLeft, b.topRight, b.bottomLeft, b.bottomRight)
            // A little slack: glyph boxes have empty corners.
            val out = corners.any { (it.x - r) * (it.x - r) + (it.y - r) * (it.y - r) > (r + 4f) * (r + 4f) }
            if (b.top < -1f || b.bottom > size.height + 1f || out) label else null
        }
        org.junit.Assert.assertTrue("Text cut by the round edge at rest: $bad", bad.isEmpty())
        // No text squeezed into less height than its line, and none shortened with "…".
        val short = all(root).filter { it.config.contains(androidx.compose.ui.semantics.SemanticsActions.GetTextLayoutResult) }.flatMap { n ->
            val rs = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
            n.config[androidx.compose.ui.semantics.SemanticsActions.GetTextLayoutResult].action?.invoke(rs)
            rs.filter { r -> r.didOverflowHeight || (0 until r.lineCount).any { r.isLineEllipsized(it) } }.map { it.layoutInput.text.text }
        }
        org.junit.Assert.assertTrue("Text cut or shortened: $short", short.isEmpty())
    }

    @Test fun monthEn() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, TODAY, start = "month") }
        shot("wear-month-en")
        assertNothingCutAtRest()
    }

    @Test fun monthFa() {
        val s = testStore(Lang.FA)
        rule.setContent { WearApp(s, TODAY, start = "month") }
        shot("wear-month-fa")
        assertNothingCutAtRest()
    }

    /** Every month of a year fits the round screen, also with a sixth week and on the smallest watch. */
    @Test fun everyMonthFa() = everyMonth("wear-year", Lang.FA)
    @Test fun everyMonthEn() = everyMonth("wear-year", Lang.EN)

    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi")
    fun everyMonthSmallFa() = everyMonth("wear-year-small", Lang.FA)

    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi")
    fun everyMonthSmallEn() = everyMonth("wear-year-small", Lang.EN)

    private fun everyMonth(name: String, lang: Lang) {
        val s = testStore(lang)
        val f = Fmt(lang, MonthNames.IRANIAN)
        val cal = if (lang == Lang.FA) CalendarKind.PERSIAN else CalendarKind.GREGORIAN
        val day = androidx.compose.runtime.mutableStateOf("2026-04-10")
        rule.setContent { WearTheme(lang == Lang.FA) { androidx.wear.compose.material3.AppScaffold(timeText = { WearTimeText(f) }) { androidx.compose.runtime.key(day.value) { MonthScreen(s, f, day.value, cal, 0) } } } }
        for (n in 0L until 12L) {
            day.value = java.time.LocalDate.parse("2026-04-10").plusMonths(n).toString()
            shot("$name-${lang.name.lowercase()}-${day.value.take(7)}")
            assertNothingCutAtRest()
        }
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

    /** Coming up, one scroll down: two-line rows with the Persian date and the countdown. */
    @Test fun comingUpFa() {
        val s = testStore(Lang.FA)
        rule.setContent { WearApp(s, TODAY) }
        rule.onNode(androidx.compose.ui.test.hasScrollToIndexAction()).performScrollToIndex(2)
        shot("wear-coming-fa")
    }

    @Test fun comingUpEn() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, TODAY) }
        rule.onNode(androidx.compose.ui.test.hasScrollToIndexAction()).performScrollToIndex(2)
        shot("wear-coming-en")
    }

    @Test fun monthsFa() = months("wear-months-fa", Lang.FA)
    @Test fun monthsEn() = months("wear-months-en", Lang.EN)

    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi")
    fun monthsSmallFa() = months("wear-months-small-fa", Lang.FA)

    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi")
    fun monthsSmallEn() = months("wear-months-small-en", Lang.EN)

    private fun months(name: String, lang: Lang) {
        val s = testStore(lang)
        val f = Fmt(lang, MonthNames.IRANIAN)
        val cal = if (lang == Lang.FA) CalendarKind.PERSIAN else CalendarKind.GREGORIAN
        rule.setContent { WearTheme(lang == Lang.FA) { androidx.wear.compose.material3.AppScaffold(timeText = { WearTimeText(f) }) { MonthScreen(s, f, TODAY, cal, 0, startInMonths = true) } } }
        shot(name)
        assertNothingCutAtRest()
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class WearDataTest {
    @Test fun glanceShowsPersianDateAndNextItem() {
        testStore(Lang.EN)
        val g = Glance(ApplicationProvider.getApplicationContext(), TODAY)
        assertEquals("27 Azar 1405", g.fmt.persianLong(TODAY))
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
        org.gahshomar.shared.clock = { TODAY }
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

    /** The real tile, drawn by the system's renderer on a small and a large round watch: names whole, nothing past the edge. */
    private fun picture(name: String, lang: Lang, events: String = SAMPLES, scale: Float = 1f, day: String = TODAY) {
        org.robolectric.RuntimeEnvironment.setFontScale(scale)
        org.gahshomar.shared.clock = { day }
        testStore(lang, events)
        val s = org.robolectric.Robolectric.setupService(TodayTileService::class.java)
        val tile: androidx.wear.tiles.TileBuilders.Tile =
            call(s, "onTileRequest", androidx.wear.tiles.RequestBuilders.TileRequest.Builder().build())
        val res: androidx.wear.protolayout.ResourceBuilders.Resources =
            call(s, "onTileResourcesRequest", androidx.wear.tiles.RequestBuilders.ResourcesRequest.Builder().build())
        val activity = org.robolectric.Robolectric.buildActivity(android.app.Activity::class.java).setup().get()
        val m = activity.resources.displayMetrics
        val frame = android.widget.FrameLayout(activity).apply { setBackgroundColor(0xFF000000.toInt()) }
        activity.setContentView(frame, android.widget.FrameLayout.LayoutParams(m.widthPixels, m.widthPixels))
        val renderer = androidx.wear.tiles.renderer.TileRenderer(activity, java.util.concurrent.Executor { it.run() }) {}
        val layout = tile.tileTimeline!!.timelineEntries[0].layout!!
        val done = renderer.inflateAsync(layout, res, frame)
        for (i in 0 until 50) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); if (done.isDone) break; Thread.sleep(20) }
        done.get()
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        frame.captureRoboImage("build/screenshots/wear-tile-$name-${lang.name.lowercase()}-${(m.widthPixels / m.density).toInt()}.png")
        fun all(v: android.view.View): List<android.view.View> =
            listOf(v) + if (v is android.view.ViewGroup) (0 until v.childCount).flatMap { all(v.getChildAt(it)) } else emptyList()
        val texts = all(frame).filterIsInstance<android.widget.TextView>()
        org.junit.Assert.assertTrue("no text", texts.size >= 3)
        val months = listOf("Azar", "Ordibehesht", "آذر", "اردیبهشت")
        org.junit.Assert.assertTrue("no month", texts.any { t -> months.any { it in t.text } })
        if ("x1" in events) org.junit.Assert.assertTrue(texts.any { it.text.toString().let { t -> "Shiraz" in t || "شیراز" in t } })
        val r = m.widthPixels / 2f
        val bad = texts.filter { t ->
            val l = t.layout
            val at = IntArray(2).also { t.getLocationInWindow(it) }
            val o = IntArray(2).also { frame.getLocationInWindow(it) }
            val x = (at[0] - o[0]).toFloat(); val y = (at[1] - o[1]).toFloat()
            // The ink's height, not the line's: a line box has empty space above and below its letters.
            val inset = t.height * 0.2f / l.lineCount
            val out = listOf(x to y + inset, x + t.width to y + inset, x to y + t.height - inset, x + t.width to y + t.height - inset)
                .any { (px, py) -> Math.hypot((px - r).toDouble(), (py - r).toDouble()) > r }
            out || (0 until l.lineCount).any { l.getEllipsisCount(it) > 0 } || l.height > t.height
        }
        org.junit.Assert.assertTrue("Cut: " + bad.map { it.text }, bad.isEmpty())
    }

    private val longFa = """[{"id":"x1","title":"سالگرد ازدواج عمو بهرام و خاله مهتاب در شیراز","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""}]"""
    private val longEn = """[{"id":"x1","title":"Wedding anniversary of Bahram and Mahtab in Shiraz","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""}]"""

    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi") fun smallEn() = picture("today", Lang.EN)
    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi") fun smallFa() = picture("today", Lang.FA)
    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi") fun smallLongEn() = picture("long", Lang.EN, longEn)
    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi") fun smallLongFa() = picture("long", Lang.FA, longFa)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w192dp-h192dp-round-watch-xhdpi") fun smallFaOnPersianWatch() = picture("persian-watch", Lang.FA)
    /** From the smallest to the largest text size Wear OS offers, on a short date and on the longest one. */
    private fun textSizes(lang: Lang) {
        val bad = mutableListOf<String>()
        for (scale in listOf(0.94f, 1f, 1.12f, 1.24f)) for (day in listOf(TODAY, LONG_DATE)) for ((name, events) in listOf("today" to SAMPLES, "long" to if (lang == Lang.FA) longFa else longEn)) {
            val e = if (day == TODAY) events else events.replace("\"m\":9,\"d\":28", "\"m\":2,\"d\":31")
            runCatching { picture("$name-${(scale * 100).toInt()}" + if (day == TODAY) "" else "-longdate", lang, e, scale, day) }.onFailure { bad += "$name $lang $scale $day: ${it.message}" }
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }

    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi") fun smallTextSizesFa() = textSizes(Lang.FA)
    @Test @Config(qualifiers = "w227dp-h227dp-round-watch-xhdpi") fun largeTextSizesFa() = textSizes(Lang.FA)
    @Test @Config(qualifiers = "w192dp-h192dp-round-watch-xhdpi") fun smallTextSizesEn() = textSizes(Lang.EN)
    @Test @Config(qualifiers = "w227dp-h227dp-round-watch-xhdpi") fun largeTextSizesEn() = textSizes(Lang.EN)
    @Test @Config(qualifiers = "w227dp-h227dp-round-watch-xhdpi") fun largeEn() = picture("today", Lang.EN)
    @Test @Config(qualifiers = "w227dp-h227dp-round-watch-xhdpi") fun largeLongFa() = picture("long", Lang.FA, longFa)
}
