package org.gahshomar.wear

import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.EventBook
import org.gahshomar.core.YearlyEvent
import org.gahshomar.shared.Store
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The watch app's side of the sync against the real Data Layer, after WatchSendTest ran on the
 * same emulator (scripts/watch-sync.sh). Two paired devices need Google's own companion app and
 * account, so the radio between phone and watch is the one part not tested.
 */
@RunWith(AndroidJUnit4::class)
class PhoneSyncDeviceTest {
    private val ctx = InstrumentationRegistry.getInstrumentation().targetContext
    private val store = Store.get(ctx)

    private fun waitFor(what: String, titles: List<String>) {
        val until = System.currentTimeMillis() + 20_000
        fun now() = store.book.events().map { it.title }.sorted()
        while (now() != titles && System.currentTimeMillis() < until) Thread.sleep(250)
        assertEquals(what, titles, now())
    }

    /** The events were sent while the watch app was not there: opening it brings them. */
    @Test fun whatThePhoneLeft() {
        store.replaceEvents("[]")
        ActivityScenario.launch(WearActivity::class.java).use { waitFor("events sent before", listOf("Arash")) }
    }

    /** With the app closed the system starts PhoneSyncService for each change. */
    @Test fun changesArrive() {
        fun send(vararg e: Pair<String, String>) {
            val book = EventBook()
            e.forEach { (id, title) -> book.upsert(YearlyEvent(id, title, null, CalendarKind.PERSIAN, 10u, 5u, null, 1, "", false), "2026-12-19") }
            val req = PutDataMapRequest.create(WATCH_PATH).apply { dataMap.putString("events", book.toJson()) }.asPutDataRequest().setUrgent()
            Tasks.await(Wearable.getDataClient(ctx).putDataItem(req))
        }
        send("e1" to "Arash", "e2" to "Mina")
        waitFor("added", listOf("Arash", "Mina"))
        send("e1" to "Arash", "e2" to "Mina's birthday")
        waitFor("changed", listOf("Arash", "Mina's birthday"))
        send("e2" to "Mina's birthday")
        waitFor("deleted", listOf("Mina's birthday"))
        send()
        waitFor("last one deleted", emptyList())
    }
}
