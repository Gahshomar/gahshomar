package org.gahshomar.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.BySelector
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import org.gahshomar.app.glance.MonthWidgetReceiver
import org.gahshomar.app.glance.TodayWidgetReceiver
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.monthOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.defaultWeek
import org.gahshomar.shared.mainCalendar
import org.gahshomar.shared.today
import org.junit.Assert.assertNotNull
import org.junit.Test
import org.junit.runner.RunWith
import java.util.regex.Pattern

/**
 * The home screen widgets and the Quick Settings tile, driven like a person would, for the
 * review videos (`-e lang fa|en`). Widgets are pinned through the launcher's own dialog.
 */
@RunWith(AndroidJUnit4::class)
class WidgetFlowsTest {
    private val lang = if (InstrumentationRegistry.getArguments().getString("lang") == "en") Lang.EN else Lang.FA
    private val f = Fmt(lang, MonthNames.IRANIAN)
    private val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
    private val ctx = InstrumentationRegistry.getInstrumentation().targetContext

    private fun beat(ms: Long = 1500) = Thread.sleep(ms)

    /** Each step is written on the video as a caption (scripts/record-flows.sh). */
    private fun step(en: String, fa: String) = android.util.Log.i("GahshomarFlow", "step: " + if (lang == Lang.FA) fa else en)

    private fun click(text: String, ms: Long = 1800) = click(By.text(text), ms)
    private fun click(what: BySelector, ms: Long = 1800) {
        val o = device.wait(Until.findObject(what), 8_000)
        assertNotNull("No $what on screen", o)
        o.click()
        beat(ms)
    }

    private fun pin(receiver: Class<*>) {
        AppWidgetManager.getInstance(ctx).requestPinAppWidget(ComponentName(ctx, receiver), null, null)
        // On a fresh emulator the launcher's dialog shows only Cancel for ~10 s, until it has
        // drawn the widget preview: Add comes after.
        val addText = By.text(Pattern.compile("(?i)add( to home screen| automatically)?"))
        // A slow emulator can show "System UI isn't responding" over the sheet: wait it out.
        var add: androidx.test.uiautomator.UiObject2? = null
        val until = System.currentTimeMillis() + 45_000
        while (add == null && System.currentTimeMillis() < until) {
            device.findObject(By.text("Wait"))?.click()
            add = device.wait(Until.findObject(addText), 3_000)
        }
        assertNotNull("The launcher did not offer to add the widget", add)
        beat(1200)
        add!!.click()
        beat(2000)
    }

    @Test fun widgetsAndTile() {
        val store = Store.get(ctx)
        store.prefs = Prefs(lang, mainCalendar(lang), true, defaultWeek(lang), MonthNames.IRANIAN)
        store.tourSeen = true
        android.util.Log.i("GahshomarFlow", "start")
        ActivityScenario.launch(MainActivity::class.java)
        beat(2000)
        step("Add the month widget", "افزودن ابزارک ماه")
        pin(MonthWidgetReceiver::class.java)
        step("Add the Today widget", "افزودن ابزارک امروز")
        pin(TodayWidgetReceiver::class.java)
        device.pressHome()
        beat(3000)

        // The month widget: next month, the 12 months, pick one, Gregorian, back to Today.
        step("Month widget: next month x2", "ابزارک ماه: دو بار ماه بعد")
        repeat(2) { click(By.desc(f.t.nextMonth)) }
        val title = f.monthTitle(monthOf(CalendarKind.PERSIAN, today()))
        val head = device.wait(Until.findObject(By.textContains("▾")), 8_000)
        assertNotNull("No month title on the widget ($title)", head)
        step("Tap the title: the 12 months; pick Farvardin", "زدن روی عنوان: ۱۲ ماه؛ انتخاب فروردین")
        head.click()
        // A tap can be lost while the launcher redraws the widget after the arrows: tap again
        // until the 12 months show.
        val farvardin = f.monthName(CalendarKind.PERSIAN, 1)
        var tries = 0
        while (device.wait(Until.findObject(By.text(farvardin)), 4_000) == null && tries++ < 3) {
            device.wait(Until.findObject(By.textContains("▾")), 4_000)?.click()
        }
        beat(1500)
        click(farvardin)
        step("Switch to Gregorian and back, then Today", "رفتن به میلادی و بازگشت، سپس امروز")
        click(f.calName(CalendarKind.GREGORIAN), 2200)
        click(f.calName(CalendarKind.PERSIAN))
        click(f.t.today, 2500)
        step("Tap the 15th: both its dates show", "زدن روی روز ۱۵: هر دو تاریخ آن")
        click(f.num(15))
        val other = f.long(java.time.LocalDate.parse(monthOf(CalendarKind.PERSIAN, today()).firstDay).plusDays(14).toString(), CalendarKind.GREGORIAN)
        assertNotNull("No $other on the widget", device.wait(Until.findObject(By.textContains(other)), 8_000))
        click(f.t.today, 2500)

        // The Quick Settings tile: added, then seen in the opened shade.
        step("Quick Settings tile: today's Persian date", "کاشی تنظیمات سریع: تاریخ شمسی امروز")
        device.executeShellCommand("cmd statusbar add-tile " + ComponentName(ctx, TodayTileService::class.java).flattenToString())
        beat(1500)
        device.executeShellCommand("cmd statusbar expand-settings")
        beat(5000)
        device.executeShellCommand("cmd statusbar collapse")
        beat(1500)
    }
}
