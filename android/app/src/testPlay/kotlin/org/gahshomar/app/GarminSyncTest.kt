package org.gahshomar.app

import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.Weekday
import org.gahshomar.core.YearlyEvent
import org.gahshomar.shared.Prefs
import org.junit.Assert.assertEquals
import org.junit.Test

/** The message the Garmin watch app reads (garmin/source/Store.mc). */
class GarminSyncTest {
    private fun event(title: String, titleEn: String?, cal: CalendarKind, m: Int, d: Int, y: Int?) =
        YearlyEvent("id-$title", title, titleEn, cal, m.toUByte(), d.toUByte(), y, (-1).toByte(), "", false)

    private val events = listOf(
        event("تولد سارا", null, CalendarKind.PERSIAN, 9, 28, 1380),
        event("نمونه", "Sample", CalendarKind.GREGORIAN, 2, 29, null),
    )

    @Test fun persian() {
        val m = GarminSync.message(events, Prefs(Lang.FA, CalendarKind.PERSIAN, true, Weekday.SATURDAY, MonthNames.AFGHAN))
        assertEquals("fa", m["lang"])
        assertEquals(true, m["afghan"])
        assertEquals(true, m["occ"])
        assertEquals(
            listOf(
                mapOf("t" to "تولد سارا", "c" to 0, "m" to 9, "d" to 28, "y" to 1380),
                mapOf("t" to "نمونه", "c" to 1, "m" to 2, "d" to 29),
            ),
            m["events"],
        )
    }

    @Test fun englishUsesEnglishTitles() {
        val m = GarminSync.message(events, Prefs(Lang.EN, CalendarKind.GREGORIAN, false, Weekday.MONDAY, MonthNames.IRANIAN))
        assertEquals("en", m["lang"])
        assertEquals(false, m["occ"])
        assertEquals("Sample", (m["events"] as List<*>).filterIsInstance<Map<*, *>>()[1]["t"])
    }
}
