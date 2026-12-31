package org.gahshomar.wear

import android.content.Context
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performRotaryScrollInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.Density
import androidx.wear.compose.material3.AppScaffold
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

private const val SMALL = "w192dp-h192dp-round-watch-xhdpi"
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
@OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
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

    /** The longest dates stay whole on one line, on both watches, at every text size Wear OS has. */
    private fun longDates(name: String, lang: Lang) {
        val s = testStore(lang)
        val scale = mutableStateOf(1f)
        val day = mutableStateOf(LONG_DATE)
        rule.setContent {
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, scale.value)) { WearApp(s, day.value) }
        }
        val f = Fmt(lang, MonthNames.IRANIAN)
        for (date in listOf(LONG_DATE, "2026-05-21")) for (k in listOf(0.94f, 1f, 1.24f)) {
            rule.runOnIdle { day.value = date; scale.value = k }
            shot("$name-${lang.name.lowercase()}-$date-${(k * 100).toInt()}")
            assertNothingCutAtRest()
            val lines = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
            rule.onNode(androidx.compose.ui.test.hasText(f.dm(date, CalendarKind.PERSIAN))).fetchSemanticsNode()
                .config[androidx.compose.ui.semantics.SemanticsActions.GetTextLayoutResult].action?.invoke(lines)
            assertEquals("$name $lang $date $k", 1, lines.single().lineCount)
            org.junit.Assert.assertFalse("$name $lang $date $k", lines.single().hasVisualOverflow)
        }
    }
    @Test fun longDatesEn() = longDates("wear-long", Lang.EN)
    @Test fun longDatesFa() = longDates("wear-long", Lang.FA)
    @Test @Config(qualifiers = SMALL) fun longDatesSmallEn() = longDates("wear-long-small", Lang.EN)
    @Test @Config(qualifiers = SMALL) fun longDatesSmallFa() = longDates("wear-long-small", Lang.FA)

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

    private fun convert(lang: Lang, date: String = TODAY) =
        testStore(lang).let { s -> rule.setContent { WearApp(s, date, start = "convert/{date}") } }

    @Test fun convertEn() { convert(Lang.EN); shot("wear-convert-en"); assertNothingCutAtRest() }
    @Test fun convertFa() { convert(Lang.FA); shot("wear-convert-fa"); assertNothingCutAtRest() }

    /** Every month name of both calendars fits, on the small and the large watch, at every text size. */
    @Test fun everyMonthFa() = everyMonth("wear-convert", Lang.FA)
    @Test fun everyMonthEn() = everyMonth("wear-convert", Lang.EN)
    @Test @Config(qualifiers = SMALL) fun everyMonthSmallFa() = everyMonth("wear-convert-small", Lang.FA)
    @Test @Config(qualifiers = SMALL) fun everyMonthSmallEn() = everyMonth("wear-convert-small", Lang.EN)

    private fun everyMonth(name: String, lang: Lang) {
        val scale = mutableStateOf(1f)
        val names = mutableStateOf(MonthNames.IRANIAN)
        val day = mutableStateOf(LONG_DATE)
        rule.setContent {
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, scale.value)) {
                val f = Fmt(lang, names.value)
                WearTheme(lang == Lang.FA) { AppScaffold(timeText = { WearTimeText(f) }) { key(day.value) { ConverterScreen(f, day.value) } } }
            }
        }
        for (set in MonthNames.entries) for (size in listOf(0.94f, 1f, 1.24f)) for (n in 0L until 12L) {
            names.value = set; scale.value = size
            day.value = java.time.LocalDate.parse("2026-01-28").plusMonths(n).toString()
            rule.waitForIdle()
            if (set == MonthNames.IRANIAN || n == 0L) shot("$name${if (set == MonthNames.AFGHAN) "-afghan" else ""}-${lang.name.lowercase()}-${(size * 100).toInt()}-${day.value.take(7)}")
            assertNothingCutAtRest()
        }
    }

    private fun part(tag: String) = rule.onNodeWithTag(tag)
    /** What a screen reader says for a part: "Persian, Day, 27". */
    private fun value(tag: String) = part(tag).fetchSemanticsNode().config[SemanticsProperties.ContentDescription].joinToString("")
    private fun ComposeContentTestRule.says(persian: String, gregorian: String, weekday: String) {
        waitForIdle()
        val sep = if (persian[0] > 'z') "، " else ", "
        fun text(tag: String) = value(tag).substringAfterLast(sep)
        assertEquals(persian, listOf("day", "month", "year").joinToString(" ") { text("persian-$it") })
        assertEquals(gregorian, listOf("day", "month", "year").joinToString(" ") { text("gregorian-$it") })
        onNodeWithTag("weekday").assertTextEquals(weekday)
    }
    /** Turns the crown `n` values on the part that has it: a little over one value (38 dp) at a time. */
    private fun crown(n: Int) = repeat(kotlin.math.abs(n)) {
        rule.onNode(androidx.compose.ui.test.isFocused()).performRotaryScrollInput { rotateToScrollVertically(kotlin.math.sign(n.toFloat()) * 80f) }
        rule.waitForIdle()
    }

    /** Opens on today; the crown turns the chosen part; the other date and the weekday follow. */
    @Test fun crownTurnsTheChosenPart() {
        convert(Lang.EN)
        rule.says("27 Azar 1405", "18 December 2026", "Friday")
        crown(1)
        rule.says("28 Azar 1405", "19 December 2026", "Saturday")
        crown(2)
        rule.says("30 Azar 1405", "21 December 2026", "Monday")
        crown(-3)
        rule.says("27 Azar 1405", "18 December 2026", "Friday")
        part("gregorian-year").performTouchInput { click() }
        crown(1)
        rule.says("27 Azar 1406", "18 December 2027", "Saturday")
        part("gregorian-month").performTouchInput { click() }
        crown(1)
        rule.says("28 Dey 1405", "18 January 2027", "Monday")
        shot("wear-convert-gregorian-month-en")
    }

    /** Slides a finger `n` values up (or down) on a part, and lets go. */
    private fun slide(tag: String, n: Int) {
        part(tag).performTouchInput {
            val way = -kotlin.math.sign(n.toFloat())
            down(center); moveBy(Offset(0f, way * viewConfiguration.touchSlop))
            repeat(kotlin.math.abs(n) * 4) { moveBy(Offset(0f, way * height / 4f), 100) }
            repeat(3) { moveBy(Offset.Zero, 100) } // stands still, so letting go does not throw it
            up()
        }
        rule.waitForIdle()
    }

    /** A finger up is the next one, down the one before, and it chooses the part under it. */
    @Test fun aFingerTurnsThePartUnderIt() {
        convert(Lang.FA)
        slide("persian-month", 2)
        rule.says("۲۷ بهمن ۱۴۰۵", "۱۶ فوریه ۲۰۲۷", "سه‌شنبه")
        rule.onNode(androidx.compose.ui.test.isFocused()).assert(androidx.compose.ui.test.hasTestTag("persian-month"))
        slide("gregorian-day", -1)
        rule.says("۲۶ بهمن ۱۴۰۵", "۱۵ فوریه ۲۰۲۷", "دوشنبه")
        shot("wear-convert-gregorian-day-fa")
    }

    /** The day list is as long as the month: 31 Shahrivar, one month on, is 30 Mehr, and the next day is 1 Mehr. */
    @Test fun theDaysFollowTheMonth() {
        convert(Lang.EN, "2026-09-22")
        rule.says("31 Shahrivar 1405", "22 September 2026", "Tuesday")
        slide("persian-month", 1)
        rule.says("30 Mehr 1405", "22 October 2026", "Thursday")
        slide("persian-day", 1)
        rule.says("1 Mehr 1405", "23 September 2026", "Wednesday")
    }

    @Test fun aScreenReaderTurnsAPart() {
        convert(Lang.EN)
        assertEquals("Persian, Year, 1405", value("persian-year"))
        part("persian-year").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitForIdle()
        part("persian-year").performScrollToIndex(1366 - 1201)
        rule.says("27 Azar 1366", "18 December 1987", "Friday")
    }

    /** Every month name fits its picker whole. The pickers hide their texts from the test above, so they are measured here. */
    @Test fun everyNameFits() = namesFit()
    @Test @Config(qualifiers = SMALL) fun everyNameFitsSmall() = namesFit()
    private fun namesFit() {
        val texts = Lang.entries.flatMap { l -> MonthNames.entries.flatMap { n -> CalendarKind.entries.flatMap { c -> (1..12).map { Part.MONTH to Fmt(l, n).monthName(c, it) } } } + listOf(Part.DAY to Fmt(l, MonthNames.IRANIAN).num(28), Part.YEAR to Fmt(l, MonthNames.IRANIAN).num(2068)) }.distinct()
        rule.setContent {
            val k = scaleOf(androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp)
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, 1.24f)) {
                WearTheme(false) { androidx.compose.foundation.layout.Box { for ((p, t) in texts) PartText(t, k, partSize(p, k), androidx.compose.ui.graphics.Color.White) } }
            }
        }
        for ((_, t) in texts) rule.onAllNodesWithText(t).fetchSemanticsNodes().forEach { n ->
            val rs = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
            n.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(rs)
            org.junit.Assert.assertFalse("$t is cut", rs.isEmpty() || rs.any { it.hasVisualOverflow })
        }
    }

    /** The edge button opens the converter on today; an event or occasion opens it on its own date. */
    @Test fun buttonsOpenTheConverter() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, TODAY) }
        rule.onNode(hasScrollToIndexAction()).performScrollToIndex(2)
        rule.onNodeWithText("Yalda", substring = true).performClick()
        rule.says("30 Azar 1405", "21 December 2026", "Monday")
    }

    @Test fun endOfTheListFa() {
        val s = testStore(Lang.FA)
        rule.setContent { WearApp(s, TODAY) }
        rule.onNode(hasScrollToIndexAction()).performTouchInput { repeat(8) { swipeUp() } }
        rule.onNodeWithText("تبدیل").assertExists()
        shot("wear-end-fa")
    }

    @Test fun theEdgeButtonOpensToday() {
        val s = testStore(Lang.EN)
        rule.setContent { WearApp(s, TODAY) }
        rule.onNode(hasScrollToIndexAction()).performTouchInput { repeat(8) { swipeUp() } }
        shot("wear-end-en")
        rule.onNodeWithText("Convert").performSemanticsAction(SemanticsActions.OnClick)
        rule.says("27 Azar 1405", "18 December 2026", "Friday")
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
    @Test fun siteDatesFa() = site("wear-dates-fa", Lang.FA, "convert/{date}")
    @Test fun siteDatesEn() = site("wear-dates-en", Lang.EN, "convert/{date}")

    // Plain captures for the store listing's watch pictures.
    private fun store(lang: Lang, n: Int, start: String) {
        val s = testStore(lang)
        rule.setContent { WearApp(s, TODAY, start = start) }
        rule.waitForIdle()
        val loc = if (lang == Lang.FA) "fa-IR" else "en-US"
        rule.onRoot().captureRoboImage("build/store-shots/$loc/images/wearScreenshots/$n.png")
    }
    @Test fun storeTodayFa() = store(Lang.FA, 1, "today")
    @Test fun storeTodayEn() = store(Lang.EN, 1, "today")
    @Test fun storeDatesFa() = store(Lang.FA, 2, "convert/{date}")
    @Test fun storeDatesEn() = store(Lang.EN, 2, "convert/{date}")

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
}

/** The arithmetic of the converter's parts. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PartTest {
    private val p = CalendarKind.PERSIAN
    private val g = CalendarKind.GREGORIAN
    private fun iso(y: Int, m: Int, d: Int) = org.gahshomar.core.fromYmd(p, y, m.toUByte(), d.toUByte())

    @Test fun theDayStaysInsideTheMonth() {
        assertEquals(iso(1405, 7, 30), withPart(iso(1405, 6, 31), p, Part.MONTH, 7))
        assertEquals("2027-02-28", withPart("2028-02-29", g, Part.YEAR, 2027))
        // 1403 is a leap year, 1404 is not.
        assertEquals(iso(1404, 12, 29), withPart(iso(1403, 12, 30), p, Part.YEAR, 1404))
        assertEquals(1..29, valueAndRange(iso(1404, 12, 1), p, Part.DAY).second)
        assertEquals(1..30, valueAndRange(iso(1403, 12, 1), p, Part.DAY).second)
        // 1290 to 1303 have the months of the time: Khordad 1302 had 32 days, Azar 1303 had 29.
        assertEquals(1..32, valueAndRange(iso(1302, 3, 1), p, Part.DAY).second)
        assertEquals("1923-06-22", withPart(iso(1302, 3, 1), p, Part.DAY, 32))
        assertEquals(iso(1302, 4, 31), withPart(iso(1302, 3, 32), p, Part.MONTH, 4))
        assertEquals(1..29, valueAndRange(iso(1303, 9, 1), p, Part.DAY).second)
    }

    /** No part leads out of the years 1201 to 1599, and every date there is one both calendars' pickers can show. */
    @Test fun theYearsEnd() {
        assertEquals(iso(1201, 1, 1), withPart(iso(1201, 1, 1), g, Part.MONTH, 1))
        assertEquals(1201..1599, valueAndRange(TODAY, p, Part.YEAR).second)
        for (d in listOf(iso(1201, 1, 1), iso(1599, 12, 29))) for (c in listOf(p, g)) for (part in Part.entries) {
            val (at, range) = valueAndRange(d, c, part)
            assertEquals(true, at in range)
            for (to in listOf(range.first, range.last)) withPart(d, c, part, to).let { assertEquals(it, true, it >= iso(1201, 1, 1) && it <= iso(1599, 12, 29)) }
        }
    }

    /** From any day, either date can be turned to any other: here, 12 Mordad 1366. */
    @Test fun reachesAFarDate() =
        assertEquals("1987-08-03", withPart(withPart(withPart(TODAY, p, Part.YEAR, 1366), p, Part.MONTH, 5), p, Part.DAY, 12))
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class WearDataTest {
    /** A watch face gets the day alone for its short text, and the whole date for its long one. */
    @Test fun watchFaceData() {
        org.gahshomar.shared.clock = { "2026-05-21" }
        testStore(Lang.EN)
        val s = org.robolectric.Robolectric.setupService(DateComplicationService::class.java)
        val at = java.time.Instant.EPOCH
        val res = ApplicationProvider.getApplicationContext<Context>().resources
        val short = s.getPreviewData(androidx.wear.watchface.complications.data.ComplicationType.SHORT_TEXT) as androidx.wear.watchface.complications.data.ShortTextComplicationData
        assertEquals("31", short.text.getTextAt(res, at).toString())
        assertEquals(null, short.title)
        assertEquals(null, short.monochromaticImage)
        val long = s.getPreviewData(androidx.wear.watchface.complications.data.ComplicationType.LONG_TEXT) as androidx.wear.watchface.complications.data.LongTextComplicationData
        assertEquals("31 Ordibehesht 1405", long.text.getTextAt(res, at).toString())
    }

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

/** The tile, drawn by the system's renderer. */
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
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w227dp-h227dp-round-watch-xhdpi") fun largeLongFaOnPersianWatch() = picture("persian-watch-long", Lang.FA, longFa)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w227dp-h227dp-round-watch-xhdpi") fun largeLongEnOnPersianWatch() = picture("persian-watch-long", Lang.EN, longEn)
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
