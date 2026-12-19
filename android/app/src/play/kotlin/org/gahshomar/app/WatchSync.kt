package org.gahshomar.app

import android.content.Context
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import org.gahshomar.shared.Store

/** Play build: sends the events and preferences to a paired watch, Wear OS (Data Layer) and
 *  Garmin (Connect IQ). Without the watch or its phone companion this does nothing. */
object WatchSync {
    /** The Data Layer path the Wear OS app listens on (wear/.../Sync.kt). */
    const val WATCH_PATH = "/gahshomar/state"

    fun send(context: Context) {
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
        GarminSync.send(context)
    }
}
