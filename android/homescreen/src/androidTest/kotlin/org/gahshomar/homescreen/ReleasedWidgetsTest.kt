package org.gahshomar.homescreen

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.Activity
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import android.icu.util.Calendar
import android.icu.util.ULocale
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import android.util.SizeF
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.RemoteViews
import android.widget.TextView
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.regex.Pattern

/**
 * The widgets and the Quick Settings tile of the app installed on the device, whichever build that is: nothing here
 * reaches into the app, so the released APK is tested as it is. A widget that keeps showing its
 * loading spinner fails (it did in 6.0.0-dev.190, where only the released build was broken).
 */
@RunWith(AndroidJUnit4::class)
class ReleasedWidgetsTest {
    private class Spot(val key: String, val receiver: String, val width: Int, val height: Int)

    private val spots = listOf(
        Spot("today-icon", "TodayWidgetReceiver", 80, 80),
        Spot("today", "TodayWidgetReceiver", 170, 170),
        Spot("coming", "ComingUpWidgetReceiver", 340, 170),
        Spot("month", "MonthWidgetReceiver", 340, 380),
    )

    private val ins = InstrumentationRegistry.getInstrumentation()
    private val device = UiDevice.getInstance(ins)
    private val ctx: Context = ins.targetContext
    private val manager = AppWidgetManager.getInstance(ctx)
    private val kept = ctx.getSharedPreferences("spots", Context.MODE_PRIVATE)
    private val views = mutableMapOf<String, AppWidgetHostView>()

    /** Each time a widget that showed today's date stopped showing it: to whoever looks at it, it flickers. */
    private val lost = mutableListOf<String>()

    /** This Persian year as the app writes it: every widget says it, on screen or to a screen reader. */
    private val year = Calendar.getInstance(ULocale("en@calendar=persian")).get(Calendar.YEAR).toString()
    private val yearFa = year.map { '۰' + (it - '0') }.joinToString("")

    private fun <T> main(block: () -> T): T {
        var out: Result<T>? = null
        ins.runOnMainSync { out = runCatching(block) }
        return out!!.getOrThrow()
    }

    private fun tree(v: View): List<View> = listOf(v) + if (v is ViewGroup) (0 until v.childCount).flatMap { tree(v.getChildAt(it)) } else emptyList()
    private fun said(v: View) = tree(v).flatMap { listOfNotNull((it as? TextView)?.text?.toString(), it.contentDescription?.toString()) }
    private fun loading(v: View) = tree(v).any { it is ProgressBar }
    private fun loaded(v: View) = !loading(v) && said(v).any { year in it || yearFa in it }
    private fun shown(v: View) = if (loading(v)) "still loading" else "shows ${said(v)}"

    /** A widget as a launcher holds it, which notes when Android or the app takes today's date away again. */
    private inner class Watched(context: Context) : AppWidgetHostView(context) {
        override fun updateAppWidget(remoteViews: RemoteViews?) {
            val before = loaded(this)
            super.updateAppWidget(remoteViews)
            if (before && !loaded(this)) {
                val key = views.entries.firstOrNull { it.value === this }?.key ?: "widget $appWidgetId"
                val how = if (remoteViews == null) "Android put its first layout back" else "the app sent it"
                Log.i(TAG, "$key: showed today's date, now ${shown(this)} ($how)")
                lost += "$key: showed today's date, then was ${if (loading(this)) "loading again" else shown(this)} ($how)"
            }
        }
    }

    /** Texts and pictures that are not whole on the screen, or end in "…". */
    private fun cut(v: View) = tree(v).filter { it is TextView || it is ImageView }.filter { t ->
        val r = Rect()
        t.width > 0 && t.height > 0 && (!t.getLocalVisibleRect(r) || r.height() < t.height || r.width() < t.width) ||
            t is TextView && t.layout?.let { l -> l.height > t.height + 1 || (0 until l.lineCount).any { l.getEllipsisCount(it) > 0 } } == true
    }.map { (it as? TextView)?.text ?: it.javaClass.simpleName }

    private fun waitFor(ms: Long, done: () -> Boolean): Boolean {
        val until = System.currentTimeMillis() + ms
        while (System.currentTimeMillis() < until) {
            if (main(done)) return true
            Thread.sleep(500)
        }
        return main(done)
    }

    /** Texts with a line that does not begin at the right, where Persian begins (the ones in the middle aside). */
    private fun notAtTheRight(v: View) = tree(v).filterIsInstance<TextView>().filter { t ->
        val l = t.layout
        l != null && t.gravity and Gravity.HORIZONTAL_GRAVITY_MASK != Gravity.CENTER_HORIZONTAL && (0 until l.lineCount).any { l.width - l.getLineRight(it) > 2 }
    }.map { it.text.toString() }

    /**
     * Opens the Home Screen with every widget on it: the ones already there, or new ones. Without [rtl] it is a
     * launcher whose manifest does not say supportsRtl: Android then lays out from left to right, and
     * reads "start" and "end" of a text from its letters.
     */
    private fun home(spots: List<Spot> = this.spots, rtl: Boolean = true, then: () -> Unit) {
        device.executeShellCommand("appwidget grantbind --package ${ctx.packageName} --user 0")
        val host = main {
            object : AppWidgetHost(ctx, 1) {
                override fun onCreateView(context: Context, appWidgetId: Int, appWidget: AppWidgetProviderInfo?): AppWidgetHostView = Watched(context)
            }
        }
        ActivityScenario.launch(Activity::class.java).use { scenario ->
            scenario.onActivity { a ->
                val flag = ApplicationInfo.FLAG_SUPPORTS_RTL
                a.applicationInfo.flags = if (rtl) a.applicationInfo.flags or flag else a.applicationInfo.flags and flag.inv()
                val density = a.resources.displayMetrics.density
                val column = LinearLayout(a).apply { orientation = LinearLayout.VERTICAL; setPadding(24, 150, 24, 0); setBackgroundColor(0xFF7C8DA6.toInt()) }
                a.setContentView(column)
                host.startListening()
                for (s in spots) {
                    val provider = ComponentName(APP, "org.gahshomar.app.glance." + s.receiver)
                    val old = kept.getInt(s.key, 0).takeIf { it != 0 && manager.getAppWidgetInfo(it) != null }
                    val id = old ?: host.allocateAppWidgetId().also {
                        // The worst a launcher does (the Pixel's on Android 17): Android's own margin counted in the size.
                        val options = Bundle().apply {
                            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, s.width)
                            putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, s.width)
                            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, s.height)
                            putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, s.height)
                            if (Build.VERSION.SDK_INT >= 31) putParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES, arrayListOf(SizeF(s.width.toFloat(), s.height.toFloat())))
                        }
                        assertTrue("Could not put ${s.key} on the Home Screen", manager.bindAppWidgetIdIfAllowed(it, provider, options))
                        kept.edit().putInt(s.key, it).commit()
                    }
                    Log.i(TAG, "${s.key}: widget $id, ${if (old == null) "new" else "there before"}")
                    val view = host.createView(a, id, manager.getAppWidgetInfo(id))
                    views[s.key] = view
                    column.addView(view, LinearLayout.LayoutParams((s.width * density).toInt(), (s.height * density).toInt()).apply { bottomMargin = 24 })
                }
            }
            try {
                then()
            } finally {
                Thread.sleep(1500) // the last change is drawn
                device.executeShellCommand("screencap -p /sdcard/widgets.png")
                main { host.stopListening() }
            }
        }
    }

    /** Puts them there and says how they look after a while, for the build that is updated next. */
    @Test fun put() = home {
        waitFor(40_000) { views.values.all(::loaded) }
        views.forEach { (k, v) -> Log.i(TAG, "$k: " + main { if (loaded(v)) "loaded" else if (loading(v)) "STILL LOADING" else "shows ${said(v)}" }) }
    }

    /**
     * Every widget on the screen shows today's date within [ms], and then keeps showing it: one that
     * goes back to its spinner, even for a moment, fails (a new installation's first widgets did,
     * a second after they were put there). Seen as it happens, not at the moments this test looks.
     */
    private fun loadedForGood(ms: Long, ready: () -> Boolean = { true }) {
        waitFor(ms) { views.values.all(::loaded) && ready() }
        Thread.sleep(STEADY) // and laid out and drawn
        val bad = main { views.filterValues { !loaded(it) }.map { (k, v) -> "$k: ${shown(v)}" } + lost }
        assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }

    /** Every widget shows today's date and keeps it, and the Month widget's buttons work. */
    @Test fun loadedAndWorking() = home {
        loadedForGood(90_000)
        val clipped = main { views.mapValues { cut(it.value) }.filterValues { it.isNotEmpty() } }
        assertTrue("Cut off: $clipped", clipped.isEmpty())
        val month = views.getValue("month")
        fun title() = said(month).filter { "▾" in it }
        val before = main { title() }
        assertTrue("No month title: " + main { said(month) }, before.isNotEmpty())
        main {
            val next: View = tree(month).first { it.contentDescription?.toString() in setOf("Next month", "ماه بعد") }
            generateSequence(next) { it.parent as? View }.first { it.hasOnClickListeners() }.performClick()
        }
        assertTrue("The next month button does nothing: $before", waitFor(30_000) { title().let { it.isNotEmpty() && it != before } })
    }

    /**
     * Coming up as a Galaxy Z Flip's outer screen holds it (361 x 399 dp; a screen of its own here, it is
     * that high): today's date, "+" and its list whole; not a spinner, and not "Can't load widget".
     */
    @Test fun cover() = cover("cover", setOf("New yearly event", "رویداد سالانهٔ تازه"))

    /** And one put there in Persian, once Android's App languages says so and the app was opened. */
    @Test fun coverInPersian() = cover("cover-fa", setOf("رویداد سالانهٔ تازه"))

    private fun cover(key: String, plus: Set<String>) = home(listOf(Spot(key, "CoverWidgetReceiver", 361, 399))) {
        val cover = views.getValue(key)
        loadedForGood(90_000) { said(cover).any { it in plus } }
        val shown = main { said(cover) }
        Log.i(TAG, "cover: shows $shown")
        assertTrue("No \"+\" for a new yearly event ($plus): $shown", shown.any { it in plus })
        val clipped = main { cut(cover) }
        assertTrue("Cut off: $clipped", clipped.isEmpty())
    }

    /**
     * The home screen's widgets in Persian on a phone in English: every text begins at the right (rule
     * android-coming-up-widget), in a launcher that supports right-to-left layouts and in one that does not.
     */
    @Test fun inPersian() {
        for (rtl in listOf(false, true)) home(rtl = rtl) {
            loadedForGood(90_000) { "پیش رو" in said(views.getValue("coming")) }
            val coming = main { said(views.getValue("coming")) }
            assertTrue("Coming up is not in Persian: $coming", "پیش رو" in coming)
            val astray = main { views.mapValues { notAtTheRight(it.value) }.filterValues { it.isNotEmpty() } }
            assertTrue("Not at the right, in a launcher ${if (rtl) "with" else "without"} right-to-left: $astray", astray.isEmpty())
        }
    }

    @Test fun tile() {
        device.executeShellCommand("cmd statusbar add-tile $APP/org.gahshomar.app.TodayTileService")
        Thread.sleep(2000)
        device.executeShellCommand("cmd statusbar expand-settings")
        val date = Pattern.compile(".*($year|$yearFa).*", Pattern.DOTALL)
        val found = device.wait(Until.hasObject(By.text(date)), 15_000) || device.wait(Until.hasObject(By.desc(date)), 5_000)
        val name = device.hasObject(By.text(Pattern.compile("Gahshomar|گاه‌شمار")))
        device.executeShellCommand("screencap -p /sdcard/tile.png")
        device.executeShellCommand("cmd statusbar collapse")
        assertTrue("The Quick Settings tile does not show today's Persian date", found)
        assertTrue("The Quick Settings tile says the app's name instead of the date", !name)
    }

    /**
     * For scripts/phone-midnight.py, which moves the clock: writes to the log, with the device's time,
     * what every widget says each time it says something else, and so for the app's window and the
     * opened Quick Settings. Goes on until the script stops this app.
     */
    @Test fun watchTheDay() = home(spots + Spot("cover", "CoverWidgetReceiver", 361, 399)) {
        val ui = ins.uiAutomation
        ui.serviceInfo = ui.serviceInfo.apply { flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS }
        val last = mutableMapOf<String, List<String>>()
        fun note(key: String, says: List<String>) {
            if (says.isNotEmpty() && last.put(key, says) != says) Log.i("NewDay", "$key\t${System.currentTimeMillis()}\t${says.joinToString(" | ") { it.replace('\n', ' ') }}")
        }
        val until = SystemClock.elapsedRealtime() + 60 * 60_000
        while (SystemClock.elapsedRealtime() < until) {
            main { views.mapValues { (_, v) -> if (loading(v)) listOf("loading") else said(v) } }.forEach(::note)
            if (Build.VERSION.SDK_INT >= 34) ui.clearCache()
            val windows = ui.windows.mapNotNull { it.root }.groupBy({ it.packageName?.toString() }, ::nodes).mapValues { it.value.flatten() }
            // The app's texts, and the day of the month that says it is today (its name is on a node under it).
            note("app", windows[APP].orEmpty().mapNotNull { n ->
                if (Build.VERSION.SDK_INT >= 30 && n.stateDescription?.toString() == "Today") "TODAY: " + nodes(n).firstNotNullOfOrNull { it.contentDescription } else n.text?.toString()
            })
            note("tile", windows["com.android.systemui"].orEmpty().mapNotNull { it.contentDescription?.toString() }.filter { Regex("\\w+ \\d+ \\w+ 1\\d{3}").matches(it) })
            Thread.sleep(250)
        }
    }

    private fun nodes(n: AccessibilityNodeInfo): List<AccessibilityNodeInfo> = listOf(n) + (0 until n.childCount).mapNotNull { n.getChild(it) }.flatMap(::nodes)

    private companion object {
        const val APP = "org.gahshomar.gahshomar"
        const val TAG = "HomeScreen"

        /** How long the widgets are watched after they showed today's date; the first ones of a new installation lost it within 3 s. */
        const val STEADY = 6_000L
    }
}
