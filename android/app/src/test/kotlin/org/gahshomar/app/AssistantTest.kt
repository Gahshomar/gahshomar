package org.gahshomar.app

import androidx.appfunctions.AppFunctionElementNotFoundException
import androidx.appfunctions.AppFunctionInvalidArgumentException
import org.gahshomar.app.assistant.Assistant
import org.gahshomar.core.Lang
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The functions assistants call, as an agent would call them (defaults arrive as 0). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AssistantTest {
    private val a get() = Assistant(testState(Lang.EN).store) { TODAY }

    @Test fun convertsBothWays() {
        val p = a.day(a.iso(1405, 9, 27, "persian"))
        assertEquals("2026-12-18", p.isoDate)
        assertEquals("December 18, 2026", p.gregorian)
        assertEquals(0, p.daysFromToday)
        assertEquals("27 Azar 1405", a.day(a.iso(2026, 12, 18, "Gregorian")).persian)
        assertEquals("2027-03-21", a.iso(1406, 1, 1, "shamsi"))
    }

    /** A day before 1304 comes with the core's sentence, a later one without. */
    @Test fun aDayBefore1304HasTheNote() {
        val coup = a.day(a.iso(1299, 12, 3, "persian"))
        assertEquals("1921-02-21", coup.isoDate)
        assertEquals("Monday", coup.weekday)
        assertEquals(org.gahshomar.core.dateNote("1921-02-21", Lang.EN), coup.note)
        assertTrue(coup.note!!.contains("may differ by a day") && coup.note!!.contains("1290 to 1303"))
        assertTrue(a.day("1906-08-05").note!!.contains("counted back"))
        assertEquals(null, a.day("1925-03-21").note)
        assertEquals(null, a.day(TODAY).note)
    }

    @Test fun rejectsBadInput() {
        for (bad in listOf({ a.iso(1405, 13, 1, "persian") }, { a.iso(1405, 1, 1, "lunar") }, { a.iso(1404, 12, 31, "persian") })) {
            try { bad(); throw AssertionError("accepted") } catch (_: AppFunctionInvalidArgumentException) {}
        }
    }

    @Test fun findsEventsAndOccasions() {
        val s = a
        assertEquals("2027-03-21", s.next("nowruz").day.isoDate)
        assertFalse(s.next("Nowruz").isUserEvent)
        val sara = s.next("sara")
        assertTrue(sara.isUserEvent)
        assertEquals(1, sara.day.daysFromToday)
        try { s.next("no such thing"); throw AssertionError("found") } catch (_: AppFunctionElementNotFoundException) {}
        // Coming up looks 60 days ahead: Sara, Yalda, Baba Bozorg, Sadeh (not Nowruz).
        assertEquals(4, s.upcoming(0).size)
        assertEquals(2, s.upcoming(2).size)
    }

    @Test fun addsAYearlyEvent() {
        val store = testState(Lang.EN).store
        val s = Assistant(store) { TODAY }
        val e = s.add("Dad's birthday", 10, 5, 0)
        assertTrue(e.isUserEvent)
        assertEquals("5 Dey 1405", e.day.persian)
        try { s.add(" ", 1, 1, 0); throw AssertionError("added") } catch (_: AppFunctionInvalidArgumentException) {}
        // A retried call saves nothing new.
        val n = store.book.events().size
        s.add("Dad's birthday", 10, 5, 0)
        assertEquals(n, store.book.events().size)
        // A user event named like an occasion is reported as the user's own, on its own date.
        val y = s.add("Yalda", 10, 1, 0)
        assertTrue(y.isUserEvent)
        assertEquals("1 Dey 1405", y.day.persian)
    }
}
