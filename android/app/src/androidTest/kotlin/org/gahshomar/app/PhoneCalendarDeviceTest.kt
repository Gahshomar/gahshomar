package org.gahshomar.app

import android.Manifest
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.EventBook
import org.gahshomar.core.IcsOptions
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.YearlyEvent
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/** Rule events-into-the-phones-calendar, against Android's own calendar storage (PhoneCalendarTest has the details). */
@RunWith(AndroidJUnit4::class)
class PhoneCalendarDeviceTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val resolver = ins.targetContext.contentResolver
    private val phone = PhoneCalendars(resolver)

    @Before fun calendar() {
        LocalCalendar.create(NAME)
        listOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR).forEach { ins.uiAutomation.grantRuntimePermission(ins.targetContext.packageName, it) }
    }

    @After fun tidy() = LocalCalendar.delete(NAME)

    @Test fun addedOnceThenReplaced() {
        val to = phone.writable().single { it.name == NAME }.id
        val book = EventBook()
        fun put(title: String, alarm: Int) = book.upsert(YearlyEvent("e1", title, null, CalendarKind.PERSIAN, 9u, 28u, 1371, alarm.toByte(), "", false), DAY)
        fun dates() = book.calendarDates(listOf("e1"), IcsOptions(DAY, 5u, true, Lang.EN, MonthNames.IRANIAN, "20261218T000000Z"))
        fun held(): List<List<Any?>> {
            val out = mutableListOf<List<Any?>>()
            resolver.query(Events.CONTENT_URI, arrayOf(Events._ID, Events.TITLE, Events.DTSTART, Events.ALL_DAY), "${Events.CALENDAR_ID} = $to AND ${Events.DELETED} = 0", null, Events.DTSTART)!!.use { c ->
                while (c.moveToNext()) {
                    val alarm = resolver.query(Reminders.CONTENT_URI, arrayOf(Reminders.MINUTES), "${Reminders.EVENT_ID} = ${c.getLong(0)}", null, null)!!.use { r -> if (r.moveToNext()) r.getInt(0) else null }
                    out += listOf(c.getString(1), java.time.LocalDate.ofEpochDay(c.getLong(2) / 86_400_000).toString(), c.getInt(3), alarm)
                }
            }
            return out
        }
        put("Sara's birthday", 1)
        assertEquals(PhoneCalendars.Added(5, 5), phone.add(to, setOf("e1"), emptySet(), DAY, dates()))
        assertEquals(dates().map { listOf(it.title, it.date, 1, 15 * 60) }, held())
        assertEquals(PhoneCalendars.Added(5, 0), phone.add(to, setOf("e1"), emptySet(), DAY, dates()))
        assertEquals(5, held().size)
        // Renamed, and reminded on the day itself at 9:00.
        put("Sara", 0)
        assertEquals(PhoneCalendars.Added(5, 5), phone.add(to, setOf("e1"), emptySet(), DAY, dates()))
        assertEquals(dates().map { listOf(it.title, it.date, 1, -9 * 60) }, held())
    }

    private companion object {
        const val NAME = "Gahshomar test"
        const val DAY = "2026-12-18"
    }
}
