package org.gahshomar.app

import android.content.Context
import android.view.View
import android.widget.FrameLayout
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.appwidget.ExperimentalGlanceRemoteViewsApi
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.compose
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import kotlinx.coroutines.runBlocking
import org.gahshomar.app.glance.ComingUpWidget
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.TodayWidget
import org.gahshomar.core.Lang
import org.gahshomar.shared.clock
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode


/** The home-screen widgets at their default sizes, rendered from their real RemoteViews. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
@OptIn(ExperimentalGlanceRemoteViewsApi::class)
class WidgetScreenshots {
    private fun shot(name: String, lang: Lang, w: GlanceAppWidget, size: DpSize) =
        renderWidget("build/screenshots/$name.png", lang, w, size).also { t ->
            // Rule persian-digits-and-separator: no Latin digit and no "·" in a Persian widget.
            if (lang == Lang.FA) {
                val bad = t.filter { s -> s.any { it in '0'..'9' } || '·' in s }
                org.junit.Assert.assertTrue("Latin digits or \"·\" in Persian text: $bad", bad.isEmpty())
            }
        }

    // Rule glance-persian-only: the small widget shows the Persian date and no event or countdown.
    @Test fun todayFa() {
        val t = shot("widget-today-fa", Lang.FA, TodayWidget(), DpSize(170.dp, 170.dp))
        org.junit.Assert.assertTrue(t.toString(), t.none { "سارا" in it || "فردا" in it })
    }

    @Test @Config(qualifiers = "+night") fun todayFaDark() {
        shot("widget-today-fa-dark", Lang.FA, TodayWidget(), DpSize(170.dp, 170.dp))
    }

    @Test fun todayEn() {
        val t = shot("widget-today-en", Lang.EN, TodayWidget(), DpSize(170.dp, 170.dp))
        org.junit.Assert.assertTrue(t.toString(), t.none { "Sara" in it || "Tomorrow" in it || "December" in it })
    }
    @Test fun comingUpEn() { shot("widget-coming-en", Lang.EN, ComingUpWidget(), DpSize(360.dp, 170.dp)) }
    @Test fun comingUpFa() { shot("widget-coming-fa", Lang.FA, ComingUpWidget(), DpSize(360.dp, 170.dp)) }
    @Test @Config(qualifiers = "+night") fun comingUpFaDark() { shot("widget-coming-fa-dark", Lang.FA, ComingUpWidget(), DpSize(360.dp, 170.dp)) }
    @Test @Config(qualifiers = "+night") fun comingUpEnDark() { shot("widget-coming-en-dark", Lang.EN, ComingUpWidget(), DpSize(360.dp, 170.dp)) }
    // Azar 1405 spans six weeks: its last day (30, Yalda) must be in the grid.
    @Test fun monthEn() {
        val t = shot("widget-month-en", Lang.EN, MonthWidget(), DpSize(360.dp, 380.dp))
        org.junit.Assert.assertTrue(t.toString(), t.any { it.startsWith("30") && !it.contains(" ") })
    }

    @Test fun monthFa() {
        val t = shot("widget-month-fa", Lang.FA, MonthWidget(), DpSize(360.dp, 380.dp))
        org.junit.Assert.assertTrue(t.toString(), t.any { it.startsWith("۳۰") && !it.contains(" ") })
    }

    @Test @Config(qualifiers = "+night") fun monthFaDark() {
        shot("widget-month-fa-dark", Lang.FA, MonthWidget(), DpSize(360.dp, 380.dp))
    }

    @Test @Config(qualifiers = "+night") fun monthEnDark() { shot("widget-month-en-dark", Lang.EN, MonthWidget(), DpSize(360.dp, 380.dp)) }
    @Test fun todayIconEn() { shot("widget-today-icon-en", Lang.EN, TodayWidget(), DpSize(64.dp, 64.dp)) }
    @Test @Config(qualifiers = "+night") fun todayIconEnDark() { shot("widget-today-icon-en-dark", Lang.EN, TodayWidget(), DpSize(64.dp, 64.dp)) }
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun todayIconFa() { shot("widget-today-icon-fa", Lang.FA, TodayWidget(), DpSize(64.dp, 64.dp)) }
    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun todayIconFaDark() { shot("widget-today-icon-fa-dark", Lang.FA, TodayWidget(), DpSize(64.dp, 64.dp)) }
    @Test @Config(qualifiers = "+night") fun todayEnDark() { shot("widget-today-en-dark", Lang.EN, TodayWidget(), DpSize(170.dp, 170.dp)) }

    @Test fun monthTallEn() {
        val t = shot("widget-month-tall-en", Lang.EN, MonthWidget(), DpSize(360.dp, 500.dp))
        org.junit.Assert.assertTrue(t.toString(), t.any { it.startsWith("30") && !it.contains(" ") })
    }
}

/** Long event names wrap in the widgets instead of ending in "…", on a phone in either language. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class WidgetLongNames {
    private fun shot(name: String, lang: Lang, w: GlanceAppWidget, size: DpSize, scale: Float = 1f, months: Boolean = false, day: String = TODAY, shown: DpSize = size) {
        org.robolectric.RuntimeEnvironment.setFontScale(scale)
        val title = if (lang == Lang.FA) "سالگرد ازدواج عمو بهرام و خاله مهتاب در شیراز" else "Wedding anniversary of Bahram and Mahtab in Shiraz"
        val events = """[{"id":"x1","title":"$title","cal":"persian","m":${if (day == TODAY) 9 else 2},"d":${if (day == TODAY) 28 else 31},"y":1371,"alarm":1,"note":""}]"""
        val t = renderWidget("build/screenshots/$name.png", lang, w, size, events, if (months) monthsOpen(day) else null, day, shown)
        val texts = views.filterIsInstance<android.widget.TextView>()
        val cut = texts.filter { t ->
            val l = t.layout ?: return@filter true
            val r = android.graphics.Rect()
            org.gahshomar.shared.breaksWord(l) || (0 until l.lineCount).any { l.getEllipsisCount(it) > 0 } || l.height > t.height + 1 || !t.getLocalVisibleRect(r) || r.height() < t.height || r.width() < t.width
        }
        // Buttons, chips and the selected day's round mark, too.
        val clipped = views.filter { v -> v.width > 0 && v.height > 0 && android.graphics.Rect().let { r -> !v.getLocalVisibleRect(r) || r.width() < v.width || r.height() < v.height } }
        org.junit.Assert.assertTrue("Clipped in $name: " + clipped.map { "${it.javaClass.simpleName} ${it.width}x${it.height}" }, clipped.isEmpty())
        org.junit.Assert.assertTrue("Cut in $name: " + cut.map { it.text }, cut.isEmpty())
        // The name, and in the Month widget every control (rule quick-controls), at any size.
        org.junit.Assert.assertTrue("$name: $t", w is TodayWidget || t.any { title in it })
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        if (w is MonthWidget) for (c in listOf("‹", "›", f.t.today) + org.gahshomar.core.CalendarKind.entries.map { f.calName(it) })
            org.junit.Assert.assertTrue("$name lacks $c", c in t)
    }

    /** Where [b] has something drawn. */
    private fun ink(b: android.graphics.Bitmap) = android.graphics.Rect().apply {
        for (y in 0 until b.height) for (x in 0 until b.width) if (android.graphics.Color.alpha(b.getPixel(x, y)) > 0) union(android.graphics.Rect(x, y, x + 1, y + 1))
    }

    /** The room the last widget's date takes, as parts of the widget's width and height. */
    private fun fill(): Pair<Float, Float> {
        val drawn = views.filterIsInstance<android.widget.ImageView>().filter { it.drawable is android.graphics.drawable.BitmapDrawable }
        val all = android.graphics.Rect()
        for (v in drawn) all.union(ink((v.drawable as android.graphics.drawable.BitmapDrawable).bitmap))
        val b = (drawn[0].drawable as android.graphics.drawable.BitmapDrawable).bitmap
        val k = minOf(drawn[0].width / b.width.toFloat(), drawn[0].height / b.height.toFloat())
        val card = views.first { v -> v.contentDescription != null }
        return all.width() * k / card.width to all.height() * k / card.height
    }

    /** The Today widget's date is as large as the widget lets it be, a one-digit day too (Amir, 2026-12-25: "it's too small"). */
    private fun fills(lang: Lang) {
        val bad = mutableListOf<String>()
        for (day in listOf("2026-12-25", TODAY, LONG_DATE)) for ((w, h) in listOf(48 to 48, 64 to 64, 80 to 80, 110 to 110, 142 to 157, 170 to 170, 184 to 200, 250 to 110, 300 to 180, 360 to 380, 57 to 102, 110 to 170)) {
            shot("fill/today-${lang.name.lowercase()}-$day-${w}x$h", lang, TodayWidget(), DpSize(w.dp, h.dp), 1f, false, day)
            val (x, y) = fill()
            if (x < 0.69f && y < 0.69f) bad += "$day $w x $h: ${(x * 100).toInt()} % of the width, ${(y * 100).toInt()} % of the height"
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }
    @Test fun fillsEn() = fills(Lang.EN)
    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun fillsFa() = fills(Lang.FA)
    /** The app in Persian on a phone in English, as on Amir's. */
    @Test @Config(qualifiers = "+night") fun fillsFaOnAnEnglishPhone() = fills(Lang.FA)

    /** Every widget size a launcher may give, at normal, large and largest text. */
    private fun sweep(lang: Lang, day: String) {
        val l = lang.name.lowercase() + if (day == TODAY) "" else "-longdate"
        val bad = mutableListOf<String>()
        fun check(name: String, w: GlanceAppWidget, size: Pair<Int, Int>, scale: Float, months: Boolean = false) =
            runCatching {
                shot("sweep/widget-$name-$l-${size.first}x${size.second}-${(scale * 100).toInt()}" + if (months) "-months" else "", lang, w, DpSize(size.first.dp, size.second.dp), scale, months, day)
            }.onFailure { bad += it.message!! }
        for (scale in listOf(1f, 1.3f, 2f)) {
            // One cell of a phone upright and sideways, of a tablet, and long one-cell strips: day and month.
            for (size in listOf(40 to 40, 48 to 48, 57 to 102, 64 to 64, 80 to 80, 127 to 51, 57 to 220, 276 to 57)) {
                check("today", TodayWidget(), size, scale)
                // Two drawn texts, whole and apart, and the full date for screen readers.
                val drawn = views.filterIsInstance<android.widget.ImageView>().filter { it.drawable is android.graphics.drawable.BitmapDrawable }
                val boxes = drawn.map { ink((it.drawable as android.graphics.drawable.BitmapDrawable).bitmap) }
                if (drawn.size != 2 || boxes.any { it.isEmpty } || android.graphics.Rect.intersects(boxes[0], boxes[1])) bad += "icon size $size at $scale: $boxes"
                val said = views.mapNotNull { it.contentDescription?.toString() }
                val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
                if (said.none { f.persianLong(day) in it }) bad += "icon size $size says $said"
            }
            for (size in listOf(130 to 102, 110 to 110, 110 to 170, 150 to 150, 170 to 170, 250 to 110)) check("today", TodayWidget(), size, scale)
            for (size in listOf(250 to 110, 250 to 170, 320 to 110, 320 to 170, 360 to 170, 360 to 250, 420 to 200)) check("coming", ComingUpWidget(), size, scale)
            for (size in listOf(250 to 250, 250 to 380, 250 to 450, 250 to 600, 300 to 600, 320 to 300, 320 to 380, 360 to 300, 360 to 380, 360 to 500, 420 to 600))
                for (months in listOf(false, true)) check("month", MonthWidget(), size, scale, months)
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }

    /** Some launchers (the Pixel's, on Android 17) count their own margin of 8 dp a side in the size they tell. */
    private fun margins(lang: Lang) {
        val bad = mutableListOf<String>()
        val m = 16
        fun check(name: String, w: GlanceAppWidget, width: Int, height: Int, months: Boolean = false, day: String) = runCatching {
            shot("sweep/margin-$name-${lang.name.lowercase()}-${width}x$height$day" + if (months) "-months" else "", lang, w, DpSize((width + m).dp, (height + m).dp), 1f, months, day, DpSize(width.dp, height.dp))
        }.onFailure { bad += it.message!! }
        for (day in listOf(TODAY, LONG_DATE)) {
            for ((w, h) in listOf(48 to 48, 57 to 90, 64 to 64, 127 to 51, 130 to 130, 170 to 170)) check("today", TodayWidget(), w, h, day = day)
            for ((w, h) in listOf(320 to 170, 360 to 190)) check("coming", ComingUpWidget(), w, h, day = day)
            for ((w, h) in listOf(320 to 380, 360 to 380, 373 to 409, 420 to 600)) for (months in listOf(false, true)) check("month", MonthWidget(), w, h, months, day)
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }
    @Test @Config(qualifiers = "w480dp-h800dp-xhdpi") fun marginsEn() = margins(Lang.EN)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun marginsFa() = margins(Lang.FA)

    @Test @Config(qualifiers = "w480dp-h800dp-xhdpi") fun everySizeEn() = sweep(Lang.EN, TODAY)
    @Test @Config(qualifiers = "w480dp-h800dp-xhdpi") fun everySizeEnLongDate() = sweep(Lang.EN, LONG_DATE)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun everySizeFa() = sweep(Lang.FA, TODAY)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun everySizeFaLongDate() = sweep(Lang.FA, LONG_DATE)
    @Test fun comingUpEn() = shot("widget-long-coming-en", Lang.EN, ComingUpWidget(), DpSize(360.dp, 170.dp))
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun comingUpFa() = shot("widget-long-coming-fa", Lang.FA, ComingUpWidget(), DpSize(360.dp, 170.dp))
    @Test fun monthShortEn() = shot("widget-long-month-short-en", Lang.EN, MonthWidget(), DpSize(360.dp, 380.dp))
    @Test fun monthEn() = shot("widget-long-month-en", Lang.EN, MonthWidget(), DpSize(360.dp, 500.dp))
    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun comingUpFaDark() = shot("widget-long-coming-fa-dark", Lang.FA, ComingUpWidget(), DpSize(360.dp, 170.dp))
    @Test @Config(qualifiers = "+night") fun monthEnDark() = shot("widget-long-month-en-dark", Lang.EN, MonthWidget(), DpSize(360.dp, 500.dp))
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun monthFa() = shot("widget-long-month-fa", Lang.FA, MonthWidget(), DpSize(360.dp, 500.dp))
}

/** The 12 months in the Month widget leave the "Coming up" list whole (a Glance column drops its 11th child). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class WidgetMonthsMode {
    private fun months(name: String, lang: Lang) = renderWidget(
        "build/screenshots/$name.png", lang, MonthWidget(), DpSize(360.dp, 500.dp),
        state = monthsOpen(TODAY),
    )

    @Test fun en() {
        val t = months("widget-months-en", Lang.EN)
        org.junit.Assert.assertTrue(t.toString(), "Esfand" in t && "Coming up" in t && "Sara's birthday" in t.drop(t.indexOf("Coming up")))
    }

    @Test @Config(qualifiers = "+night") fun enDark() { months("widget-months-en-dark", Lang.EN) }

    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun faDark() { months("widget-months-fa-dark", Lang.FA) }

    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun fa() {
        val t = months("widget-months-fa", Lang.FA)
        org.junit.Assert.assertTrue(t.toString(), "اسفند" in t && "تولد سارا" in t)
    }
}

/** Sources of the widget picker's pictures: scripts/widget-previews.py turns them into res/drawable*-nodpi/widget_*_preview.png. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class WidgetPreviews {
    private fun all(lang: Lang) {
        val l = lang.name.lowercase()
        renderWidget("build/screenshots/preview-today-$l.png", lang, TodayWidget(), DpSize(170.dp, 170.dp))
        renderWidget("build/screenshots/preview-coming-$l.png", lang, ComingUpWidget(), DpSize(360.dp, 170.dp))
        renderWidget("build/screenshots/preview-month-$l.png", lang, MonthWidget(), DpSize(360.dp, 380.dp))
    }

    @Test fun en() = all(Lang.EN)
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun fa() = all(Lang.FA)
}

/** Wednesday 30 Ordibehesht 1405, about the widest date there is. */
private const val LONG_DATE = "2026-05-20"

/** The Month widget's state with its 12 months open. */
private fun monthsOpen(day: String) = androidx.datastore.preferences.core.preferencesOf(
    androidx.datastore.preferences.core.stringPreferencesKey("mode") to "months",
    androidx.datastore.preferences.core.stringPreferencesKey("on") to day,
)

/** Every view of the last rendered widget. */
private var views: List<android.view.View> = emptyList()

private fun all(v: android.view.View): List<android.view.View> =
    listOf(v) + if (v is android.view.ViewGroup) (0 until v.childCount).flatMap { all(v.getChildAt(it)) } else emptyList()

private fun texts(v: android.view.View): List<String> =
    if (v is android.view.ViewGroup) (0 until v.childCount).flatMap { texts(v.getChildAt(it)) }
    else listOfNotNull((v as? android.widget.TextView)?.text?.toString())

/** Renders a widget from its real RemoteViews on a wallpaper-like frame into [path]; returns its texts. */
@OptIn(ExperimentalGlanceRemoteViewsApi::class)
/** Draws [w] made for [size], in a view of size [shown]: what a launcher says and what it gives can differ. */
fun renderWidget(path: String, lang: Lang, w: GlanceAppWidget, size: DpSize, events: String = SAMPLES, state: androidx.datastore.preferences.core.Preferences? = null, day: String = TODAY, shown: DpSize = size): List<String> {
    clock = { day }
    testState(lang, events)
    val ctx = ApplicationProvider.getApplicationContext<Context>()
    val rv = runBlocking { w.compose(ctx, size = size, state = state) }
    val activity = Robolectric.buildActivity(android.app.Activity::class.java).setup().get()
    val frame = FrameLayout(activity)
    val d = activity.resources.displayMetrics.density
    val pad = (16 * d).toInt()
    frame.setPadding(pad, pad, pad, pad)
    frame.setBackgroundColor(0xFF7C8DA6.toInt())
    val v = rv.apply(activity, frame)
    frame.addView(v, FrameLayout.LayoutParams((shown.width.value * d).toInt(), (shown.height.value * d).toInt()))
    activity.setContentView(frame, FrameLayout.LayoutParams((shown.width.value * d).toInt() + 2 * pad, (shown.height.value * d).toInt() + 2 * pad))
    // Lay out now: the capture does it only when pictures are recorded, and the checks run either way.
    org.robolectric.shadows.ShadowLooper.idleMainLooper()
    frame.captureRoboImage(path)
    views = all(frame)
    return texts(frame)
}
