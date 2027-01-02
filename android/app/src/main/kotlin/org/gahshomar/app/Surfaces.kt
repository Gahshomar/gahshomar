package org.gahshomar.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.gahshomar.app.glance.ComingUpWidget
import org.gahshomar.app.glance.ComingUpWidgetReceiver
import org.gahshomar.app.glance.CoverWidget
import org.gahshomar.app.glance.CoverWidgetReceiver
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.MonthWidgetReceiver
import org.gahshomar.app.glance.TodayWidget
import org.gahshomar.app.glance.TodayWidgetReceiver
import org.gahshomar.app.glance.readWidgetsAgain
import org.gahshomar.shared.Store
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.dateGlyph
import org.gahshomar.shared.persianDayNumber
import org.gahshomar.shared.today
import org.gahshomar.core.CalendarKind
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import java.time.LocalDate
import java.time.ZoneId

/** Keeps the glance surfaces (widgets, launcher shortcut, the watch) up to date. The Quick Settings tile does so itself ([TodayTileService]). */
object Surfaces {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    /** One new day at a time, so that the second to come finds it drawn. */
    private val turning = Mutex()

    fun refresh(context: Context, done: () -> Unit = {}) {
        val ctx = context.applicationContext
        scope.launch {
            try {
                redrawWidgets(ctx)
            } finally {
                done()
            }
        }
        runCatching { updateTodayShortcut(ctx) }
        syncWatch(ctx)
    }

    /**
     * Redraws as [refresh] does, but only when the widgets were last drawn on another day: at the
     * midnight alarms, of which two can come at once, and at each start of the app. A start after
     * midnight and before the alarms, by the Quick Settings tile for example, sets the alarms for the
     * next night ([scheduleMidnight]), so this night's redraw is done here.
     */
    fun turnToToday(context: Context, done: () -> Unit = {}) {
        val ctx = context.applicationContext
        scope.launch {
            try {
                turning.withLock {
                    if (drawnDay(ctx) != today()) {
                        runCatching { updateTodayShortcut(ctx) }
                        syncWatch(ctx)
                        redrawWidgets(ctx)
                    }
                }
            } finally {
                done()
            }
        }
    }

    private suspend fun redrawWidgets(ctx: Context) {
        val day = today()
        readWidgetsAgain()
        redrawEach(ctx, TodayWidget(), TodayWidgetReceiver::class.java)
        redrawEach(ctx, ComingUpWidget(), ComingUpWidgetReceiver::class.java)
        redrawEach(ctx, CoverWidget(), CoverWidgetReceiver::class.java)
        redrawEach(ctx, MonthWidget(), MonthWidgetReceiver::class.java)
        // After the widgets: ended before this, the app draws them again at its next start.
        keepDrawnDay(ctx, day)
        // The widget picker and the pin dialog show the real widgets (Android 15+).
        if (android.os.Build.VERSION.SDK_INT >= 35) {
            val m = GlanceAppWidgetManager(ctx)
            runCatching { m.setWidgetPreviews(TodayWidgetReceiver::class) }
            runCatching { m.setWidgetPreviews(ComingUpWidgetReceiver::class) }
            runCatching { m.setWidgetPreviews(MonthWidgetReceiver::class) }
        }
        // Once more for a widget that was still running: Glance sometimes misses that one has changed (a few
        // times in 1,000 updates here), and it stayed on yesterday. It can cost a widget one more drawing.
        delay(1000)
        readWidgetsAgain()
    }

    /**
     * Every [widget] on a screen, as Android counts them. Glance's updateAll goes by a list of its own, which
     * it makes anew when the app is updated, out of the widgets Android offers for the Home Screen: the one
     * for a Flip's outer screen could be missing there, and then stayed on yesterday.
     */
    private suspend fun redrawEach(ctx: Context, widget: GlanceAppWidget, receiver: Class<out GlanceAppWidgetReceiver>) {
        val ids = runCatching { AppWidgetManager.getInstance(ctx).getAppWidgetIds(ComponentName(ctx, receiver)) }.getOrNull() ?: return
        for (id in ids) runCatching { widget.update(ctx, GlanceAppWidgetManager(ctx).getGlanceIdBy(id)) }
    }

    /** The day every widget was last asked to draw. Not the user's data, so not in the [Store]. */
    private fun kept(context: Context) = context.getSharedPreferences("surfaces", Context.MODE_PRIVATE)

    /** Null until the first start, which only keeps the day: a new installation has no older widget, and an update redraws them ([DayChangeReceiver]). */
    fun drawnDay(context: Context): String? = kept(context).getString("drawn", null)

    fun keepDrawnDay(context: Context, day: String) = kept(context).edit().putString("drawn", day).apply()

    /**
     * Keeps a new installation's first widget from going back to its spinner. The widgets are
     * drawn through WorkManager, which switches this receiver of its own on when it is first given
     * work: as the first widget is put on a Home Screen. Android takes that change to the package
     * as a reason to put every widget's first layout back, a second after it showed today's date.
     * Switched on at the app's start, it changes while there is no widget to see it, and
     * WorkManager finds it as it wants it. (It hears the start of the phone and a change of the
     * clock, as [DayChangeReceiver] does anyway.)
     */
    fun settleWidgetWork(context: Context) {
        val pm = context.packageManager
        val receiver = ComponentName(context, WORK_RESCHEDULE_RECEIVER)
        if (pm.getComponentEnabledSetting(receiver) != PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
            pm.setComponentEnabledSetting(receiver, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        }
    }

    /** WorkManager's receiver that puts its work back after a restart of the phone; not public there, so by name. */
    const val WORK_RESCHEDULE_RECEIVER = "androidx.work.impl.background.systemalarm.RescheduleReceiver"

    /** Sends the events and preferences to a paired watch (see [WatchSync]: the Play build
     *  reaches Wear OS watches; the F-Droid build has no watch app). */
    fun syncWatch(context: Context) = WatchSync.send(context)

    /** The launcher's "today" shortcut: today's Persian date as its label, the day number on its icon. */
    fun updateTodayShortcut(context: Context) {
        val p = Store.get(context).prefs
        val f = Fmt(p.lang, p.names)
        val t = today()
        val px = (context.resources.displayMetrics.density * 108).toInt()
        // Adaptive icon: the glyph sits inside the middle 2/3, the safe zone of every mask.
        val icon = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        Canvas(icon).apply {
            drawColor(Color.WHITE)
            // The system accent (dynamic colour) where there is one; else Material's baseline primary.
            val ink = if (android.os.Build.VERSION.SDK_INT >= 31) context.getColor(android.R.color.system_accent1_600) else 0xFF4355B9.toInt()
            val g = dateGlyph(px * 44 / 108, persianDayNumber(f, t), ink)
            drawBitmap(g, (px - g.width) / 2f, (px - g.height) / 2f, null)
        }
        val sc = ShortcutInfoCompat.Builder(context, "today")
            .setShortLabel(f.dm(t, CalendarKind.PERSIAN))
            .setLongLabel(f.persianLong(t))
            .setIcon(IconCompat.createWithAdaptiveBitmap(icon))
            .setRank(1)
            .setIntent(Intent(context, MainActivity::class.java).setAction(MainActivity.ACTION_TODAY))
            .build()
        ShortcutManagerCompat.pushDynamicShortcut(context, sc)
    }

    /**
     * Redraws the widgets and the shortcut just after midnight, when the date changes. An exact
     * alarm needs a permission that is not for this, so Android may be late (rule
     * android-turns-at-midnight). Two alarms, as neither is enough; the first to come sets both for
     * the next night, and when both come at once the second finds the day drawn ([turnToToday]):
     * - within ten minutes, the shortest window Android gives, but not in Doze or Battery Saver;
     * - also in Doze and Battery Saver, but within an hour. It wakes the phone, once a night: a
     *   sleeping one keeps an alarm that does not until its screen is on, and shows yesterday first.
     */
    fun scheduleMidnight(context: Context) {
        val am = context.getSystemService(AlarmManager::class.java) ?: return
        val at = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli() + 5_000
        fun alarm(code: Int) = PendingIntent.getBroadcast(
            context, code, Intent(context, DayChangeReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        am.setWindow(AlarmManager.RTC, at, 10 * 60_000L, alarm(0))
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm(1))
    }
}

/** Midnight, a time-zone change or a clock change: the date may be different now. */
class DayChangeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Keep the process alive until the widgets have redrawn.
        val pending = goAsync()
        Surfaces.scheduleMidnight(context)
        // The alarms have no action. After a changed clock, zone or language, a restart or an update the day alone does not tell.
        if (intent.action == null) Surfaces.turnToToday(context) { pending.finish() }
        else Surfaces.refresh(context) { pending.finish() }
    }
}
