package org.gahshomar.shared

import org.gahshomar.core.CalendarKind
import org.gahshomar.core.DateStyle
import org.gahshomar.core.EventBook
import org.gahshomar.core.Item
import org.gahshomar.core.ItemKind
import org.gahshomar.core.Lang
import org.gahshomar.core.Month
import org.gahshomar.core.MonthNames
import org.gahshomar.core.YearlyEvent
import org.gahshomar.core.calendarName
import org.gahshomar.core.dateNote
import org.gahshomar.core.comingUpDays
import org.gahshomar.core.daysBetween
import org.gahshomar.core.daysText
import org.gahshomar.core.displayTitle
import org.gahshomar.core.everyText
import org.gahshomar.core.formatDate
import org.gahshomar.core.formatNumber
import org.gahshomar.core.monthName
import org.gahshomar.core.occasionName
import org.gahshomar.core.weekdayName
import org.gahshomar.core.weekdayOf
import org.gahshomar.core.yearsText

fun CalendarKind.other() = if (this == CalendarKind.PERSIAN) CalendarKind.GREGORIAN else CalendarKind.PERSIAN

/** Text for the screen. Every date, name and count is worded by the core; this only binds the
 *  language and month-name set, so screens can call `f.long(day, cal)`. */
class Fmt(val lang: Lang, val names: MonthNames) {
    val t: Strings = strings(lang)
    val rtl get() = lang == Lang.FA
    /** Between parts of a line. Persian uses "، ": a middle dot reads like the Persian zero. */
    val sep get() = if (lang == Lang.FA) "، " else " · "

    fun num(n: Int) = formatNumber(n.toLong(), lang)
    /** Text made outside the core (the app version, the watch clock) in the UI language's digits;
     *  in Persian a "." between digits becomes the Persian decimal mark "٫". */
    fun digits(s: String) = if (lang == Lang.FA) s.map { if (it in '0'..'9') '۰' + (it - '0') else if (it == '.') '٫' else it }.joinToString("") else s
    fun long(iso: String, cal: CalendarKind) = formatDate(iso, cal, DateStyle.LONG, lang, names)
    fun dm(iso: String, cal: CalendarKind) = formatDate(iso, cal, DateStyle.DAY_MONTH, lang, names)
    fun monthTitle(m: Month) = formatDate(m.firstDay, m.calendar, DateStyle.MONTH_YEAR, lang, names)
    fun monthName(cal: CalendarKind, m: Int) = monthName(cal, m.toUByte(), lang, names)
    fun wday(iso: String) = weekdayName(weekdayOf(iso), lang, false)
    fun wshort(iso: String) = weekdayName(weekdayOf(iso), lang, true)
    fun calName(cal: CalendarKind) = calendarName(cal, lang)
    /** The core's sentence for a day before 1304, that a document of the time may differ by a
     *  day; null from 1304 on. */
    fun note(iso: String): String? = dateNote(iso, lang)
    fun days(n: Int) = daysText(n, lang)
    fun every(e: YearlyEvent) = everyText(e, lang, names)
    /** "34 years" on an event's 34th return; empty without a start year. */
    fun years(n: UInt?) = if (n != null && n > 0u) yearsText(n, lang) else ""
    fun title(e: YearlyEvent) = displayTitle(e, lang)
    fun itemTitle(it: Item, book: EventBook): String =
        if (it.kind == ItemKind.EVENT) book.get(it.id)?.let { e -> title(e) }.orEmpty()
        else occasionName(it.id, lang) ?: it.id

    /** "Today" / "This day", "Tomorrow", or "in 33 days", counted from `from`. */
    fun countdown(from: String, to: String, relativeToToday: Boolean): String {
        val n = daysBetween(from, to)
        return when {
            n == 0 -> if (relativeToToday) t.today else t.thisDay
            n == 1 && relativeToToday -> t.tomorrow
            else -> t.inDays(days(n))
        }
    }

    /** "1d", "36d" or "Tomorrow": the short countdown of glance surfaces. */
    fun countdownShort(from: String, to: String): String {
        val n = daysBetween(from, to)
        return when (n) {
            0 -> t.today
            1 -> t.tomorrow
            else -> t.daysShort(num(n))
        }
    }

    /** The Persian date alone: what glance surfaces show (the system shows the Gregorian one). */
    fun persianLong(iso: String) = long(iso, CalendarKind.PERSIAN)
}

/** The colour of the dot beside an item: the user's events, or cultural occasions. */
const val EVENT_COLOR = 0xFFE8710A
const val OCCASION_COLOR = 0xFF9141AC

fun itemColor(kind: ItemKind) = if (kind == ItemKind.OCCASION) OCCASION_COLOR else EVENT_COLOR

/** The next `days` days from `from` (the core's comingUpDays), each event or occasion once. */
fun EventBook.comingUp(from: String, occasions: Boolean, days: Int = comingUpDays().toInt()): List<Item> {
    val seen = HashSet<String>()
    return upcoming(from, days.toUInt(), occasions).filter { seen.add(it.kind.name + ":" + it.id) }
}
