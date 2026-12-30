package org.gahshomar.app.assistant

import androidx.annotation.RequiresApi
import androidx.appfunctions.AppFunctionDeclaration
import androidx.appfunctions.AppFunctionElementNotFoundException
import androidx.appfunctions.AppFunctionInvalidArgumentException
import androidx.appfunctions.AppFunctionSerializable
import androidx.appfunctions.AppFunctionService
import androidx.appfunctions.AppFunctionServiceEntryPoint
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.CoreException
import org.gahshomar.core.ItemKind
import org.gahshomar.core.YearlyEvent
import org.gahshomar.core.daysBetween
import org.gahshomar.core.fromYmd
import org.gahshomar.core.occasionName
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.today

/** A day in both calendars. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class Day(
    /** The day as an ISO date (yyyy-mm-dd, Gregorian). */
    val isoDate: String,
    /** The weekday, in the app's language. */
    val weekday: String,
    /** The Persian (Solar Hijri, shamsi) date, for example "28 Azar 1405". */
    val persian: String,
    /** The Gregorian date, for example "December 19, 2026". */
    val gregorian: String,
    /** Days from today to this day: 0 today, negative in the past. */
    val daysFromToday: Int,
    /**
     * Only for a day before 1304 (21 March 1925): a sentence, in the app's language, that the
     * Persian date may differ by a day from a document of the time. Say it with the date. Null otherwise.
     */
    val note: String?,
)

/** An event or cultural occasion and its next date. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class Upcoming(
    /** The name of the event or occasion. */
    val title: String,
    /** True for the user's own yearly event, false for a cultural occasion such as Yalda or Nowruz. */
    val isUserEvent: Boolean,
    /** Its next date. */
    val day: Day,
)

/**
 * What Gahshomar can do for an assistant: convert dates between the Persian (Solar Hijri) and
 * Gregorian calendars, count days, and find and add yearly events. Kept apart from the
 * service so it can be tested without the platform.
 */
class Assistant(private val store: Store, private val clock: () -> String = { today() }) {
    private val fmt get() = store.prefs.let { Fmt(it.lang, it.names) }

    fun day(iso: String): Day {
        val f = fmt
        return Day(iso, f.wday(iso), f.long(iso, CalendarKind.PERSIAN), f.long(iso, CalendarKind.GREGORIAN), daysBetween(clock(), iso), f.note(iso))
    }

    fun iso(year: Int, month: Int, day: Int, calendar: String): String {
        val cal = calendarOf(calendar)
        // Up to 32: Khordad 1302 had 32 days. The core says whether the month has the day.
        if (month !in 1..12 || day !in 1..32) throw AppFunctionInvalidArgumentException("Month must be 1 to 12 and day 1 to 32.")
        return try {
            fromYmd(cal, year, month.toUByte(), day.toUByte())
        } catch (e: CoreException) {
            throw AppFunctionInvalidArgumentException("There is no such day in that calendar: $year-$month-$day.")
        }
    }

    fun upcoming(limit: Int): List<Upcoming> {
        val t = clock()
        val p = store.prefs
        return store.book.comingUp(t, p.occasions).take(if (limit <= 0) 5 else limit.coerceAtMost(50)).map { toUpcoming(it) }
    }

    /** Every yearly event happens once within this many days. */
    private val YEAR_DAYS = 366

    fun next(name: String): Upcoming {
        val q = name.trim().lowercase()
        if (q.isEmpty()) throw AppFunctionInvalidArgumentException("Say which event or occasion.")
        // The next one, however far: a whole year, not just what Coming up shows.
        val items = store.book.comingUp(clock(), true, YEAR_DAYS)
        val hit = items.firstOrNull { title(it).lowercase() == q }
            ?: items.firstOrNull { q in title(it).lowercase() }
            ?: items.firstOrNull { it.kind == ItemKind.EVENT && store.book.get(it.id)?.titleEn?.lowercase()?.contains(q) == true }
            ?: items.firstOrNull { it.kind == ItemKind.OCCASION && occasionName(it.id, org.gahshomar.core.Lang.EN)?.lowercase()?.contains(q) == true }
            ?: throw AppFunctionElementNotFoundException("No event or occasion called \"$name\" in Gahshomar.")
        return toUpcoming(hit)
    }

    fun add(title: String, persianMonth: Int, persianDay: Int, startYear: Int): Upcoming {
        if (title.isBlank()) throw AppFunctionInvalidArgumentException("The event needs a title.")
        if (persianMonth !in 1..12 || persianDay !in 1..31) throw AppFunctionInvalidArgumentException("Persian month must be 1 to 12 and day 1 to 31.")
        // An assistant may retry a call: the same event twice is saved once.
        store.book.events().firstOrNull {
            it.calendar == CalendarKind.PERSIAN && it.title == title.trim() &&
                it.month.toInt() == persianMonth && it.day.toInt() == persianDay
        }?.let { return byId(it.id) }
        val e = YearlyEvent(
            id = "a" + java.util.UUID.randomUUID().toString().replace("-", "").take(12),
            title = title.trim(), titleEn = null, calendar = CalendarKind.PERSIAN,
            month = persianMonth.toUByte(), day = persianDay.toUByte(),
            year = startYear.takeIf { it > 0 }, alarm = 1, note = "", sample = false,
        )
        store.upsert(e)?.let { throw AppFunctionInvalidArgumentException("Gahshomar cannot save that event: $it.") }
        return byId(e.id)
    }

    private fun byId(id: String) = toUpcoming(store.book.comingUp(clock(), true, YEAR_DAYS).first { it.kind == ItemKind.EVENT && it.id == id })

    private fun title(it: org.gahshomar.core.Item) = fmt.itemTitle(it, store.book)
    private fun toUpcoming(it: org.gahshomar.core.Item) = Upcoming(title(it), it.kind == ItemKind.EVENT, day(it.date))

    private fun calendarOf(s: String): CalendarKind = when (s.trim().lowercase()) {
        "persian", "shamsi", "jalali", "solar hijri", "solarhijri", "iranian", "afghan", "شمسی", "خورشیدی" -> CalendarKind.PERSIAN
        "gregorian", "miladi", "western", "christian", "میلادی", "" -> CalendarKind.GREGORIAN
        else -> throw AppFunctionInvalidArgumentException("Calendar must be \"persian\" or \"gregorian\".")
    }
}

/** Gahshomar's functions for assistants such as Gemini (Android 16 and later). */
@RequiresApi(36)
@AppFunctionServiceEntryPoint(
    serviceName = "GahshomarAppFunctionService",
    appFunctionXmlFileName = "gahshomar_app_functions",
)
abstract class AssistantService : AppFunctionService() {
    private val a by lazy { Assistant(Store.get(this)) }

    /**
     * Converts a date between the Persian (Solar Hijri, shamsi, Jalali) and Gregorian calendars,
     * and says how many days it is from today.
     *
     * @param year The year in the given calendar, for example 1405 (Persian) or 2026 (Gregorian).
     * @param month The month, 1 to 12. Persian months: 1 Farvardin, 2 Ordibehesht, 3 Khordad, 4 Tir,
     *   5 Mordad, 6 Shahrivar, 7 Mehr, 8 Aban, 9 Azar, 10 Dey, 11 Bahman, 12 Esfand.
     * @param day The day of the month.
     * @param calendar The calendar of the date given: "persian" or "gregorian".
     * @return The same day in both calendars.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun convertDate(year: Int, month: Int, day: Int, calendar: String): Day =
        withContext(Dispatchers.Default) { a.day(a.iso(year, month, day, calendar)) }

    /**
     * Today's date in the Persian (Solar Hijri) and Gregorian calendars.
     *
     * @return Today in both calendars.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun today(): Day = withContext(Dispatchers.Default) { a.day(org.gahshomar.shared.today()) }

    /**
     * Finds when the user's yearly event (a birthday, anniversary or memorial they keep in
     * Gahshomar) or a Persian cultural occasion (Nowruz, Yalda, Chaharshanbe Suri, Sizdah Bedar,
     * Mehregan and others) next comes, and how many days away it is.
     *
     * @param name The name of the event or occasion, for example "Nowruz" or "Sara's birthday".
     * @return The event or occasion with its next date.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun nextOccurrence(name: String): Upcoming = withContext(Dispatchers.Default) { a.next(name) }

    /**
     * Lists what is coming up: the user's yearly events and, if they show them, cultural
     * occasions, soonest first.
     *
     * @param limit How many to list; 5 when not given.
     * @return The coming events and occasions with their dates.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun comingUp(limit: Int = 5): List<Upcoming> = withContext(Dispatchers.Default) { a.upcoming(limit) }

    /**
     * Adds a yearly event that repeats on a Persian (Solar Hijri) date, such as a birthday
     * on 28 Azar. The user can export it to their calendar app from Gahshomar later.
     *
     * @param title What the event is, for example "Maman's birthday".
     * @param persianMonth The Persian month, 1 (Farvardin) to 12 (Esfand).
     * @param persianDay The day of the Persian month, 1 to 31.
     * @param startYear The Persian year it began (for counting years), or 0 if not known.
     * @return The new event with its next date.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun addYearlyEvent(title: String, persianMonth: Int, persianDay: Int, startYear: Int = 0): Upcoming =
        withContext(Dispatchers.Default) { a.add(title, persianMonth, persianDay, startYear) }
}
