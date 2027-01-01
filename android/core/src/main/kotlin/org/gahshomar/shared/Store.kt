package org.gahshomar.shared

import android.content.Context
import android.content.SharedPreferences
import android.os.LocaleList
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.CoreException
import org.gahshomar.core.EventBook
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.Weekday
import org.gahshomar.core.YearlyEvent
import org.gahshomar.core.weekdayOf
import java.time.LocalDate

/** The user's choices. `week` is the first day of the week. */
data class Prefs(
    val lang: Lang,
    val calendar: CalendarKind,
    val occasions: Boolean,
    val week: Weekday,
    val names: MonthNames,
)

/** The language and month names a first run opens in, from the device's languages:
 *  Persian for fa and prs (Dari), Afghan month names for Dari and fa-AF; else English. */
fun detectLang(tags: List<String>): Pair<Lang, MonthNames> {
    for (tag in tags) {
        val parts = tag.lowercase().split('-', '_')
        val base = parts[0]
        val region = parts.drop(1).firstOrNull { it.length == 2 || (it.length == 3 && it.all(Char::isDigit)) }
        if (base == "prs") return Lang.FA to MonthNames.AFGHAN
        if (base == "fa" || base == "per") return Lang.FA to if (region == "af") MonthNames.AFGHAN else MonthNames.IRANIAN
        if (base == "en") return Lang.EN to MonthNames.IRANIAN
    }
    return Lang.EN to MonthNames.IRANIAN
}

/** Each language's own calendar and first day of the week. */
fun mainCalendar(lang: Lang) = if (lang == Lang.FA) CalendarKind.PERSIAN else CalendarKind.GREGORIAN
fun defaultWeek(lang: Lang) = if (lang == Lang.FA) Weekday.SATURDAY else Weekday.MONDAY

/** A new language brings its calendar and first day of the week; the month names stay. */
fun Prefs.withLang(lang: Lang) = copy(lang = lang, calendar = mainCalendar(lang), week = defaultWeek(lang))

/** Today's ISO date. Tests set [clock] to a fixed day. */
fun today(): String = clock()
var clock: () -> String = { LocalDate.now().toString() }

/**
 * Everything the apps keep: events (in the core's JSON), preferences and pinned dates, in one
 * SharedPreferences file. Widgets, tiles and the watch read the same store. `rev` changes after
 * every change, so screens can recompose.
 */
class Store private constructor(private val sp: SharedPreferences, deviceTags: () -> List<String>) {
    val book: EventBook
    private val _rev = MutableStateFlow(0)
    val rev: StateFlow<Int> = _rev

    /** True on the first run of the app (no events saved yet): the tour opens once. */
    val firstRun: Boolean

    init {
        val json = sp.getString(K_EVENTS, null)
        firstRun = json == null
        book = if (json == null) {
            EventBook.withWelcome(today()).also { sp.edit().putString(K_EVENTS, it.toJson()).apply() }
        } else {
            try {
                EventBook.fromJson(json)
            } catch (e: CoreException) {
                // Keep what could not be read, then start empty rather than lose it on the next save.
                EventBook().also {
                    sp.edit().putString(K_EVENTS + ".unreadable." + System.currentTimeMillis(), json)
                        .putString(K_EVENTS, it.toJson()).apply()
                }
            }
        }
        if (!sp.contains(K_LANG)) {
            val (lang, names) = detectLang(deviceTags())
            sp.edit().putString(K_LANG, lang.name).putString(K_NAMES, names.name).apply()
        }
        val saved = sp.getString(K_PINS, null)
        if (saved == null) {
            // Saved at once: worked out again at every start, "today" would be another day tomorrow.
            writePins(listOf(today()))
        } else {
            // A saved pin that is not a date the app has (one pinned before it stopped at the days
            // it has in both calendars, say) is left out alone, and the saved list is copied first.
            val days = saved.split(',').filter { it.isNotBlank() }
            val good = days.filter { d -> runCatching { weekdayOf(d) }.isSuccess }
            if (good.size < days.size) {
                sp.edit().putString(K_PINS + ".unreadable." + System.currentTimeMillis(), saved).apply()
                writePins(good)
            }
        }
    }

    var prefs: Prefs
        get() {
            val lang = enumOr(sp.getString(K_LANG, null), Lang.EN)
            return Prefs(
                lang = lang,
                calendar = enumOr(sp.getString(K_CAL, null), mainCalendar(lang)),
                occasions = sp.getBoolean(K_OCC, true),
                week = enumOr(sp.getString(K_WEEK, null), defaultWeek(lang)),
                names = enumOr(sp.getString(K_NAMES, null), MonthNames.IRANIAN),
            )
        }
        set(p) {
            sp.edit()
                .putString(K_LANG, p.lang.name)
                .putString(K_CAL, p.calendar.name)
                .putBoolean(K_OCC, p.occasions)
                .putString(K_WEEK, p.week.name)
                .putString(K_NAMES, p.names.name)
                .apply()
            changed()
        }

    /** Pinned dates in the user's order. A first run starts with only today. */
    var pins: List<String>
        get() = sp.getString(K_PINS, "")!!.split(',').filter { it.isNotBlank() }
        set(v) {
            writePins(v)
            changed()
        }

    private fun writePins(v: List<String>) = sp.edit().putString(K_PINS, v.joinToString(",")).apply()

    fun togglePin(day: String) {
        val p = pins
        pins = if (day in p) p - day else p + day
    }

    var tourSeen: Boolean
        get() = sp.getBoolean(K_TOUR, false)
        set(v) = sp.edit().putBoolean(K_TOUR, v).apply()

    /** Width of the side column on big screens, in dp; 0 for the default. */
    var sideWidth: Float
        get() = sp.getFloat(K_SIDE, 0f)
        set(v) = sp.edit().putFloat(K_SIDE, v).apply()

    /** The month pane's width (dp) in the three-pane layout; 0 = default. */
    var monthWidth: Float
        get() = sp.getFloat(K_MONTH, 0f)
        set(v) = sp.edit().putFloat(K_MONTH, v).apply()

    /** Saves the events after a change to the book. */
    fun saveEvents() {
        sp.edit().putString(K_EVENTS, book.toJson()).apply()
        changed()
    }

    fun upsert(e: YearlyEvent) = book.upsert(e, today()).also { if (it == null) saveEvents() }

    fun remove(id: String) {
        if (book.remove(id)) saveEvents()
    }

    /** Replaces the events with the ones from the watch's phone (used on the watch only). */
    fun replaceEvents(json: String) {
        // Check the whole set on a scratch book first; the old events stay unless all are good.
        val incoming = EventBook.fromJson(json)
        val events = incoming.events()
        incoming.destroy()
        val check = EventBook()
        val bad = events.firstNotNullOfOrNull { check.upsert(it, today()) }
        check.destroy()
        if (bad != null) throw IllegalArgumentException("event from phone rejected: $bad")
        book.events().forEach { book.remove(it.id) }
        events.forEach { book.upsert(it, today()) }
        saveEvents()
    }

    /** The yearly events that were added to the phone's calendar, so that one deleted here can be taken out there. */
    var inCalendar: Set<String>
        get() = sp.getStringSet(K_IN_CALENDAR, emptySet())!!.toSet()
        set(v) = sp.edit().putStringSet(K_IN_CALENDAR, v).apply()

    private fun changed() {
        _rev.value += 1
        listeners.forEach { it() }
    }

    private val listeners = mutableListOf<() -> Unit>()

    /** Called after every change, for widgets, tiles and the watch. */
    fun onChange(l: () -> Unit) {
        listeners += l
    }

    companion object {
        private const val K_EVENTS = "events"
        private const val K_LANG = "lang"
        private const val K_CAL = "calendar"
        private const val K_OCC = "occasions"
        private const val K_WEEK = "week"
        private const val K_NAMES = "names"
        private const val K_PINS = "pins"
        private const val K_IN_CALENDAR = "inCalendar"
        private const val K_TOUR = "tourSeen"
        private const val K_SIDE = "sideWidth"
        private const val K_MONTH = "monthWidth"

        @Volatile private var instance: Store? = null

        fun get(context: Context): Store = instance ?: synchronized(this) {
            instance ?: Store(
                context.applicationContext.getSharedPreferences("gahshomar", Context.MODE_PRIVATE),
            ) { LocaleList.getDefault().toLanguageTags().split(',') }.also { instance = it }
        }

        /** For tests: a store on the given preferences. */
        fun forTest(sp: SharedPreferences, tags: List<String>) = Store(sp) { tags }.also { instance = it }

        private inline fun <reified T : Enum<T>> enumOr(s: String?, d: T): T =
            s?.let { runCatching { enumValueOf<T>(it) }.getOrNull() } ?: d
    }
}
