package org.gahshomar.app

import android.content.Context
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import org.gahshomar.shared.Store

/** Play build: sends the events and preferences to a paired Wear OS watch
 *  (Data Layer). Without a watch this does nothing. */
object WatchSync {
    /** The Data Layer path the Wear OS app listens on (wear/.../Sync.kt). */
    const val WATCH_PATH = "/gahshomar/state"

    fun send(context: Context) {
        runCatching { Wearable.getDataClient(context).putDataItem(state(Store.get(context)).asPutDataRequest().setUrgent()) }
    }

    /** All the watch needs, each time: a watch that was away gets the latest state, not the steps to it. */
    fun state(store: Store): PutDataMapRequest {
        val p = store.prefs
        return PutDataMapRequest.create(WATCH_PATH).apply {
            dataMap.putString("events", store.book.toJson())
            dataMap.putString("lang", p.lang.name)
            dataMap.putString("names", p.names.name)
            dataMap.putString("week", p.week.name)
            dataMap.putBoolean("occasions", p.occasions)
        }
    }
}
