package org.gahshomar.app

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.YearlyEvent
import org.gahshomar.shared.Store
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The phone app's side of the watch sync against the real Data Layer (scripts/watch-sync.sh):
 * each change to the events is in it a moment later, without the app doing more than saving.
 */
@RunWith(AndroidJUnit4::class)
class WatchSendTest {
    private val ctx = InstrumentationRegistry.getInstrumentation().targetContext

    private fun inDataLayer(): String? {
        val items = Tasks.await(Wearable.getDataClient(ctx).dataItems)
        return try {
            items.firstOrNull { it.uri.path == WatchSync.WATCH_PATH }?.let { DataMapItem.fromDataItem(it).dataMap.getString("events") }
        } finally {
            items.release()
        }
    }

    private fun arrives(store: Store, step: String) {
        val until = System.currentTimeMillis() + 20_000
        while (inDataLayer() != store.book.toJson() && System.currentTimeMillis() < until) Thread.sleep(250)
        assertEquals(step, store.book.toJson(), inDataLayer())
    }

    private fun event(id: String, title: String, day: Int) = YearlyEvent(id, title, null, CalendarKind.PERSIAN, 10u, day.toUByte(), null, 1, "", false)

    @Test fun changesReachTheDataLayer() {
        val store = Store.get(ctx)
        store.book.events().forEach { store.remove(it.id) }
        store.upsert(event("e1", "Arash's birthday", 5))
        arrives(store, "added")
        store.upsert(event("e2", "Mina's birthday", 12))
        arrives(store, "another added")
        store.upsert(event("e1", "Arash", 9))
        arrives(store, "changed")
        store.remove("e2")
        arrives(store, "deleted")
        // The watch app, installed next, finds this one (PhoneSyncDeviceTest.whatThePhoneLeft).
        assertEquals(listOf("Arash"), store.book.events().map { it.title })
    }
}
