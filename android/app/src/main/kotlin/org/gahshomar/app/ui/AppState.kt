package org.gahshomar.app.ui

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.geometry.Rect
import androidx.compose.runtime.setValue
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Item
import org.gahshomar.core.Month
import org.gahshomar.core.MonthGrid
import org.gahshomar.core.YearlyEvent
import org.gahshomar.core.maxMonthLength
import org.gahshomar.core.monthOf
import org.gahshomar.core.nextMonth
import org.gahshomar.core.prevMonth
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.TourStep
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.today as deviceToday

enum class Tab { Calendar, Pinned }

/** An event being edited: a copy, and whether it is new. */
data class Editing(val event: YearlyEvent, val isNew: Boolean)

/** What the screens show. Everything that lasts lives in [Store]; this holds the rest. */
@Stable
class AppState(val store: Store, private val clock: () -> String = ::deviceToday) {
    var today by mutableStateOf(clock())
        private set
    var prefs by mutableStateOf(store.prefs)
        private set
    var sel by mutableStateOf(today)
        private set
    var view: Month by mutableStateOf(monthOf(prefs.calendar, today))
        private set
    var pins by mutableStateOf(store.pins)
        private set
    var tab by mutableStateOf(Tab.Calendar)
    var editing by mutableStateOf<Editing?>(null)
    var exporting by mutableStateOf(false)
    var settings by mutableStateOf(false)
    var tour by mutableStateOf<TourStep?>(null)
    /** Changes after each change to the events, so lists recompute. */
    var rev by mutableIntStateOf(0)
        private set
    var message by mutableStateOf<String?>(null)
    /** Where each tour step's control is on screen (root coordinates). */
    val targets = mutableStateMapOf<TourStep, Rect>()

    val fmt get() = Fmt(prefs.lang, prefs.names)
    val cal get() = prefs.calendar

    fun grid(): MonthGrid = rev.let { store.book.monthGrid(view, prefs.week, today, prefs.occasions) }

    /** The selected day's items, then the 60 days after it. */
    fun list(): List<Item> = rev.let { store.book.comingUp(sel, prefs.occasions) }

    fun itemsOn(iso: String): List<Item> = rev.let { store.book.itemsOn(iso, prefs.occasions) }

    fun select(iso: String) {
        sel = iso
        view = monthOf(cal, iso)
    }

    fun goToday() {
        refreshToday()
        select(today)
    }

    /** Picks up a new day after midnight. */
    fun refreshToday() {
        val n = clock()
        if (n == today) return
        if (sel == today) select(n)
        today = n
    }

    fun showMonth(m: Month) {
        view = m
        // Keep the selected day when it is in the month; else select the same day of that month.
        if (monthOf(cal, sel) != m) {
            val d = ymdOf(sel, cal).day
            sel = org.gahshomar.core.clampDay(m, d)
        }
    }

    // The core has no month past either end of its range (1178 to 3000 in the Persian calendar)
    // and throws there: the step then changes nothing.
    fun next() { runCatching { nextMonth(view) }.onSuccess { showMonth(it) } }
    fun prev() { runCatching { prevMonth(view) }.onSuccess { showMonth(it) } }

    fun setCalendar(c: CalendarKind) {
        if (c == cal) return
        updatePrefs(prefs.copy(calendar = c))
        view = monthOf(c, sel)
    }

    fun updatePrefs(p: Prefs) {
        store.prefs = p
        prefs = p
        view = monthOf(p.calendar, sel)
    }

    /** Picks up settings changed outside the screens (the language, in Android's App languages). */
    fun reloadPrefs() {
        val p = store.prefs
        if (p == prefs) return
        prefs = p
        view = monthOf(p.calendar, sel)
    }

    fun togglePin(iso: String = sel) {
        store.togglePin(iso)
        pins = store.pins
    }

    fun setPinOrder(list: List<String>) {
        store.pins = list
        pins = list
    }

    fun eventsChanged() {
        store.saveEvents()
        rev++
    }

    fun newEvent() {
        val p = ymdOf(sel, CalendarKind.PERSIAN)
        // A yearly event is on a day of today's calendar: 32 Khordad 1302 starts one on 31 Khordad.
        val day = minOf(p.day, maxMonthLength(CalendarKind.PERSIAN, p.month))
        editing = Editing(
            YearlyEvent(
                id = "e" + java.lang.Long.toString(System.currentTimeMillis(), 36),
                title = "", titleEn = null, calendar = CalendarKind.PERSIAN, month = p.month, day = day,
                year = null, alarm = 1, note = "", sample = false,
            ),
            isNew = true,
        )
    }

    fun edit(e: YearlyEvent) {
        editing = Editing(e, isNew = false)
    }
}
