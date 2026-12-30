package org.gahshomar.app

import android.content.Context
import android.content.SharedPreferences
import androidx.test.core.app.ApplicationProvider
import org.gahshomar.app.ui.AppState
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.Weekday
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.clock
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.detectLang
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

class DetectLangTest {
    @Test fun persianAndDari() {
        assertEquals(Lang.FA to MonthNames.IRANIAN, detectLang(listOf("fa-IR")))
        assertEquals(Lang.FA to MonthNames.AFGHAN, detectLang(listOf("fa-AF")))
        assertEquals(Lang.FA to MonthNames.AFGHAN, detectLang(listOf("prs")))
        assertEquals(Lang.FA to MonthNames.IRANIAN, detectLang(listOf("de-CH", "fa")))
    }

    @Test fun englishOtherwise() {
        assertEquals(Lang.EN to MonthNames.IRANIAN, detectLang(listOf("en-US", "fa-IR")))
        assertEquals(Lang.EN to MonthNames.IRANIAN, detectLang(listOf("de-CH")))
        assertEquals(Lang.EN to MonthNames.IRANIAN, detectLang(emptyList()))
    }
}

class FmtTest {
    private val en = Fmt(Lang.EN, MonthNames.IRANIAN)
    private val fa = Fmt(Lang.FA, MonthNames.IRANIAN)

    @Test fun persianDates() {
        assertEquals("27 Azar 1405", en.persianLong(TODAY))
        assertEquals("۲۷ آذر ۱۴۰۵", fa.persianLong(TODAY))
        assertEquals("1 Farvardin", en.dm("2027-03-21", CalendarKind.PERSIAN))
    }

    @Test fun countdowns() {
        assertEquals("Today", en.countdown(TODAY, TODAY, true))
        assertEquals("Tomorrow", en.countdown(TODAY, "2026-12-19", true))
        assertEquals("in 3 days", en.countdown(TODAY, "2026-12-21", true))
        assertEquals("Tomorrow", en.countdownShort(TODAY, "2026-12-19"))
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class StoreTest {
    @Test fun firstRunHasOneSampleToday() {
        val s = testState(Lang.EN, events = null, pins = emptyList()).store
        assertTrue(s.firstRun)
        assertEquals(1, s.book.events().size)
        assertTrue(s.book.hasSamples())
    }

    @Test fun pinsToggleAndKeepOrder() {
        val s = testState(Lang.EN).store
        s.togglePin("2026-12-25")
        assertEquals("2026-12-25", s.pins.last())
        s.togglePin(TODAY)
        assertFalse(TODAY in s.pins)
    }

    /** What the app finds when it is opened again after being closed, killed or updated. */
    private fun reopened(sp: SharedPreferences) = AppState(Store.forTest(sp, listOf("en-US")))

    private fun prefsFile() = ApplicationProvider.getApplicationContext<Context>()
        .getSharedPreferences("kept-" + System.nanoTime(), Context.MODE_PRIVATE)

    @Test fun pinnedDatesAreKept() {
        val sp = prefsFile()
        clock = { TODAY }
        try {
            val first = reopened(sp)
            assertEquals(listOf(TODAY), first.pins)
            // Never touched, the first run's pin is still the same date the next day.
            clock = { "2026-12-19" }
            assertEquals(listOf(TODAY), reopened(sp).pins)
            val s = reopened(sp)
            s.togglePin("2027-03-21")
            s.togglePin("2027-01-05")
            s.togglePin("2026-12-25")
            s.togglePin(TODAY)
            s.setPinOrder(listOf("2026-12-25", "2027-03-21", "2027-01-05"))
            assertEquals(listOf("2026-12-25", "2027-03-21", "2027-01-05"), reopened(sp).pins)
            reopened(sp).setPinOrder(emptyList())
            assertEquals(emptyList<String>(), reopened(sp).pins)
        } finally {
            clock = { java.time.LocalDate.now().toString() }
        }
    }

    @Test fun pinsLeftOutAreCopiedOnce() {
        fun copies(sp: android.content.SharedPreferences) = sp.all.filterKeys { it.startsWith("pins.unreadable") }.values.toList()
        // The first and the last day the app has: nothing is left out, nothing is copied.
        val whole = prefsFile()
        whole.edit().putString("pins", "1799-03-21,3622-03-20").commit()
        assertEquals(listOf("1799-03-21", "3622-03-20"), reopened(whole).pins)
        assertEquals(emptyList<Any?>(), copies(whole))
        // A day pinned before the app stopped at 21 March 1799, and a day after its last one.
        val old = "1789-07-14,2026-12-25,3622-03-21"
        val early = prefsFile()
        early.edit().putString("pins", old).commit()
        assertEquals(listOf("2026-12-25"), reopened(early).pins)
        reopened(early)
        assertEquals(listOf(old), copies(early))
        for (saved in listOf("2026-12-25,nonsense,2027-01-05", "{broken}")) {
            val sp = prefsFile()
            sp.edit().putString("pins", saved).commit()
            assertEquals(saved.split(',').filter { it.startsWith("202") }, reopened(sp).pins)
            reopened(sp)
            assertEquals(listOf(saved), copies(sp))
        }
    }

    @Test fun eventsAndSettingsAreKept() {
        val sp = prefsFile()
        val s = reopened(sp)
        val sample = s.store.book.events().single()
        s.store.remove(sample.id)
        val e = sample.copy(id = "mine", title = "Day", titleEn = null, month = 5u, day = 12u, sample = false)
        assertEquals(null, s.store.upsert(e))
        assertEquals(null, s.store.upsert(e.copy(title = "My day", note = "cake")))
        val p = Prefs(Lang.FA, CalendarKind.GREGORIAN, false, Weekday.SUNDAY, MonthNames.AFGHAN)
        s.updatePrefs(p)
        s.store.sideWidth = 311f
        s.store.monthWidth = 512f
        s.store.tourSeen = true

        val again = reopened(sp)
        assertEquals(listOf("mine" to "My day"), again.store.book.events().map { it.id to it.title })
        assertEquals("cake", again.store.book.events().single().note)
        assertEquals(p, again.prefs)
        assertEquals(CalendarKind.GREGORIAN, again.view.calendar)
        assertEquals(311f, again.store.sideWidth)
        assertEquals(512f, again.store.monthWidth)
        assertTrue(again.store.tourSeen)
        assertFalse(again.store.firstRun)
        // One setting that cannot be read falls back alone.
        sp.edit().putString("week", "FUNDAY").commit()
        assertEquals(p.copy(week = Weekday.SATURDAY), reopened(sp).prefs)
    }

    @Test fun unreadableEventsAreCopiedOnce() {
        val sp = prefsFile()
        sp.edit().putString("events", "{broken}").commit()
        assertEquals(0, reopened(sp).store.book.events().size)
        reopened(sp)
        assertEquals(listOf("{broken}"), sp.all.filterKeys { it.startsWith("events.unreadable") }.values.toList())
    }

    @Test fun comingUpHasEachItemOnce() {
        val s = testState(Lang.EN).store
        val items = s.book.comingUp(TODAY, true)
        assertEquals(items.size, items.map { it.kind.name + it.id }.toSet().size)
        assertEquals("s1", items.first().id)
        assertTrue(s.book.comingUp(TODAY, false).none { it.kind == org.gahshomar.core.ItemKind.OCCASION })
    }
}
