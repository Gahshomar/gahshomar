package org.gahshomar.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.service.quicksettings.TileService
import androidx.glance.appwidget.updateAll
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.gahshomar.app.glance.ComingUpWidget
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.TodayWidget
import org.gahshomar.shared.Store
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
                runCatching { MonthWidget().updateAll(ctx) }
            } finally {
                done()
            }
        }
        runCatching { TileService.requestListeningState(ctx, ComponentName(ctx, TodayTileService::class.java)) }
        syncWatch(ctx)
    }

    /** Sends the events and preferences to a paired watch (Wear OS Data Layer). Without Google
     *  Play services or a watch this does nothing. */
    fun syncWatch(context: Context) {
        val store = Store.get(context)
        val p = store.prefs
        runCatching {
            val req = PutDataMapRequest.create(WATCH_PATH).apply {
                dataMap.putString("events", store.book.toJson())
                dataMap.putString("lang", p.lang.name)
                dataMap.putString("names", p.names.name)
                dataMap.putString("week", p.week.name)
                dataMap.putBoolean("occasions", p.occasions)
            }.asPutDataRequest().setUrgent()
            Wearable.getDataClient(context).putDataItem(req)
        }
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

    const val WATCH_PATH = "/gahshomar/state"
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
