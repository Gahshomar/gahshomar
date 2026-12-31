package org.gahshomar.app

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.UiDevice
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.clock
import org.gahshomar.shared.defaultWeek
import org.gahshomar.shared.mainCalendar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate

/**
 * The main things a person does, at a watchable pace, for the review videos: CI records the
 * screen while this runs (`-e lang fa|en`), once per window size. It also fails if a step's
 * control is missing.
 */
@RunWith(AndroidJUnit4::class)
class FlowsTest {
    @get:Rule val rule = createEmptyComposeRule()

    private val lang = if (InstrumentationRegistry.getArguments().getString("lang") == "en") Lang.EN else Lang.FA
    private var f = Fmt(lang, MonthNames.IRANIAN)
    private val t get() = f.t
    private val device get() = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())

    private fun beat(ms: Long = 1100) {
        rule.waitForIdle()
        Thread.sleep(ms)
    }

    /** Each step is written on the video as a caption (scripts/record-flows.sh). */
    private fun step(en: String, fa: String) = android.util.Log.i("GahshomarFlow", "step: " + if (lang == Lang.FA) fa else en)

    private fun tap(n: SemanticsNodeInteraction, ms: Long = 1100) {
        // Small screens: bring it into view first (Settings rows can sit below the fold).
        runCatching { n.performScrollTo() }
        rule.waitForIdle()
        n.performClick()
        beat(ms)
    }

    private fun node(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).onLast()

    private fun exists(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    /** A day cell, whichever calendar the grid shows. */
    private fun day(iso: String) = CalendarKind.entries.map { hasContentDescription(f.wday(iso) + " " + f.long(iso, it)) }.let { (a, b) -> node(a or b) }

    @Test fun mainFlows() {
        // The app is already running when a test starts (GahshomarApplication opens the store), so
        // its first start pinned the device's own day. Check that, then move the pin to the film's day.
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext
        val store = Store.get(ctx)
        assertEquals("the first start pins only today", listOf(LocalDate.now().toString()), store.pins)
        clock = { "2026-12-19" }
        store.pins = listOf("2026-12-19")
        store.prefs = Prefs(lang, mainCalendar(lang), true, defaultWeek(lang), MonthNames.IRANIAN)
        store.tourSeen = false
        android.util.Log.i("GahshomarFlow", "start")
        ActivityScenario.launch(MainActivity::class.java)
        beat(2500)

        // First run: the tour, a few steps, then skip.
        step("First run: the tour, a few steps, then Skip", "اجرای نخست: راهنما، چند گام، سپس رد شدن")
        rule.waitUntil(10_000) { exists(hasTestTag("tour-card")) }
        repeat(4) { tap(node(hasText(t.tourNext)), 1600) }
        tap(node(hasText(t.tourSkip)))

        assertEquals("the tour changed the pinned dates", listOf("2026-12-19"), store.pins)

        // Pick a day in the grid and pin it: a plain one, as pinned dates are for one's own dates.
        step("Tap 20 December (29 Azar) in the grid, then Pin", "زدن روی ۲۹ آذر (۲۰ دسامبر) در جدول، سپس سنجاق")
        tap(day("2026-12-20"))
        tap(node(hasTestTag("tour-Pin")))

        // Move month by month, then pick a month from the 3x4 grid and a year from the list.
        step("Next month x3, then the month menu (3x4 grid)", "سه بار ماه بعد، سپس فهرست ماه (جدول ۳×۴)")
        repeat(3) { tap(node(hasContentDescription(t.nextMonth)), 800) }
        tap(node(hasContentDescription(t.month + ":", substring = true)))
        // Farvardin 1406 in Persian, March 2027 in English (each language's own calendar).
        val main = mainCalendar(lang)
        tap(node(hasText(f.monthName(main, if (main == CalendarKind.PERSIAN) 1 else 3))))
        step("Year menu: pick the next year", "فهرست سال: انتخاب سال بعد")
        tap(node(hasContentDescription(t.year + ":", substring = true)))
        tap(node(hasText(f.num(if (main == CalendarKind.PERSIAN) 1406 else 2027))))
        step("Tap 24 March 2027 (4 Farvardin 1406): pin, unpin, then pin again", "زدن روی ۴ فروردین ۱۴۰۶ (۲۴ مارس ۲۰۲۷): سنجاق، برداشتن سنجاق، سپس دوباره سنجاق")
        tap(day("2027-03-24"))
        tap(node(hasTestTag("tour-Pin")))
        assertTrue("24 March is not pinned", "2027-03-24" in store.pins)
        tap(node(hasTestTag("tour-Pin")))
        assertTrue("24 March is still pinned", "2027-03-24" !in store.pins)
        tap(node(hasTestTag("tour-Pin")))
        assertTrue("24 March is not pinned again", "2027-03-24" in store.pins)

        // Switch to the Gregorian month and back, then Today.
        step("Switch to Gregorian and back, then Today", "رفتن به میلادی و بازگشت، سپس امروز")
        tap(node(hasText(f.calName(CalendarKind.GREGORIAN))), 1500)
        tap(node(hasText(f.calName(CalendarKind.PERSIAN))))
        tap(node(hasTestTag("tour-Today")))

        // The pinned dates: their own tab on phones, under the month on big screens.
        step("Pinned dates: both calendars, days between", "تاریخ‌های سنجاق‌شده: هر دو تقویم و فاصلهٔ روزها")
        val tab = exists(hasText(t.pinnedTab))
        if (tab) tap(node(hasText(t.pinnedTab)), 2500) else beat(1500)
        step("Drag the first pinned date down, rest, then let go", "کشیدن نخستین تاریخ به پایین، مکث، سپس رها کردن")
        dragFirstPinDown(store)
        // Phones: the month over a long list shrinks to one week. The board has room for both.
        if (tab && exists(hasTestTag("pinnedTop"))) {
            step("Pin four more days in the grid, then scroll: the month shrinks to one week", "سنجاق کردن چهار روز دیگر در جدول، سپس پیمایش: ماه به یک هفته کوتاه می‌شود")
            for (d in 14..17) tap(day("2026-12-$d"), 700)
            fun top() = node(hasTestTag("pinnedTop")).fetchSemanticsNode().boundsInRoot.height
            val month = top()
            node(hasTestTag("pinned")).performTouchInput { swipeUp(startY = height * 0.9f, endY = height * 0.4f, durationMillis = 900) }
            beat(1800)
            assertTrue("the month did not shrink: $month, ${top()}", top() < month * 0.7f)
            repeat(2) { node(hasTestTag("pinned")).performTouchInput { swipeDown(startY = height * 0.5f, endY = height * 0.95f, durationMillis = 700) } }
            beat(1500)
            assertEquals("the month did not grow back", month, top(), 2f)
        }
        if (tab) tap(node(hasText(t.calendarTab)))

        // A new yearly event.
        step("New yearly event: type a title, Save", "رویداد سالانهٔ تازه: نوشتن عنوان، ذخیره")
        tap(node(hasTestTag("tour-New")))
        node(hasTestTag("title")).performTextInput(if (lang == Lang.FA) "تولد آرش" else "Arash's birthday")
        beat(800)
        tap(node(hasTestTag("save")), 1800)

        intoTheCalendar()

        settings(store)
    }

    /** A slow finger, sent through the system's own input: it rests before the first move and
     *  half way, passes every row and lets go over the last place. */
    private fun dragFirstPinDown(store: Store) {
        val before = store.pins
        val last = node(hasTestTag("pin-" + before.last()))
        runCatching { last.performScrollTo() }
        rule.waitForIdle()
        val handle = node(hasTestTag("handle-" + before.first())).fetchSemanticsNode()
        val x = handle.positionOnScreen.x + handle.size.width / 2f
        val y = handle.positionOnScreen.y + handle.size.height / 2f
        val lastRow = last.fetchSemanticsNode()
        val firstRow = node(hasTestTag("pin-" + before.first())).fetchSemanticsNode()
        val far = lastRow.positionOnScreen.y + lastRow.size.height - firstRow.positionOnScreen.y - firstRow.size.height
        val at = SystemClock.uptimeMillis()
        fun touch(action: Int, dy: Float) {
            val e = MotionEvent.obtain(at, SystemClock.uptimeMillis(), action, x, y + dy, 0)
            e.source = InputDevice.SOURCE_TOUCHSCREEN
            assertTrue("the touch was not delivered", InstrumentationRegistry.getInstrumentation().uiAutomation.injectInputEvent(e, true))
            e.recycle()
        }
        val steps = 60
        // The test clock stands still between the rule's own calls: run it in step with real time,
        // or the video shows the old order and then the new one, without the drag.
        fun live(ms: Long) {
            val end = SystemClock.uptimeMillis() + ms
            var last = SystemClock.uptimeMillis()
            do {
                Thread.sleep(16)
                val now = SystemClock.uptimeMillis()
                rule.mainClock.advanceTimeBy(now - last)
                last = now
            } while (now < end)
        }
        rule.mainClock.autoAdvance = false
        touch(MotionEvent.ACTION_DOWN, 0f)
        live(900)
        for (i in 1..steps) {
            touch(MotionEvent.ACTION_MOVE, far * i / steps)
            live(if (i == steps / 2) 1500 else 32)
        }
        touch(MotionEvent.ACTION_UP, far)
        live(1500)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("the date did not land last", before.drop(1) + before.first(), store.pins)
    }

    /** Your events into a calendar on the phone: Android asks for access, then the app asks which calendar.
     *  Firebase Test Lab gives an app every permission when it installs it, so there Android does not ask. */
    private fun intoTheCalendar() {
        val name = if (lang == Lang.FA) "شخصی" else "Personal"
        LocalCalendar.create(name)
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext
        val asks = ctx.checkSelfPermission(android.Manifest.permission.WRITE_CALENDAR) != android.content.pm.PackageManager.PERMISSION_GRANTED
        if (asks) step("Add your events to a calendar on the phone: Android asks first", "افزودن رویدادها به تقویم گوشی: نخست اندروید اجازه می‌خواهد")
        else step("Add your events to a calendar on the phone", "افزودن رویدادها به تقویم گوشی")
        // The message that the event was saved covers the button on a tablet for a few seconds.
        rule.waitUntil(15_000) { !exists(hasText(t.saved)) }
        // Big screens have it as a button, phones in the menu.
        if (!exists(hasText(t.addToCalendar))) tap(node(hasContentDescription(t.more)))
        tap(node(hasText(t.addToCalendar)), 1500)
        rule.onAllNodes(hasTestTag("addDates")).onLast().performClick()
        if (asks) {
            val allow = device.wait(androidx.test.uiautomator.Until.findObject(androidx.test.uiautomator.By.res(java.util.regex.Pattern.compile(".*:id/permission_allow_button"))), 10_000)
            assertTrue("Android did not ask for calendar access", allow != null)
            Thread.sleep(1500)
            allow!!.click()
        }
        step("Pick the calendar, then Add", "انتخاب تقویم، سپس افزودن")
        rule.waitUntil(15_000) { runCatching { exists(hasText(name)) }.getOrDefault(false) }
        beat(1500)
        tap(node(hasText(name)), 1200)
        node(hasTestTag("addNow")).performClick()
        rule.waitUntil(30_000) { !exists(hasTestTag("addDates")) }
        beat(2500)
        val phone = PhoneCalendars(ctx.contentResolver)
        assertTrue("$name is not on the phone", phone.writable().any { it.name == name })
        LocalCalendar.delete(name)
    }

    private fun count(m: androidx.compose.ui.test.SemanticsMatcher) =
        rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().size

    /** Small phones: what is coming up starts below the fold, where the list has not made it yet. */
    private fun scrollTo(text: String) = calendarList()?.performScrollToNode(hasText(text, substring = true))
    private fun scrollUp() = calendarList()?.performScrollToIndex(0)
    /** The phone's scrolling calendar; big screens show the month and what is coming up side by side. */
    private fun calendarList() = rule.onAllNodes(hasTestTag("calendar"), useUnmergedTree = true).let { if (it.fetchSemanticsNodes().isEmpty()) null else it.onFirst() }

    private fun openSettings() = tap(node(hasTestTag("tour-Settings")), 1800)
    private fun closeSettings() = tap(node(hasContentDescription(t.back)), 1800)
    private fun choose(row: String, option: String) {
        tap(node(hasText(row)), 1200)
        tap(node(hasText(option)), 1200)
    }

    /** Every setting, changed on camera; each change is checked where it shows, then undone. */
    private fun settings(store: Store) {
        val yalda = if (lang == Lang.FA) "یلدا" else "Yalda"
        tap(day("2026-12-21"))

        // Cultural occasions off: Yalda leaves the day, the list and the grid; then on again.
        step("Settings: cultural occasions off, Yalda disappears; then on", "تنظیمات: خاموش کردن مناسبت‌ها، یلدا پنهان می‌شود؛ سپس روشن")
        scrollTo(yalda)
        val before = count(hasText(yalda, substring = true))
        assertTrue("Yalda is not on screen", before > 0)
        openSettings()
        tap(node(hasText(t.occasions)), 1500)
        closeSettings()
        beat(1200)
        assertTrue("Yalda still shows with occasions off", count(hasText(yalda, substring = true)) < before)
        openSettings()
        tap(node(hasText(t.occasions)), 1500)
        closeSettings()
        scrollTo(yalda)
        assertEquals(before, count(hasText(yalda, substring = true)))
        scrollUp()

        // Afghan month names: Azar becomes Qaws in the month title; then back to Iranian names.
        step("Settings: Afghan month names (Azar becomes Qaws); then back", "تنظیمات: نام ماه‌های افغانستان (آذر می‌شود قوس)؛ سپس بازگشت")
        val afghan = Fmt(lang, MonthNames.AFGHAN).monthName(CalendarKind.PERSIAN, 9)
        val iranian = f.monthName(CalendarKind.PERSIAN, 9)
        openSettings()
        choose(t.monthNames, t.namesAfghan)
        closeSettings()
        beat(800)
        assertTrue("No Afghan month name", count(hasText(afghan, substring = true)) > 0)
        assertEquals(0, count(hasText(iranian, substring = true)))
        openSettings()
        choose(t.monthNames, t.namesIranian)
        closeSettings()
        assertTrue(count(hasText(iranian, substring = true)) > 0)

        // Week start: the grid's first column changes; then back.
        step("Settings: week starts on another day; then back", "تنظیمات: آغاز هفته از روزی دیگر؛ سپس بازگشت")
        val week = store.prefs.week
        val other = if (week == org.gahshomar.core.Weekday.SATURDAY) 2 else 0
        openSettings()
        choose(t.weekStart, t.weekDays[other])
        closeSettings()
        beat(1200)
        assertTrue(store.prefs.week != week)
        openSettings()
        choose(t.weekStart, t.weekDays[listOf(org.gahshomar.core.Weekday.SATURDAY, org.gahshomar.core.Weekday.SUNDAY, org.gahshomar.core.Weekday.MONDAY).indexOf(week)])
        closeSettings()
        assertEquals(week, store.prefs.week)

        // Language: the whole app switches; then back.
        step("Settings: language switches the whole app; then back", "تنظیمات: زبان کل برنامه را عوض می‌کند؛ سپس بازگشت")
        val otherLang = if (lang == Lang.FA) Lang.EN else Lang.FA
        openSettings()
        choose(t.language, if (otherLang == Lang.FA) "فارسی" else "English")
        f = Fmt(otherLang, MonthNames.IRANIAN)
        beat(800)
        assertTrue("Settings did not switch language", count(hasText(t.settings)) > 0)
        closeSettings()
        beat(1500)
        assertTrue(count(hasText(t.calendarTab)) + count(hasContentDescription(t.nextMonth)) > 0)
        openSettings()
        choose(t.language, if (lang == Lang.FA) "فارسی" else "English")
        f = Fmt(lang, MonthNames.IRANIAN)
        closeSettings()
        assertTrue(count(hasContentDescription(t.nextMonth)) > 0)

        // Dark theme follows the system: switched on the device, the app follows; then light.
        // The activity is rebuilt on each switch, and waitForIdle can then hang: wait for the
        // month controls to come back instead.
        for ((cmd, night) in listOf("yes" to true, "no" to false)) {
            if (night) step("Dark mode on the device: the app follows", "حالت تیره در دستگاه: برنامه هم تیره می‌شود") else step("Light mode again", "دوباره حالت روشن")
            device.executeShellCommand("cmd uimode night $cmd")
            Thread.sleep(1500)
            rule.waitUntil(15_000) { runCatching { count(hasContentDescription(t.nextMonth)) > 0 }.getOrDefault(false) }
            val mode = androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext
                .resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK
            assertTrue(mode == if (night) android.content.res.Configuration.UI_MODE_NIGHT_YES else android.content.res.Configuration.UI_MODE_NIGHT_NO)
            Thread.sleep(if (night) 2500 else 1500)
        }

        // Show the tour again from Settings.
        step("Settings: show the tour again", "تنظیمات: نمایش دوبارهٔ راهنما")
        openSettings()
        tap(node(hasText(t.tourAgain)), 1800)
        assertTrue(count(hasTestTag("tour-card")) > 0)
        tap(node(hasText(t.tourSkip)))
    }
}
