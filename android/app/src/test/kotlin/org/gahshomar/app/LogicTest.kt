package org.gahshomar.app

import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Fmt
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
    @Test fun firstRunHasOneSampleTodayAndTwoPins() {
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

    @Test fun comingUpHasEachItemOnce() {
        val s = testState(Lang.EN).store
        val items = s.book.comingUp(TODAY, true)
        assertEquals(items.size, items.map { it.kind.name + it.id }.toSet().size)
        assertEquals("s1", items.first().id)
        assertTrue(s.book.comingUp(TODAY, false).none { it.kind == org.gahshomar.core.ItemKind.OCCASION })
    }
}
