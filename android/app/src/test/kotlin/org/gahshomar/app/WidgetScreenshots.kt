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
import org.gahshomar.app.glance.CoverWidget
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.TodayWidget
import org.gahshomar.core.Lang
import org.gahshomar.shared.clock
import org.gahshomar.shared.comingUp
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

    @Test fun todayFa() { shot("widget-today-fa", Lang.FA, TodayWidget(), DpSize(178.dp, 178.dp)) }
    @Test @Config(qualifiers = "+night") fun todayFaDark() { shot("widget-today-fa-dark", Lang.FA, TodayWidget(), DpSize(178.dp, 178.dp)) }
    @Test fun todayEn() { shot("widget-today-en", Lang.EN, TodayWidget(), DpSize(178.dp, 178.dp)) }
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
    @Test @Config(qualifiers = "+night") fun todayEnDark() { shot("widget-today-en-dark", Lang.EN, TodayWidget(), DpSize(178.dp, 178.dp)) }

    @Test fun monthTallEn() {
        val t = shot("widget-month-tall-en", Lang.EN, MonthWidget(), DpSize(360.dp, 500.dp))
        org.junit.Assert.assertTrue(t.toString(), t.any { it.startsWith("30") && !it.contains(" ") })
    }
}

/**
 * From Android 13 the app's process has the language written to App languages, while the launcher
 * lays the widgets out in the phone's. A widget in Persian on an English phone is mirrored all the
 * same, and so is one in English on a Persian phone.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class WidgetsInTheAppsLanguage {
    /** What Android does to the app's resources (and not to the launcher's) for a language in App languages. */
    private fun inTheAppsLanguage(lang: Lang): (Context) -> Context = { app ->
        val own = android.content.res.Configuration(app.resources.configuration).apply { setLocale(java.util.Locale.forLanguageTag(if (lang == Lang.FA) "fa" else "en")) }
        app.createConfigurationContext(own).also {
            org.junit.Assert.assertEquals(lang == Lang.FA, it.resources.configuration.layoutDirection == View.LAYOUT_DIRECTION_RTL)
        }
    }

    /** Where everything of the last widget is on the screen, with its text. */
    private fun places() = views.map { v ->
        val at = IntArray(2).also { v.getLocationOnScreen(it) }
        "${v.javaClass.simpleName} ${at[0]},${at[1]} ${v.width}x${v.height} ${(v as? android.widget.TextView)?.text ?: ""}"
    }

    /** Texts of the last widget with a line that does not begin at the reading side of [lang] (the ones in the middle aside). */
    private fun astray(lang: Lang) = views.filterIsInstance<android.widget.TextView>().filter { t ->
        val l = t.layout
        l != null && t.gravity and android.view.Gravity.HORIZONTAL_GRAVITY_MASK != android.view.Gravity.CENTER_HORIZONTAL &&
            (0 until l.lineCount).any { n -> (if (lang == Lang.FA) l.width - l.getLineRight(n) else l.getLineLeft(n)) > 2 }
    }.map { it.text.toString() }

    /** The one-letter texts of the last widget's week, from left to right. */
    private fun week(letters: Set<String>) = views.filterIsInstance<android.widget.TextView>().filter { it.text.toString() in letters }
        .map { v -> IntArray(2).also { v.getLocationOnScreen(it) }[0] to v.text.toString() }.sortedBy { it.first }.map { it.second }

    private fun check(lang: Lang, phoneRtl: Boolean) {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        org.junit.Assert.assertEquals("the phone's own direction", phoneRtl, AppLanguage.phoneRtl(ctx))
        org.junit.Assert.assertEquals("and through the app's own resources", phoneRtl, AppLanguage.phoneRtl(inTheAppsLanguage(lang)(ctx)))
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        val l = lang.name.lowercase()
        for ((name, w, size) in listOf(Triple("month", MonthWidget(), DpSize(360.dp, 380.dp)), Triple("coming", ComingUpWidget(), DpSize(360.dp, 170.dp)), Triple("today", TodayWidget(), DpSize(178.dp, 178.dp)))) {
            renderWidget("build/screenshots/app-language/widget-$name-$l-phone-language.png", lang, w, size)
            val phone = places()
            val shown = renderWidget("build/screenshots/app-language/widget-$name-$l-app-language.png", lang, w, size, app = inTheAppsLanguage(lang))
            org.junit.Assert.assertEquals("$name-$l: the same with the app's own language in its resources", phone.joinToString("\n"), places().joinToString("\n"))
            org.junit.Assert.assertEquals("$name-$l: every text begins at the app's reading side", emptyList<String>(), astray(lang))
            // A launcher without supportsRtl lays out from left to right on every phone: nothing of ours may move on an English one.
            if (!phoneRtl) {
                renderWidget("build/screenshots/app-language/widget-$name-$l-launcher-without-rtl.png", lang, w, size, app = inTheAppsLanguage(lang), rtlLauncher = false)
                org.junit.Assert.assertEquals("$name-$l: the same in a launcher without right-to-left", phone.joinToString("\n"), places().joinToString("\n"))
                org.junit.Assert.assertEquals("$name-$l: every text begins at the app's reading side, in a launcher without right-to-left", emptyList<String>(), astray(lang))
            }
            if (w is MonthWidget) {
                // The week and the row of buttons run in the app's direction, not the phone's.
                val week = (if (lang == Lang.FA) 19..25 else 21..27).map { f.wshort("2026-12-$it").take(1) }
                org.junit.Assert.assertEquals("$name-$l: the week runs in the app's direction", if (f.rtl) week.reversed() else week, week(week.toSet()))
                // Mixed texts keep their order: the marks that isolate them are there.
                org.junit.Assert.assertTrue("$name-$l: $shown", shown.any { it.startsWith(if (f.rtl) "\u2067" else "\u2066") })
            }
            if (phoneRtl) {
                // On a Persian phone such a launcher mirrors the whole widget, and a widget cannot know: its texts go along, or the heading stands beside the "+".
                renderWidget("build/screenshots/app-language/widget-$name-$l-launcher-without-rtl.png", lang, w, size, app = inTheAppsLanguage(lang), rtlLauncher = false)
                org.junit.Assert.assertEquals("$name-$l: every text goes along to the right, in a launcher without right-to-left", emptyList<String>(), astray(Lang.FA))
            }
        }
    }

    @Test fun persianOnAnEnglishPhone() = check(Lang.FA, phoneRtl = false)
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun englishOnAPersianPhone() = check(Lang.EN, phoneRtl = true)
    /** The developer option "Force RTL layout direction" turns the launcher of an English phone too, whatever the app's language. */
    @Test fun anEnglishPhoneForcedRightToLeft() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        org.junit.Assert.assertFalse(AppLanguage.phoneRtl(ctx))
        org.robolectric.shadows.ShadowSystemProperties.override("debug.force_rtl", "true")
        org.junit.Assert.assertTrue("the phone's own direction", AppLanguage.phoneRtl(ctx))
        for (tag in listOf("fa", "en")) {
            val own = ctx.createConfigurationContext(android.content.res.Configuration(ctx.resources.configuration).apply { setLocale(java.util.Locale.forLanguageTag(tag)) })
            org.junit.Assert.assertTrue("and through the app's own resources in $tag", AppLanguage.phoneRtl(own))
        }
    }
    /** Before Android 13 there is no language of the app's own. */
    @Test @Config(sdk = [31]) fun persianOnAnEnglishPhoneOlderAndroid() = check(Lang.FA, phoneRtl = false)
    @Test @Config(sdk = [31], qualifiers = "+fa-rIR-ldrtl") fun englishOnAPersianPhoneOlderAndroid() = check(Lang.EN, phoneRtl = true)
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
        // The name (not in the smallest Month widget, whose room the dates take), and in the Month widget both dates and every control (rule quick-controls), at any size.
        val said = t + views.mapNotNull { it.contentDescription?.toString() }
        org.junit.Assert.assertTrue("$name: $said", w is TodayWidget || w is MonthWidget && size.height <= 250.dp || said.any { title in it && '…' !in it })
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        if (w is MonthWidget) for (c in listOf(f.t.previousMonth, f.t.nextMonth, f.t.today) + org.gahshomar.core.CalendarKind.entries.map { f.calName(it) } + org.gahshomar.core.CalendarKind.entries.map { f.long(day, it) })
            org.junit.Assert.assertTrue("$name lacks $c", t.any { c in it })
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

    /** The height in dp of the largest digit drawn in the last widget. */
    private fun digit(): Float = views.filterIsInstance<android.widget.ImageView>().mapNotNull { v -> (v.drawable as? android.graphics.drawable.BitmapDrawable)?.let { v to it.bitmap } }.maxOf { (v, b) ->
        val px = IntArray(b.width * b.height).also { b.getPixels(it, 0, b.width, 0, 0, b.width, b.height) }
        var best = 0
        for (start in px.indices) {
            if (px[start] ushr 24 < 128) continue
            var top = start / b.width
            var bottom = top
            val todo = ArrayDeque(listOf(start))
            px[start] = 0
            while (todo.isNotEmpty()) {
                val i = todo.removeLast()
                top = minOf(top, i / b.width)
                bottom = maxOf(bottom, i / b.width)
                for (n in listOf(i - 1, i + 1, i - b.width, i + b.width)) if (n in px.indices && px[n] ushr 24 >= 128) { px[n] = 0; todo += n }
            }
            best = maxOf(best, bottom - top + 1)
        }
        best * minOf(v.width / b.width.toFloat(), v.height / b.height.toFloat()) / v.resources.displayMetrics.density
    }

    /** Below 2×2 the Today widget's date is as large as the widget lets it be, a one-digit day too (rule android-today-widget-fills). */
    private fun fills(lang: Lang, folder: String = "fill") {
        val bad = mutableListOf<String>()
        for (day in listOf("2026-12-25", TODAY, LONG_DATE)) for ((w, h) in listOf(48 to 48, 64 to 64, 80 to 80, 110 to 110, 128 to 128, 250 to 110, 360 to 120, 57 to 102, 110 to 170, 120 to 300)) {
            shot("$folder/today-${lang.name.lowercase()}-$day-${w}x$h", lang, TodayWidget(), DpSize(w.dp, h.dp), 1f, false, day)
            val (x, y) = fill()
            if (x < 0.66f && y < 0.66f) bad += "$day $w x $h: ${(x * 100).toInt()} % of the width, ${(y * 100).toInt()} % of the height"
            // A wider or higher widget never has a smaller day number than the square one in it.
            val has = digit()
            if (w != h) shot("$folder/today-${lang.name.lowercase()}-$day-${minOf(w, h)}x${minOf(w, h)}", lang, TodayWidget(), DpSize(minOf(w, h).dp, minOf(w, h).dp), 1f, false, day)
            if (w != h && minOf(w, h) >= 100 && has < digit() * 0.9f) bad += "$day $w x $h: the day is $has dp high, ${digit()} in the square"
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }
    /** No width makes the day number much smaller than it is in the square widget of the same height. */
    private fun wide(lang: Lang) {
        val bad = mutableListOf<String>()
        for (day in listOf("2026-12-25", TODAY, LONG_DATE)) for (h in listOf(100, 126)) {
            fun at(w: Int): Float {
                shot("wide/today-${lang.name.lowercase()}-$day-${w}x$h", lang, TodayWidget(), DpSize(w.dp, h.dp), 1f, false, day)
                return digit()
            }
            val square = at(h)
            for (k in listOf(1.1f, 1.2f, 1.3f, 1.4f, 1.5f, 1.7f, 2f)) (h * k).toInt().takeIf { it <= 370 }?.let { w ->
                val has = at(w)
                if (has < square * 0.9f) bad += "$day $w x $h: the day is $has dp high, $square in the square"
            }
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }
    @Test fun wideEn() = wide(Lang.EN)
    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun wideFa() = wide(Lang.FA)

    @Test fun fillsEn() = fills(Lang.EN)
    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun fillsFa() = fills(Lang.FA)
    /** The app in Persian on a phone in English. */
    @Test @Config(qualifiers = "+night") fun fillsFaOnAnEnglishPhone() = fills(Lang.FA, "fill-english-phone")

    /** Persian numbers in the Month widget look about as large as Latin ones, at every text size, unless they already take the whole row. */
    @Test @Config(qualifiers = "w480dp-h800dp-xhdpi") fun persianNumbersInTheMonth() {
        val bad = mutableListOf<String>()
        var spare = 0f // of the row's height, in the last widget
        fun day(lang: Lang, w: Int, h: Int, scale: Float): Float {
            shot("numbers/month-${lang.name.lowercase()}-${w}x$h-${(scale * 100).toInt()}", lang, MonthWidget(), DpSize(w.dp, h.dp), scale)
            val seven = if (lang == Lang.FA) "۷" else "7"
            val v = views.filterIsInstance<android.widget.TextView>().first { it.text.toString() == seven }
            val r = android.graphics.Rect().also { v.paint.getTextBounds(seven, 0, 1, it) }
            val density = v.resources.displayMetrics.density
            fun y(text: String) = views.filterIsInstance<android.widget.TextView>().first { it.text.toString() == text }.let { t -> IntArray(2).also(t::getLocationInWindow)[1] }
            spare = ((if (lang == Lang.FA) y("۱۵") - y("۸") else y("15") - y("8")) - v.height) / density
            return r.height() / density
        }
        for (scale in listOf(1f, 1.3f, 2f)) for ((w, h) in listOf(250 to 380, 320 to 380, 360 to 380, 360 to 500, 420 to 600)) {
            val fa = day(Lang.FA, w, h, scale)
            val left = spare
            val en = day(Lang.EN, w, h, scale)
            println("numbers $w x $h at $scale: fa $fa en $en, left $left")
            if (fa < en * 0.75f && left > 9) bad += "$w x $h at $scale: $fa dp, Latin $en"
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }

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
                // Three cells wide the month stands above the weekday, which is in the day's picture: no point is drawn in both.
                val apart = if (size.first < 160) !android.graphics.Rect.intersects(boxes[0], boxes[1]) else drawn.map { (it.drawable as android.graphics.drawable.BitmapDrawable).bitmap }.let { (a, b) ->
                    (0 until a.height).none { y -> (0 until a.width).any { x -> android.graphics.Color.alpha(a.getPixel(x, y)) > 0 && android.graphics.Color.alpha(b.getPixel(x, y)) > 0 } }
                }
                if (drawn.size != 2 || boxes.any { it.isEmpty } || !apart) bad += "icon size $size at $scale: $boxes"
                val said = views.mapNotNull { it.contentDescription?.toString() }
                val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
                if (said.none { f.persianLong(day) in it }) bad += "icon size $size says $said"
            }
            for (size in listOf(130 to 102, 110 to 110, 110 to 170, 250 to 110)) check("today", TodayWidget(), size, scale)
            for (size in listOf(250 to 110, 250 to 170, 320 to 110, 320 to 170, 360 to 170, 360 to 250, 420 to 200, 180 to 220, 250 to 380, 360 to 520)) check("coming", ComingUpWidget(), size, scale)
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
            for ((w, h) in listOf(48 to 48, 57 to 90, 64 to 64, 127 to 51, 100 to 100)) check("today", TodayWidget(), w, h, day = day)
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

/** The Today widget from 2×2 up: the date and the next events (rule android-today-widget-events). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class TodayWidgetEvents {
    /** A person's event: title in both languages, day of Azar or of the later month. */
    private fun event(n: Int, fa: String, en: String, m: Int, d: Int) =
        """{"id":"x$n","title":"$fa","titleEn":"$en","cal":"persian","m":$m,"d":$d,"y":1371,"alarm":1,"note":"","sample":true}"""

    private val sara = event(1, "تولد سارا", "Sara's birthday", 9, 28)
    private val long = event(2, "سالگرد ازدواج مامان و بابا در اصفهان", "Mum and Dad's wedding anniversary", 9, 28)
    private val longest = event(3, "سالگرد ازدواج عمو بهرام و خاله مهتاب در شیراز", "Wedding anniversary of Bahram and Mahtab in Shiraz", 9, 28)
    private val kian = event(4, "تولد کیان", "Kian's birthday", 10, 2)
    private val bozorg = event(6, "سالگرد پدربزرگ", "Baba Bozorg's memorial", 9, 30)
    private val reza = event(5, "تولد رضا", "Reza's birthday", 10, 5)

    private class Shown(val events: List<String>, val more: Int)

    /** Renders [events] with or without the occasions; what the widget says, after checking that nothing is cut. */
    private fun shot(name: String, lang: Lang, events: List<String>, occasions: Boolean, size: DpSize = DpSize(178.dp, 178.dp), day: String = TODAY, shown: DpSize = size, scale: Float = 1f): Shown {
        org.robolectric.RuntimeEnvironment.setFontScale(scale)
        renderWidget("build/screenshots/$name.png", lang, TodayWidget(), size, events.joinToString(",", "[", "]"), null, day, shown, occasions)
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        val said = views.mapNotNull { it.contentDescription?.toString() }
        org.junit.Assert.assertTrue("$name says $said", said.any { f.persianLong(day) in it })
        val clipped = views.filter { v -> v.width > 0 && v.height > 0 && android.graphics.Rect().let { r -> !v.getLocalVisibleRect(r) || r.width() < v.width || r.height() < v.height } }
        org.junit.Assert.assertTrue("Clipped in $name: " + clipped.map { "${it.javaClass.simpleName} ${it.width}x${it.height}" }, clipped.isEmpty())
        // A picture given less room than it was drawn for is shrunk.
        val small = views.filterIsInstance<android.widget.ImageView>().filter { v -> (v.drawable as? android.graphics.drawable.BitmapDrawable)?.bitmap?.let { it.width > v.width + 2 || it.height > v.height + 2 } == true }
        org.junit.Assert.assertTrue("Shrunk in $name: ${small.size}", small.isEmpty() || views.count { it.contentDescription != null } == 1)
        if (lang == Lang.FA) org.junit.Assert.assertTrue("$name: $said", said.none { s -> s.any { it in '0'..'9' } || '·' in s })
        val more = said.firstOrNull { it.endsWith(f.t.moreEvents("")) }?.filter { it.isDigit() }?.map { Character.getNumericValue(it) }?.joinToString("")?.toInt() ?: 0
        return Shown(said.filter { f.sep in it && f.persianLong(day) !in it }, more)
    }

    /** The states of the approved drawing. */
    private fun states(lang: Lang, night: String) {
        val l = lang.name.lowercase() + night
        fun check(name: String, events: List<String>, occasions: Boolean, shown: Int, more: Int, day: String = TODAY) {
            val s = shot("today-events/$name-$l", lang, events, occasions, day = day)
            org.junit.Assert.assertEquals("$name-$l: ${s.events}", shown to more, s.events.size to s.more)
        }
        check("none", emptyList(), false, 0, 0)
        check("one", listOf(sara), false, 1, 0)
        check("two", listOf(sara, kian), false, 2, 0)
        check("three", listOf(sara), true, 3, 0)
        check("more", listOf(sara, kian), true, 2, 2)
        check("longer", listOf(sara, bozorg), true, 2, 2)
        check("three-longer", listOf(sara, bozorg, kian), false, 3, 0)
        check("long", listOf(long, kian), true, 2, 2)
        // Three lines in English cost one more event.
        if (lang == Lang.FA) check("longest", listOf(longest, kian), true, 2, 2) else check("longest", listOf(longest, kian), true, 1, 3)
        check("longdate", listOf(event(6, "تولد مامان", "Maman's birthday", 3, 2)), false, 1, 0, "2026-05-20")
    }
    @Test fun statesEn() = states(Lang.EN, "")
    @Test @Config(qualifiers = "+night") fun statesEnDark() = states(Lang.EN, "-dark")
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun statesFa() = states(Lang.FA, "")
    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun statesFaDark() = states(Lang.FA, "-dark")
    /** The app in Persian on a phone in English, and the other way round. */
    @Test fun statesFaOnAnEnglishPhone() = states(Lang.FA, "-english-phone")
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun statesEnOnAPersianPhone() = states(Lang.EN, "-persian-phone")

    /** At every size from 2×2 up and every text size: nothing is cut, and what is not shown is counted. */
    private fun sweep(lang: Lang) {
        val bad = mutableListOf<String>()
        val sets = mapOf("few" to (listOf(sara) to false), "many" to (listOf(sara, kian, reza) to true), "long" to (listOf(longest, long, kian) to true))
        for ((w, h) in listOf(140 to 140, 142 to 157, 155 to 185, 170 to 170, 178 to 178, 184 to 200, 200 to 230, 160 to 320, 300 to 180, 360 to 170, 360 to 380)) for (scale in listOf(1f, 1.3f, 2f)) for ((set, what) in sets) for (less in listOf(0, 16)) {
            val name = "${lang.name.lowercase()}-${w}x$h-${(scale * 100).toInt()}-$set" + if (less > 0) "-margin" else ""
            runCatching {
                val s = shot("today-events-sweep/$name", lang, what.first, what.second, DpSize(w.dp, h.dp), shown = DpSize((w - less).dp, (h - less).dp), scale = scale)
                val all = org.gahshomar.shared.Store.get(ApplicationProvider.getApplicationContext()).book.let { b -> with(b) { comingUp(TODAY, what.second).size } }
                val tooLong = set == "long" && minOf(w, h) < 178 // its name needs all the room there is
                if (s.events.isEmpty() && !tooLong) bad += "$name shows no event"
                if (s.more != all - s.events.size && !tooLong) bad += "$name shows ${s.events.size} of $all events and says ${s.more} more"
            }.onFailure { bad += it.message!! }
        }
        org.junit.Assert.assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }
    @Test @Config(qualifiers = "w480dp-h800dp-xhdpi") fun everySizeEn() = sweep(Lang.EN)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun everySizeFa() = sweep(Lang.FA)
}

/** The Coming up widget: three events, each with its date and the days left (rule android-coming-up-widget). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class ComingUpWidgetRows {
    private fun rows(name: String, lang: Lang, w: Int, h: Int, scale: Float = 1f, less: Int = 0, day: String = TODAY): List<String> {
        org.robolectric.RuntimeEnvironment.setFontScale(scale)
        renderWidget("build/screenshots/coming-up/$name.png", lang, ComingUpWidget(), DpSize(w.dp, h.dp), day = day, shown = DpSize((w - less).dp, (h - less).dp))
        val clipped = views.filter { v -> v.width > 0 && v.height > 0 && android.graphics.Rect().let { r -> !v.getLocalVisibleRect(r) || r.width() < v.width || r.height() < v.height } }
        org.junit.Assert.assertTrue("Clipped in $name: " + clipped.map { "${it.javaClass.simpleName} ${it.width}x${it.height}" }, clipped.isEmpty())
        // A row's text given less room than it was drawn for is shrunk (the large date is made to scale).
        val small = views.filterIsInstance<android.widget.ImageView>().filter { v -> v.height < h * v.resources.displayMetrics.density / 2 && (v.drawable as? android.graphics.drawable.BitmapDrawable)?.bitmap?.let { it.width > v.width + 2 || it.height > v.height + 2 } == true }
        org.junit.Assert.assertTrue("Shrunk in $name: ${small.size}", small.isEmpty())
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        val store = org.gahshomar.shared.Store.get(ApplicationProvider.getApplicationContext())
        val said = views.mapNotNull { it.contentDescription?.toString() }
        // The next events, in their order, each with its name, its date and the days left.
        val all = store.book.comingUp(day, true)
        val shown = said.filter { s -> all.any { s.startsWith(f.itemTitle(it, store.book)) } }
        all.take(shown.size).zip(shown).forEach { (i, s) ->
            val left = listOf(f.countdownShort(day, i.date), f.countdown(day, i.date, true))
            org.junit.Assert.assertTrue("$name: $s", s.startsWith(f.itemTitle(i, store.book)) && f.dm(i.date, org.gahshomar.core.CalendarKind.PERSIAN) in s && left.any(s::endsWith))
        }
        return shown
    }

    private fun three(lang: Lang, suffix: String = "") {
        val l = lang.name.lowercase() + suffix
        for ((w, h) in listOf(320 to 170, 360 to 170, 360 to 178, 373 to 184, 420 to 200, 360 to 250)) for (less in listOf(0, 16))
            rows("$l-${w}x$h" + if (less > 0) "-margin" else "", lang, w, h, less = less).let { org.junit.Assert.assertTrue("$l $w x $h: $it", it.size >= 3) }
        rows("$l-tall", lang, 384, 576).let { org.junit.Assert.assertTrue("$l tall: $it", it.size >= 3) }
        for (scale in listOf(1.3f, 2f)) for ((w, h) in listOf(250 to 110, 320 to 170, 360 to 250, 300 to 420))
            rows("$l-${w}x$h-${(scale * 100).toInt()}", lang, w, h, scale).let { org.junit.Assert.assertTrue("$l $w x $h at $scale: $it", it.isNotEmpty()) }
        rows("$l-longdate", lang, 360, 178, day = LONG_DATE)
    }
    @Test @Config(qualifiers = "w480dp-h800dp-xhdpi") fun threeEn() = three(Lang.EN)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun threeFa() = three(Lang.FA)
    @Test @Config(qualifiers = "w480dp-h800dp-night-xhdpi") fun threeFaOnAnEnglishPhone() = three(Lang.FA, "-english-phone")
}

/**
 * "Coming up" on a Flip's outer screen (rule android-cover-screen-widget): at about 361 x 399 dp the
 * date over as many events as fit whole, at about half that height the 4 x 2 layout; no Gregorian
 * date, no "…", and every tap opens the app on the phone's main screen.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w480dp-h800dp-xhdpi")
class CoverWidgetTest {
    /** The test events and the long name, two days from [TODAY]. */
    private val events = SAMPLES.dropLast(1) +
        """,{"id":"long","title":"$LONG_TITLE_FA","titleEn":"$LONG_TITLE_EN","cal":"persian","m":9,"d":29,"y":1355,"alarm":1,"note":"","sample":true}]"""

    private fun pending(v: View) = v.getTag(android.content.res.Resources.getSystem().getIdentifier("pending_intent_tag", "id", "android")) as? android.app.PendingIntent

    /** The display each tap of the last widget asks for (null: none), by the action it starts. */
    private fun taps(): List<Pair<String, Int?>> = views.mapNotNull(::pending).map { p ->
        val shadow = org.robolectric.Shadows.shadowOf(p)
        org.junit.Assert.assertEquals(MainActivity::class.java.name, shadow.savedIntent.component?.className)
        shadow.savedIntent.action!! to shadow.options?.takeIf { it.containsKey("android.activity.launchDisplayId") }?.getInt("android.activity.launchDisplayId")
    }

    /** Renders the widget; the events it shows, after checking every rule of the cover screen. */
    private fun cover(name: String, lang: Lang, w: Int, h: Int, scale: Float = 1f, less: Int = 0): List<String> {
        org.robolectric.RuntimeEnvironment.setFontScale(scale)
        val texts = renderWidget("build/screenshots/cover/$name.png", lang, CoverWidget(), DpSize(w.dp, h.dp), events, shown = DpSize((w - less).dp, (h - less).dp))
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        val store = org.gahshomar.shared.Store.get(ApplicationProvider.getApplicationContext())
        val said = views.mapNotNull { it.contentDescription?.toString() }
        val all = texts + said
        // Nothing is cut: no half row, no shrunk text, no "…".
        val clipped = views.filter { v -> v.width > 0 && v.height > 0 && android.graphics.Rect().let { r -> !v.getLocalVisibleRect(r) || r.width() < v.width || r.height() < v.height } }
        org.junit.Assert.assertTrue("Clipped in $name: " + clipped.map { "${it.javaClass.simpleName} ${it.width}x${it.height}" }, clipped.isEmpty())
        val density = views.first().resources.displayMetrics.density
        val small = views.filterIsInstance<android.widget.ImageView>().filter { v -> v.height < h * density / 2 && (v.drawable as? android.graphics.drawable.BitmapDrawable)?.bitmap?.let { it.width > v.width + 2 || it.height > v.height + 2 } == true }
        org.junit.Assert.assertTrue("Shrunk in $name: ${small.size}", small.isEmpty())
        org.junit.Assert.assertTrue("\"…\" in $name: $all", all.none { '…' in it })
        val cut = views.filterIsInstance<android.widget.TextView>().filter { t -> t.layout?.let { l -> org.gahshomar.shared.breaksWord(l) || (0 until l.lineCount).any { l.getEllipsisCount(it) > 0 } || l.height > t.height + 1 } ?: false }
        org.junit.Assert.assertTrue("Cut in $name: " + cut.map { it.text }, cut.isEmpty())
        // The Persian date, and no Gregorian one: no month's name and no year of that calendar, in either language.
        org.junit.Assert.assertTrue("$name says $said", said.any { f.wday(TODAY) + " " + f.persianLong(TODAY) in it })
        val gregorian = listOf(Lang.FA, Lang.EN).flatMap { l -> org.gahshomar.shared.Fmt(l, org.gahshomar.core.MonthNames.IRANIAN).let { g -> (1..12).map { g.monthName(org.gahshomar.core.CalendarKind.GREGORIAN, it) } + g.num(2026) + g.num(2027) } } + listOf("2026", "2027")
        org.junit.Assert.assertTrue("A Gregorian date in $name: $all", all.none { s -> gregorian.any { it in s } })
        if (lang == Lang.FA) org.junit.Assert.assertTrue("Latin digits or \"·\" in $name: $all", all.none { s -> s.any { it in '0'..'9' } || '·' in s })
        // "+" for a new yearly event.
        org.junit.Assert.assertTrue("$name has no \"+\": $said", f.t.editorNew in said)
        // The next events in their order, each with its whole name, its Persian date and the days left.
        val up = store.book.comingUp(TODAY, true)
        val shown = said.filter { s -> up.any { s.startsWith(f.itemTitle(it, store.book)) } }
        up.take(shown.size).zip(shown).forEach { (i, s) ->
            val left = listOf(f.countdownShort(TODAY, i.date), f.countdown(TODAY, i.date, true))
            org.junit.Assert.assertTrue("$name: $s", s.startsWith(f.itemTitle(i, store.book)) && f.dm(i.date, org.gahshomar.core.CalendarKind.PERSIAN) in s && left.any(s::endsWith))
        }
        // Every tap opens the app on the main screen (display 0): "+", each event, and the widget itself.
        val taps = taps()
        org.junit.Assert.assertTrue("$name: $taps", taps.isNotEmpty() && taps.all { it.second == android.view.Display.DEFAULT_DISPLAY })
        org.junit.Assert.assertEquals("$name: $taps", 1, taps.count { it.first == MainActivity.ACTION_NEW_EVENT })
        org.junit.Assert.assertEquals("$name: $taps", shown.size, taps.count { it.first == MainActivity.ACTION_DAY })
        org.junit.Assert.assertEquals("$name: $taps", 1, taps.count { it.first == MainActivity.ACTION_TODAY })
        return shown
    }

    private fun layouts(lang: Lang, suffix: String = "") {
        val l = lang.name.lowercase() + suffix
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        val long = if (lang == Lang.FA) LONG_TITLE_FA else LONG_TITLE_EN
        fun heading() = views.filterIsInstance<android.widget.TextView>().any { it.text.toString() == f.t.widgetComingUp }
        // The outer screen of a Flip, and what a launcher that counts its own margin gives of it.
        for (less in listOf(0, 16)) {
            val full = cover("$l-361x399" + if (less > 0) "-margin" else "", lang, 361, 399, less = less)
            org.junit.Assert.assertTrue("$l 361 x 399: $full", full.size >= 4 && full.any { it.startsWith(long) })
            org.junit.Assert.assertFalse("$l 361 x 399 has the date over the list, without the heading", heading())
        }
        // As many events as fit whole: a little lower fewer or as many, a little higher more or as many, and more in the end.
        val counts = listOf(339, 370, 399, 430, 460).map { h -> cover("$l-${if (h == 339) 352 else 361}x$h", lang, if (h == 339) 352 else 361, h).size }
        org.junit.Assert.assertEquals("$l: $counts", counts.sorted(), counts)
        org.junit.Assert.assertTrue("$l: $counts", counts.first() >= 1 && counts.last() > counts.first())
        // Half as high: the 4 x 2 Coming up widget, with its heading and the date beside the list.
        for ((w, h) in listOf(361 to 200, 361 to 180, 352 to 170)) {
            val half = cover("$l-${w}x$h", lang, w, h)
            org.junit.Assert.assertTrue("$l $w x $h: $half", half.isNotEmpty() && heading())
            val same = rowsOfTheHomeWidget(lang, w, h)
            org.junit.Assert.assertEquals("$l $w x $h is the home screen's widget", same, half)
        }
        // At the largest text sizes, too.
        for (scale in listOf(1.3f, 2f)) for (h in listOf(399, 200)) cover("$l-361x$h-${(scale * 100).toInt()}", lang, 361, h, scale).let { org.junit.Assert.assertTrue("$l 361 x $h at $scale: $it", it.isNotEmpty()) }
    }

    /** What the home screen's Coming up widget shows at this size; its taps name no display. */
    private fun rowsOfTheHomeWidget(lang: Lang, w: Int, h: Int): List<String> {
        renderWidget("build/screenshots/cover/home-${lang.name.lowercase()}-${w}x$h-compared.png", lang, ComingUpWidget(), DpSize(w.dp, h.dp), events)
        val taps = taps()
        org.junit.Assert.assertTrue("The home screen's widget: $taps", taps.isNotEmpty() && taps.all { it.second == null })
        val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
        val store = org.gahshomar.shared.Store.get(ApplicationProvider.getApplicationContext())
        val up = store.book.comingUp(TODAY, true)
        return views.mapNotNull { it.contentDescription?.toString() }.filter { s -> up.any { s.startsWith(f.itemTitle(it, store.book)) } }
    }

    @Test fun layoutsEn() = layouts(Lang.EN)
    @Test @Config(qualifiers = "w480dp-h800dp-night-xhdpi") fun layoutsEnDark() = layouts(Lang.EN, "-dark")
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun layoutsFa() = layouts(Lang.FA)
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-night-xhdpi") fun layoutsFaDark() = layouts(Lang.FA, "-dark")
    /** The app in Persian on a phone in English, and the other way round: mirrored all the same. */
    @Test fun layoutsFaOnAnEnglishPhone() = layouts(Lang.FA, "-english-phone")
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun layoutsEnOnAPersianPhone() = layouts(Lang.EN, "-persian-phone")

    /**
     * The manifest offers the widget to the outer screen as Samsung's guide says (a second meta-data
     * entry, display "sub_screen", for the lock screen, at least 352 x 339 dp), and the home screen's
     * widget keeps its own minimum and is the only one a home screen lists.
     */
    @Test fun offeredToTheCoverScreenOnly() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        val pm = ctx.packageManager
        val ns = "http://schemas.android.com/apk/res/android"
        fun info(c: Class<*>) = pm.getReceiverInfo(android.content.ComponentName(ctx, c), android.content.pm.PackageManager.GET_META_DATA)
        /** The attributes of the first tag of the receiver's XML named [key]. */
        fun tag(c: Class<*>, key: String, read: (android.content.res.XmlResourceParser) -> Unit): String {
            val x = info(c).loadXmlMetaData(pm, key) ?: error("${c.simpleName} has no $key")
            while (x.next() != org.xmlpull.v1.XmlPullParser.START_TAG) Unit
            read(x)
            return x.name
        }
        class Provider(val width: Float, val height: Float, val category: Int)
        fun provider(c: Class<*>): Provider {
            var p: Provider? = null
            val name = tag(c, "android.appwidget.provider") { x ->
                fun dp(a: String) = x.getAttributeValue(ns, a).takeWhile { it.isDigit() || it == '.' }.toFloat()
                p = Provider(dp("minWidth"), dp("minHeight"), x.getAttributeIntValue(ns, "widgetCategory", 1))
            }
            org.junit.Assert.assertEquals("appwidget-provider", name)
            return p!!
        }
        val cover = provider(org.gahshomar.app.glance.CoverWidgetReceiver::class.java)
        org.junit.Assert.assertEquals("352 x 339 dp, lock screen only", listOf(352f, 339f, 2f), listOf(cover.width, cover.height, cover.category.toFloat()))
        var display: String? = null
        org.junit.Assert.assertEquals("samsung-appwidget-provider", tag(org.gahshomar.app.glance.CoverWidgetReceiver::class.java, "com.samsung.android.appwidget.provider") { display = it.getAttributeValue(null, "display") })
        org.junit.Assert.assertEquals("sub_screen", display)
        val home = provider(org.gahshomar.app.glance.ComingUpWidgetReceiver::class.java)
        org.junit.Assert.assertEquals("The home screen's minimum is unchanged", listOf(250f, 110f), listOf(home.width, home.height))
        org.junit.Assert.assertTrue("and it is a home-screen widget", home.category and 1 != 0)
        org.junit.Assert.assertFalse("which has no entry for the outer screen", info(org.gahshomar.app.glance.ComingUpWidgetReceiver::class.java).metaData.containsKey("com.samsung.android.appwidget.provider"))
    }
}

/**
 * Without any event: the date, "+" and one sentence, in the cover widget and in the home screen's
 * Coming up. The sentence's full stop is at its end, left in Persian and right in English, on a
 * phone of the app's language and of the other (where the phone once put it before the first word).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w480dp-h800dp-xhdpi")
class NothingComingUpTest {
    private fun nothing(night: String = "") {
        org.robolectric.RuntimeEnvironment.setFontScale(1f)
        val phoneRtl = AppLanguage.phoneRtl(ApplicationProvider.getApplicationContext())
        for (lang in listOf(Lang.EN, Lang.FA)) {
            val f = org.gahshomar.shared.Fmt(lang, org.gahshomar.core.MonthNames.IRANIAN)
            val l = lang.name.lowercase() + (if (f.rtl == phoneRtl) "" else if (phoneRtl) "-persian-phone" else "-english-phone") + night
            for ((name, w, size) in listOf(Triple("cover/$l-none", CoverWidget(), DpSize(361.dp, 399.dp)), Triple("coming-up/$l-none", ComingUpWidget(), DpSize(360.dp, 170.dp)))) {
                renderWidget("build/screenshots/$name.png", lang, w, size, "[]", occasions = false)
                val said = views.mapNotNull { it.contentDescription?.toString() }
                org.junit.Assert.assertTrue("$name says $said", said.any { f.wday(TODAY) + " " + f.persianLong(TODAY) in it } && f.t.editorNew in said)
                val sentence = f.t.nothingComingUp
                val line = views.filterIsInstance<android.widget.TextView>().single { sentence in it.text.toString() }
                val text = line.text.toString()
                val layout = line.layout
                org.junit.Assert.assertTrue("$name: the sentence is not whole on one line", layout.lineCount == 1 && layout.getEllipsisCount(0) == 0 && layout.getLineWidth(0) <= line.width)
                // Where the full stop and the words before it are drawn.
                fun drawn(from: Int, to: Int) = android.graphics.RectF().also { r -> android.graphics.Path().also { layout.getSelectionPath(from, to, it) }.computeBounds(r, true) }
                val stop = text.indexOf(sentence) + sentence.length - 1
                org.junit.Assert.assertTrue("$name: \"$sentence\" should end in a full stop", text[stop] == '.')
                val dot = drawn(stop, stop + 1)
                val words = drawn(text.indexOf(sentence), stop)
                org.junit.Assert.assertTrue("$name: nothing drawn, $dot $words", dot.width() > 0 && words.width() > dot.width())
                if (f.rtl) org.junit.Assert.assertTrue("$name: the full stop is not at the left end of the Persian sentence: stop $dot, words $words", dot.right <= words.left + 1)
                else org.junit.Assert.assertTrue("$name: the full stop is not at the right end of the English sentence: stop $dot, words $words", dot.left >= words.right - 1)
                // The marks that keep it so, only where the phone reads the other way.
                org.junit.Assert.assertEquals(name, if (f.rtl == phoneRtl) sentence else (if (f.rtl) "\u2067" else "\u2066") + sentence + "\u2069", text)
            }
        }
    }
    @Test fun onAnEnglishPhone() = nothing()
    @Test @Config(qualifiers = "w480dp-h800dp-night-xhdpi") fun onAnEnglishPhoneDark() = nothing("-dark")
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-xhdpi") fun onAPersianPhone() = nothing()
    @Test @Config(qualifiers = "fa-rIR-ldrtl-w480dp-h800dp-night-xhdpi") fun onAPersianPhoneDark() = nothing("-dark")
}

/** The Today widget one row high and three cells wide: day, month, and under it weekday and year. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class TodayWidgetRow {
    private fun row(lang: Lang, suffix: String = "") {
        for (day in listOf(TODAY, LONG_DATE, "2026-12-25")) for ((w, h) in listOf(250 to 64, 276 to 57, 276 to 110, 370 to 90, 160 to 60)) {
            renderWidget("build/screenshots/today-row/${lang.name.lowercase()}$suffix-$day-${w}x$h.png", lang, TodayWidget(), DpSize(w.dp, h.dp), day = day)
            org.junit.Assert.assertEquals(2, views.count { (it as? android.widget.ImageView)?.drawable is android.graphics.drawable.BitmapDrawable })
        }
    }
    @Test fun rowEn() = row(Lang.EN)
    @Test @Config(qualifiers = "+night") fun rowEnDark() = row(Lang.EN, "-dark")
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun rowFaLight() = row(Lang.FA, "-light")
    @Test @Config(qualifiers = "+fa-rIR-ldrtl-night") fun rowFa() = row(Lang.FA)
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

    /** Whichever day is tapped, the month and Today keep their shape: Android's button is higher than ours. */
    private fun sameButtons(lang: Lang) {
        val key = { k: String -> androidx.datastore.preferences.core.stringPreferencesKey(k) }
        val events = """[{"id":"x1","title":"Wedding anniversary of Bahram and Mahtab in Shiraz","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""},{"id":"x2","title":"Trip","cal":"persian","m":10,"d":20,"y":null,"alarm":1,"note":""}]"""
        val used = mutableSetOf<Boolean>()
        for (h in 280..600 step 10) {
            val ready = listOf("2026-12-18", "2026-12-20", "2027-01-10", "2027-05-19").associateWith { sel ->
                renderWidget("build/screenshots/same-buttons.png", lang, MonthWidget(), DpSize(360.dp, h.dp), events, androidx.datastore.preferences.core.preferencesOf(key("sel") to sel, key("on") to TODAY))
                val title = views.filterIsInstance<android.widget.TextView>().first { "▾" in it.text }
                val button = generateSequence<android.view.View>(title) { it.parent as? android.view.View }.first { it.hasOnClickListeners() }
                button.height / button.resources.displayMetrics.density > 37
            }
            org.junit.Assert.assertEquals("$h: $ready", 1, ready.values.toSet().size)
            used += ready.values
        }
        org.junit.Assert.assertEquals("Both kinds are seen", setOf(true, false), used)
    }
    @Test fun sameButtonsEn() = sameButtons(Lang.EN)
    @Test @Config(qualifiers = "+fa-rIR-ldrtl") fun sameButtonsFa() = sameButtons(Lang.FA)

    /** A tapped day shows in both calendars, whichever month is open. */
    @Test fun tappedDay() {
        val key = { k: String -> androidx.datastore.preferences.core.stringPreferencesKey(k) }
        for (cal in org.gahshomar.core.CalendarKind.entries) {
            val t = renderWidget(
                "build/screenshots/widget-month-tapped-${cal.name.lowercase()}-en.png", Lang.EN, MonthWidget(), DpSize(360.dp, 380.dp),
                state = androidx.datastore.preferences.core.preferencesOf(key("cal") to cal.name, key("sel") to "2026-12-21", key("on") to TODAY),
            )
            org.junit.Assert.assertTrue(t.toString(), "Monday 30 Azar 1405" in t && "December 21, 2026" in t && "December 18, 2026" !in t)
        }
    }
}

/** Sources of the widget picker's pictures: scripts/widget-previews.py turns them into res/drawable*-nodpi/widget_*_preview.png. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class WidgetPreviews {
    private fun all(lang: Lang) {
        val l = lang.name.lowercase()
        renderWidget("build/screenshots/preview-today-$l.png", lang, TodayWidget(), DpSize(178.dp, 178.dp))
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

/** The screen of the last rendered widget, closed before the next: a sweep draws hundreds. */
private var screen: org.robolectric.android.controller.ActivityController<android.app.Activity>? = null

/** Every view of the last rendered widget. */
private var views: List<android.view.View> = emptyList()

private fun all(v: android.view.View): List<android.view.View> =
    listOf(v) + if (v is android.view.ViewGroup) (0 until v.childCount).flatMap { all(v.getChildAt(it)) } else emptyList()

private fun texts(v: android.view.View): List<String> =
    if (v is android.view.ViewGroup) (0 until v.childCount).flatMap { texts(v.getChildAt(it)) }
    else listOfNotNull((v as? android.widget.TextView)?.text?.toString() ?: v.contentDescription?.toString())

/** Renders a widget from its real RemoteViews on a wallpaper-like frame into [path]; returns its texts. */
@OptIn(ExperimentalGlanceRemoteViewsApi::class)
/** Draws [w] made for [size], in a view of size [shown]: what a launcher says and what it gives can differ. */
fun renderWidget(path: String, lang: Lang, w: GlanceAppWidget, size: DpSize, events: String = SAMPLES, state: androidx.datastore.preferences.core.Preferences? = null, day: String = TODAY, shown: DpSize = size, occasions: Boolean = true, app: (Context) -> Context = { it }, rtlLauncher: Boolean = true): List<String> {
    clock = { day }
    testState(lang, events, occasions = occasions)
    val ctx = app(ApplicationProvider.getApplicationContext<Context>())
    val rv = runBlocking { w.compose(ctx, size = size, state = state) }
    runCatching { screen?.pause()?.stop()?.destroy() }
    // The launcher's own manifest decides whether Android knows right-to-left in its views; here the launcher is the app, which does.
    val rtl = android.content.pm.ApplicationInfo.FLAG_SUPPORTS_RTL
    val info = ApplicationProvider.getApplicationContext<Context>().applicationInfo
    val flags = info.flags
    if (!rtlLauncher) info.flags = flags and rtl.inv()
    val activity = Robolectric.buildActivity(android.app.Activity::class.java).setup().also { screen = it }.get()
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
    info.flags = flags
    views = all(frame)
    // A drawn text that reaches its picture's edge is cut there.
    for (b in views.filterIsInstance<android.widget.ImageView>().mapNotNull { (it.drawable as? android.graphics.drawable.BitmapDrawable)?.bitmap }) {
        fun inked(x: Int, y: Int) = android.graphics.Color.alpha(b.getPixel(x, y)) > 0
        val edges = listOf(
            "top" to (0 until b.width).any { inked(it, 0) }, "bottom" to (0 until b.width).any { inked(it, b.height - 1) },
            "left" to (0 until b.height).any { inked(0, it) }, "right" to (0 until b.height).any { inked(b.width - 1, it) },
        ).filter { it.second }.map { it.first }
        org.junit.Assert.assertTrue("Drawn text cut in $path at the $edges, ${b.width}x${b.height}", edges.isEmpty())
    }
    return texts(frame)
}
