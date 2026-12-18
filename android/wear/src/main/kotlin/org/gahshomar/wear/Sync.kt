package org.gahshomar.wear

import android.content.ComponentName
import android.content.Context
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMap
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.Weekday
import org.gahshomar.shared.Store
import org.gahshomar.shared.mainCalendar

/** The phone writes its events and choices under this path (see the phone's Surfaces.syncWatch). */
const val WATCH_PATH = "/gahshomar/state"

/** Takes the phone's events and choices. The watch only shows them: it never edits events. */
fun applyPhoneState(context: Context, map: DataMap) {
    val store = Store.get(context)
    map.getString("events")?.let { json ->
        try {
            store.replaceEvents(json)
        } catch (_: Exception) {
            // Unreadable or rejected: keep what the watch has.
            return
        }
    }
    val lang = runCatching { Lang.valueOf(map.getString("lang", "")) }.getOrNull() ?: store.prefs.lang
    store.prefs = store.prefs.copy(
        lang = lang,
        calendar = mainCalendar(lang),
        names = runCatching { MonthNames.valueOf(map.getString("names", "")) }.getOrNull() ?: store.prefs.names,
        week = runCatching { Weekday.valueOf(map.getString("week", "")) }.getOrNull() ?: store.prefs.week,
        occasions = map.getBoolean("occasions", store.prefs.occasions),
    )
    refreshGlances(context)
}

/** Asks the tile and every complication to redraw. */
fun refreshGlances(context: Context) {
    TileService.getUpdater(context).requestUpdate(TodayTileService::class.java)
    for (c in listOf(DateComplicationService::class.java, NextEventComplicationService::class.java, OccasionComplicationService::class.java)) {
        ComplicationDataSourceUpdateRequester.create(context, ComponentName(context, c)).requestUpdateAll()
    }
}

/** Reads what the phone last wrote, for when the watch app opens before any change arrives. */
fun pullPhoneState(context: Context) {
    Wearable.getDataClient(context).dataItems.addOnSuccessListener { items ->
        items.forEach { if (it.uri.path == WATCH_PATH) applyPhoneState(context, DataMapItem.fromDataItem(it).dataMap) }
        items.release()
    }
}

class PhoneSyncService : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        events.forEach { e ->
            if (e.type == DataEvent.TYPE_CHANGED && e.dataItem.uri.path == WATCH_PATH) {
                applyPhoneState(this, DataMapItem.fromDataItem(e.dataItem).dataMap)
            }
        }
    }
}
