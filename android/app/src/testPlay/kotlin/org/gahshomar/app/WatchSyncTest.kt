package org.gahshomar.app

import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.YearlyEvent
import org.gahshomar.shared.Store
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/**
 * What the phone sends the watch after each change, kept in testdata/watch-sync.json: the watch
 * app's PhoneSyncTest takes the same file, so neither side can change alone. When the phone
 * is meant to send something else, copy build/watch-sync.json over it.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class WatchSyncTest {
    private fun sent(store: Store, step: String): JSONObject {
        val req = WatchSync.state(store)
        assertEquals("/gahshomar/state", req.uri.path)
        val map = req.dataMap
        return JSONObject().put("step", step).put("sent", JSONObject().apply { map.keySet().sorted().forEach { put(it, map.get<Any>(it)) } })
    }

    @Test fun everyChangeIsSentWhole() {
        val s = testState(Lang.EN, events = "[]").store
        val steps = JSONArray()
        var told = 0
        s.onChange { told++ }
        fun step(name: String, change: () -> Unit) {
            val before = told
            change()
            assertEquals("$name tells the watch", before + 1, told)
            steps.put(sent(s, name))
        }
        fun event(id: String, title: String, month: Int, day: Int) = YearlyEvent(id, title, null, CalendarKind.PERSIAN, month.toUByte(), day.toUByte(), null, 1, "", false)
        step("added") { s.upsert(event("e1", "Arash's birthday", 10, 5)) }
        step("another added") { s.upsert(event("e2", "تولد مینا", 11, 12)) }
        step("changed") { s.upsert(event("e1", "Arash", 10, 9)) }
        step("deleted") { s.remove("e2") }
        step("settings changed") { s.prefs = s.prefs.copy(lang = Lang.FA, names = MonthNames.AFGHAN, occasions = false) }
        step("last one deleted") { s.remove("e1") }
        File("build/watch-sync.json").writeText(steps.toString(2) + "\n")
        assertEquals(JSONArray(File("../testdata/watch-sync.json").takeIf { it.exists() }?.readText() ?: "[]").toString(2), steps.toString(2))
    }
}
