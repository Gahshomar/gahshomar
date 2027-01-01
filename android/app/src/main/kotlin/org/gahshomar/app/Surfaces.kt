package org.gahshomar.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.service.quicksettings.TileService
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.gahshomar.app.glance.ComingUpWidget
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.TodayWidget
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

/** Keeps the glance surfaces (widgets, Quick Settings tile, the watch) up to date. */
object Surfaces {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    fun refresh(context: Context, done: () -> Unit = {}) {
        val ctx = context.applicationContext
        scope.launch {
            try {
                runCatching { TodayWidget().updateAll(ctx) }
                runCatching { ComingUpWidget().updateAll(ctx) }
                runCatching { org.gahshomar.app.glance.CoverWidget().updateAll(ctx) }
                runCatching { MonthWidget().updateAll(ctx) }
                // The widget picker and the pin dialog show the real widgets (Android 15+).
                if (android.os.Build.VERSION.SDK_INT >= 35) {
                    val m = androidx.glance.appwidget.GlanceAppWidgetManager(ctx)
                    runCatching { m.setWidgetPreviews(org.gahshomar.app.glance.TodayWidgetReceiver::class) }
                    runCatching { m.setWidgetPreviews(org.gahshomar.app.glance.ComingUpWidgetReceiver::class) }
                    runCatching { m.setWidgetPreviews(org.gahshomar.app.glance.MonthWidgetReceiver::class) }
                }
            } finally {
                done()
            }
        }
        runCatching { updateTodayShortcut(ctx) }
        runCatching { TileService.requestListeningState(ctx, ComponentName(ctx, TodayTileService::class.java)) }
        syncWatch(ctx)
    }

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

    /** Wakes the widgets and tile just after midnight, when the date changes. */
    fun scheduleMidnight(context: Context) {
        val am = context.getSystemService(AlarmManager::class.java) ?: return
        val at = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli() + 5_000
        val pi = PendingIntent.getBroadcast(
            context, 0, Intent(context, DayChangeReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        am.set(AlarmManager.RTC, at, pi)
    }
}

/** Midnight, a time-zone change or a clock change: the date may be different now. */
class DayChangeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Keep the process alive until the widgets have redrawn.
        val pending = goAsync()
        Surfaces.scheduleMidnight(context)
        Surfaces.refresh(context) { pending.finish() }
    }
}
