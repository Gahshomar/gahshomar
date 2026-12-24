package org.gahshomar.app

import android.content.ContentProviderOperation
import android.content.ContentResolver
import android.content.ContentUris
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import org.gahshomar.core.CalendarDate
import java.time.LocalDate

/** A calendar on the phone that events can be added to. */
data class PhoneCalendar(val id: Long, val name: String, val account: String, val color: Int)

/**
 * Puts yearly events into one of the phone's own calendars (rule events-into-the-phones-calendar).
 * Every event written carries [PACKAGE] and its yearly event in [markOf], so that adding again
 * replaces what the app added before and never touches an event it did not write.
 */
class PhoneCalendars(private val resolver: ContentResolver) {
    /** What [add] did: how many dates are in the calendar now, and how many of them are new or changed. */
    data class Added(val dates: Int, val written: Int)

    private class Row(val id: Long, val mark: String?, val content: Content, var alarm: Int? = null)
    private data class Content(val start: Long, val title: String, val description: String)

    /** The calendars the user may write to; each account's own calendar first. */
    fun writable(): List<PhoneCalendar> {
        val out = mutableListOf<PhoneCalendar>()
        resolver.query(
            Calendars.CONTENT_URI,
            arrayOf(Calendars._ID, Calendars.CALENDAR_DISPLAY_NAME, Calendars.ACCOUNT_NAME, Calendars.CALENDAR_COLOR),
            // An account's calendar that is not kept on the phone would not show the events.
            "${Calendars.CALENDAR_ACCESS_LEVEL} >= ${Calendars.CAL_ACCESS_CONTRIBUTOR} AND " +
                "(${Calendars.SYNC_EVENTS} = 1 OR ${Calendars.ACCOUNT_TYPE} = '${CalendarContract.ACCOUNT_TYPE_LOCAL}')",
            null, "${Calendars.IS_PRIMARY} DESC, ${Calendars._ID}",
        )?.use { c ->
            while (c.moveToNext()) {
                val account = c.getString(2).orEmpty()
                out += PhoneCalendar(c.getLong(0), c.getString(1).orEmpty().ifBlank { account }, account, c.getInt(3))
            }
        }
        return out
    }

    /**
     * Makes [calendar] hold exactly [dates] for the yearly events in [ids] from [from] on, and takes
     * those events out of any other calendar they were added to before, along with the [gone] ones,
     * which the user has deleted from Gahshomar since. A date already there unchanged stays as it is,
     * also one that came from the .ics file, known by its day and title: [translated] has the same dates in
     * the app's other language, in which the file may have been made. Days before [from] are never touched.
     */
    fun add(calendar: Long, ids: Set<String>, gone: Set<String>, from: String, dates: List<CalendarDate>, translated: List<CalendarDate> = emptyList()): Added {
        val here = rows("${Events.CALENDAR_ID} = $calendar", from)
        val ours = here.filter { it.mark != null }.associateBy { it.mark }
        val others = here.filter { it.mark == null }.associateBy { it.content.start to it.content.title }
        val titles = (dates + translated).groupBy({ markOf(it) }, { it.title })
        val keep = mutableSetOf<Long>()
        val new = dates.filter { d ->
            val row = ours[markOf(d)]?.takeIf { it.content == contentOf(d) && it.alarm == minutes(d) } ?: titles.getValue(markOf(d)).firstNotNullOfOrNull { others[millis(d.date) to it] }
            if (row != null) keep += row.id
            row == null
        }
        // The new dates first: if something fails half way, nothing is missing, and adding again puts it right.
        new.chunked(100).forEach { insert(calendar, it) }
        val events = (ids + gone).map { prefix(it) }
        val stale = rows("${Events.CUSTOM_APP_PACKAGE} = '$PACKAGE' AND ${Events.CALENDAR_ID} != $calendar", from) + ours.values
        stale.filter { r -> r.id !in keep && events.any { r.mark.orEmpty().startsWith(it) } }.chunked(200).forEach { rows ->
            resolver.applyBatch(CalendarContract.AUTHORITY, ArrayList(rows.map { ContentProviderOperation.newDelete(ContentUris.withAppendedId(Events.CONTENT_URI, it.id)).build() }))
        }
        return Added(dates.size, new.size)
    }

    private fun insert(calendar: Long, dates: List<CalendarDate>) {
        val ops = ArrayList<ContentProviderOperation>()
        for (d in dates) {
            val event = ops.size
            val start = millis(d.date)
            ops += ContentProviderOperation.newInsert(Events.CONTENT_URI)
                .withValue(Events.CALENDAR_ID, calendar)
                .withValue(Events.TITLE, d.title)
                .withValue(Events.DESCRIPTION, d.description)
                // All-day events are kept from midnight to midnight UTC, whatever the phone's time zone.
                .withValue(Events.DTSTART, start)
                .withValue(Events.DTEND, start + DAY)
                .withValue(Events.EVENT_TIMEZONE, "UTC")
                .withValue(Events.ALL_DAY, 1)
                .withValue(Events.AVAILABILITY, Events.AVAILABILITY_FREE)
                .withValue(Events.CUSTOM_APP_PACKAGE, PACKAGE)
                .withValue(Events.CUSTOM_APP_URI, markOf(d))
                .build()
            minutes(d)?.let {
                ops += ContentProviderOperation.newInsert(Reminders.CONTENT_URI)
                    .withValueBackReference(Reminders.EVENT_ID, event)
                    .withValue(Reminders.MINUTES, it)
                    .withValue(Reminders.METHOD, Reminders.METHOD_ALERT)
                    .build()
            }
        }
        resolver.applyBatch(CalendarContract.AUTHORITY, ops)
    }

    /** The all-day events matching [which] from the day [from] on. */
    private fun rows(which: String, from: String): List<Row> {
        val out = mutableListOf<Row>()
        val where = "$which AND ${Events.ALL_DAY} = 1 AND ${Events.DTSTART} >= ? AND ${Events.DELETED} = 0"
        val columns = arrayOf(Events._ID, Events.CUSTOM_APP_PACKAGE, Events.CUSTOM_APP_URI, Events.DTSTART, Events.TITLE, Events.DESCRIPTION)
        resolver.query(Events.CONTENT_URI, columns, where, arrayOf("${millis(from)}"), null)?.use { c ->
            while (c.moveToNext()) {
                val mark = c.getString(2)?.takeIf { c.getString(1) == PACKAGE }
                out += Row(c.getLong(0), mark, Content(c.getLong(3), c.getString(4).orEmpty(), c.getString(5).orEmpty()))
            }
        }
        // The reminders of the events the app wrote, asked for by event: they carry no calendar.
        out.filter { it.mark != null }.chunked(200).forEach { some ->
            val ids = some.associateBy { it.id }
            resolver.query(Reminders.CONTENT_URI, arrayOf(Reminders.EVENT_ID, Reminders.MINUTES), "${Reminders.EVENT_ID} IN (${ids.keys.joinToString()})", null, null)
                ?.use { c -> while (c.moveToNext()) ids[c.getLong(0)]?.alarm = c.getInt(1) }
        }
        return out
    }

    private companion object {
        const val PACKAGE = "org.gahshomar.gahshomar"
        const val DAY = 24 * 60 * 60 * 1000L

        fun millis(iso: String) = LocalDate.parse(iso).toEpochDay() * DAY
        fun prefix(eventId: String) = "gahshomar:event/" + android.net.Uri.encode(eventId) + "/"
        fun markOf(d: CalendarDate) = prefix(d.eventId) + d.date
        fun contentOf(d: CalendarDate) = Content(millis(d.date), d.title, d.description)

        /** Minutes before the day begins to remind: 9:00 on the day before is 15 hours, and 9:00 on the day itself is minus 9. */
        fun minutes(d: CalendarDate): Int? = d.alarm?.let { it.toInt() * 24 * 60 - 9 * 60 }
    }
}
