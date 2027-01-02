package org.gahshomar.app

import android.app.AlarmManager
import android.content.Intent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.ExperimentalGlanceApi
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.runComposition
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import org.gahshomar.app.glance.ComingUpWidget
import org.gahshomar.app.glance.CoverWidget
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.TodayWidget
import org.gahshomar.app.glance.readWidgetsAgain
import org.gahshomar.app.glance.redraws
import org.gahshomar.core.Lang
import org.gahshomar.shared.clock
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/** The widgets, the shortcut and the tile turn to the new day (rule android-turns-at-midnight; with a real clock: scripts/phone-midnight.py). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class NewDayTest {
    private val app = ApplicationProvider.getApplicationContext<GahshomarApplication>()
    private val was = clock

    @After fun clockBack() { clock = was }

    /** One alarm for a phone in use, and one for Doze and Battery Saver, which alone wakes the phone; never more than the two. */
    @Test fun twoAlarmsForTheNextMidnight() {
        // Once more than at the app's start, as each midnight does.
        app.sendBroadcast(Intent(app, DayChangeReceiver::class.java))
        ShadowLooper.idleMainLooper()
        val alarms = shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms
        assertEquals(2, alarms.size)
        val midnight = LocalDate.now().plusDays(1).atTime(LocalTime.MIDNIGHT).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        for (a in alarms) {
            assertEquals(if (a.isAllowWhileIdle) AlarmManager.RTC_WAKEUP else AlarmManager.RTC, a.type)
            assertTrue("${a.triggerAtMs - midnight} ms after midnight", a.triggerAtMs - midnight in 0..10_000)
        }
        assertEquals(listOf(600_000L), alarms.filter { !it.isAllowWhileIdle }.map { it.windowLengthMs })
        assertEquals(1, alarms.count { it.isAllowWhileIdle })
    }

    /**
     * The app is started after midnight by something else than the alarms, which it then sets for the
     * next night: it has to draw the day itself. And once a day is enough: both alarms can come at once.
     */
    @Test fun aStartAfterMidnightDrawsTheDay() {
        clock = { TODAY }
        testState(Lang.EN)
        fun redrawn(times: Int, what: () -> Unit) {
            val before = redraws.intValue
            what()
            // What is asked for runs on another thread; then a while in which nothing more may come.
            val end = System.nanoTime() + 20_000_000_000
            while (System.nanoTime() < end && (redraws.intValue < before + 2 * times || Surfaces.drawnDay(app) != clock())) { ShadowLooper.idleMainLooper(); Thread.sleep(20) }
            repeat(75) { ShadowLooper.idleMainLooper(); Thread.sleep(20) }
            assertEquals(2 * times, redraws.intValue - before) // each asks twice, a second apart
            assertEquals(clock(), Surfaces.drawnDay(app))
        }
        fun alarm() = app.sendBroadcast(Intent(app, DayChangeReceiver::class.java))
        redrawn(1) { Surfaces.refresh(app) }
        redrawn(0) { app.onCreate() }
        clock = { "2026-12-19" }
        redrawn(1) { app.onCreate() }
        redrawn(0) { alarm() }
        clock = { "2026-12-20" }
        redrawn(1) { alarm(); alarm() }
        // A changed clock redraws though the day is the same: it may have gone away and come back.
        redrawn(1) { app.sendBroadcast(Intent(Intent.ACTION_TIME_CHANGED)) }
    }

    /** Glance keeps a widget's composition for a while after it drew it: it must show the new day too, not the old one again. */
    @Test fun aWidgetJustDrawnTurnsToo() {
        for ((w, size) in listOf(TodayWidget() to DpSize(170.dp, 170.dp), ComingUpWidget() to DpSize(340.dp, 170.dp), CoverWidget() to DpSize(361.dp, 399.dp), MonthWidget() to DpSize(340.dp, 380.dp))) {
            clock = { TODAY }
            testState(Lang.EN)
            val (before, after) = beforeAndAfter(w, size, "Saturday 28 Azar 1405") { clock = { "2026-12-19" }; readWidgetsAgain() }
            val name = w.javaClass.simpleName
            assertTrue("$name: $before", before.any { "Friday 27 Azar 1405" in it })
            assertTrue("$name: $after", after.any { "Saturday 28 Azar 1405" in it } && after.none { "27 Azar 1405" in it })
        }
    }

    /** What the widget shows at first, and what the same composition shows after [change], once it has [day] or after 20 s. */
    @OptIn(ExperimentalGlanceApi::class, ExperimentalCoroutinesApi::class)
    private fun beforeAndAfter(w: GlanceAppWidget, size: DpSize, day: String, change: () -> Unit) = runBlocking {
        val drawn = Channel<RemoteViews>(Channel.UNLIMITED)
        // One thing at a time, as on the main thread, where Glance runs in the app: on several threads
        // it can copy the widget while its parts are being exchanged, and one came out empty here.
        val running = launch(Dispatchers.Default.limitedParallelism(1)) { w.runComposition(app, sizes = listOf(size)).collect { drawn.send(it) } }
        try {
            val before = said(withTimeout(20_000) { drawn.receive() })
            change()
            var after = before // and nothing is drawn at all when nothing tells the composition
            withTimeoutOrNull(20_000) { while (after.none { day in it }) after = said(drawn.receive()) }
            before to after
        } finally {
            running.cancelAndJoin()
        }
    }

    private fun said(rv: RemoteViews): List<String> = said(rv.apply(app, FrameLayout(app)))
    private fun said(v: View): List<String> = listOfNotNull((v as? TextView)?.text?.toString(), v.contentDescription?.toString()) +
        if (v is ViewGroup) (0 until v.childCount).flatMap { said(v.getChildAt(it)) } else emptyList()

    /** The panel stays open over midnight: Android does not ask the tile again. Closed, nothing runs. */
    @Test fun theTileTurnsWhileThePanelIsOpen() {
        clock = { TODAY }
        testState(Lang.EN)
        val service = Robolectric.setupService(TodayTileService::class.java)
        fun listening() = shadowOf(app).registeredReceivers.count { it.intentFilter.hasAction(Intent.ACTION_TIME_TICK) }
        val others = listening()
        service.onStartListening()
        service.onStartListening()
        assertEquals("Friday 27 Azar 1405", service.qsTile.contentDescription.toString())
        assertEquals(others + 1, listening())
        clock = { "2026-12-19" }
        app.sendBroadcast(Intent(Intent.ACTION_TIME_TICK))
        ShadowLooper.idleMainLooper()
        assertEquals("Saturday 28 Azar 1405", service.qsTile.contentDescription.toString())
        service.onStopListening()
        service.onStopListening()
        assertEquals(others, listening())
    }
}
