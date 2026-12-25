package org.gahshomar.app

import android.Manifest
import android.content.ContentProvider
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Looper
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.ExperimentalRoborazziApi
import com.github.takahirom.roborazzi.captureScreenRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.IcsOptions
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The phone's calendar storage, as far as the app uses it: the real tables' columns in an empty database.
 *  PhoneCalendarDeviceTest does the same against Android's own on the emulator. */
class FakeCalendars : ContentProvider() {
    lateinit var db: SQLiteDatabase

    override fun onCreate(): Boolean {
        db = SQLiteDatabase.create(null)
        db.execSQL("CREATE TABLE calendars (_id INTEGER PRIMARY KEY, calendar_displayName TEXT, account_name TEXT, account_type TEXT, calendar_color INTEGER, calendar_access_level INTEGER, sync_events INTEGER, isPrimary INTEGER)")
        db.execSQL("CREATE TABLE events (_id INTEGER PRIMARY KEY, calendar_id INTEGER, title TEXT, description TEXT, dtstart INTEGER, dtend INTEGER, eventTimezone TEXT, allDay INTEGER, availability INTEGER, customAppPackage TEXT, customAppUri TEXT, deleted INTEGER DEFAULT 0)")
        db.execSQL("CREATE TABLE reminders (_id INTEGER PRIMARY KEY, event_id INTEGER, minutes INTEGER, method INTEGER)")
        return true
    }

    private fun table(uri: Uri) = uri.pathSegments[0]
    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, order: String?): Cursor =
        db.query(table(uri), projection, selection, args, null, null, order)
    override fun insert(uri: Uri, values: ContentValues?): Uri = ContentUris.withAppendedId(uri, db.insertOrThrow(table(uri), null, values))
    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int = db.delete(table(uri), "_id = ?", arrayOf(uri.lastPathSegment))
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?) = error("not used")
    override fun getType(uri: Uri): String? = null
}

/** Rule events-into-the-phones-calendar: the dates arrive once, a second time replaces them, and nothing else is touched. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class PhoneCalendarTest {
    @get:Rule val rule = createComposeRule()
    private lateinit var fake: FakeCalendars
    private lateinit var phone: PhoneCalendars

    @Before fun calendars() {
        fake = Robolectric.setupContentProvider(FakeCalendars::class.java, "com.android.calendar")
        phone = PhoneCalendars(ApplicationProvider.getApplicationContext<Context>().contentResolver)
        calendar(1, "Holidays", "sara@example.com", "com.google", 200, 1, 0)
        calendar(2, "Work", "sara@example.com", "com.google", 700, 1, 0)
        calendar(3, "sara@example.com", "sara@example.com", "com.google", 700, 1, 1)
        calendar(4, "Not on this phone", "old@example.com", "com.google", 700, 0, 0)
        calendar(5, "Phone", "Phone", "LOCAL", 700, 0, 0)
    }

    private fun calendar(id: Int, name: String, account: String, type: String, access: Int, sync: Int, primary: Int) = fake.db.execSQL(
        "INSERT INTO calendars VALUES (?, ?, ?, ?, ?, ?, ?, ?)", arrayOf<Any>(id, name, account, type, 0xFF3F7DD8.toInt() + id * 40, access, sync, primary),
    )

    private fun opts(years: Int = 5, reminders: Boolean = true) = IcsOptions(TODAY, years.toUInt(), reminders, Lang.EN, MonthNames.IRANIAN, "20261218T000000Z")
    private fun AppState.dates(ids: List<String>, o: IcsOptions = opts()) = store.book.calendarDates(ids, o)

    /** (title, ISO day, reminder) of every event in [calendar]. */
    private fun held(calendar: Int = 3): List<Triple<String, String, Int?>> {
        val out = mutableListOf<Triple<String, String, Int?>>()
        fake.db.rawQuery("SELECT title, dtstart, (SELECT minutes FROM reminders r WHERE r.event_id = e._id) FROM events e WHERE calendar_id = $calendar ORDER BY dtstart, title", null).use { c ->
            while (c.moveToNext()) out += Triple(c.getString(0), java.time.LocalDate.ofEpochDay(c.getLong(1) / 86_400_000).toString(), if (c.isNull(2)) null else c.getInt(2))
        }
        return out
    }

    @Test fun onlyCalendarsThatCanBeWrittenTo() = assertEquals(listOf(3L, 2L, 5L), phone.writable().map { it.id })

    @Test fun datesArriveOnce() {
        val s = testState(Lang.EN)
        val dates = s.dates(listOf("s1", "s2"))
        assertEquals(PhoneCalendars.Added(dates.size, dates.size), phone.add(3, setOf("s1", "s2"), emptySet(), TODAY, dates))
        val first = held()
        // Sara's birthday is 28 Azar: tomorrow, with a reminder at 9:00 the day before.
        assertEquals(Triple("Sara's birthday (34 years)", "2026-12-19", 15 * 60), first.first())
        assertEquals(dates.map { it.title to it.date }.toSet(), first.map { it.first to it.second }.toSet())
        assertEquals(PhoneCalendars.Added(dates.size, 0), phone.add(3, setOf("s1", "s2"), emptySet(), TODAY, dates))
        assertEquals(first, held())
    }

    @Test fun changedEventsAreReplacedAndTheRestStays() {
        val s = testState(Lang.EN)
        phone.add(3, setOf("s1", "s2"), emptySet(), TODAY, s.dates(listOf("s1", "s2")))
fake.db.execSQL("INSERT INTO events (calendar_id, title, description, dtstart, allDay) VALUES (2, 'Dentist', '', ${java.time.LocalDate.parse("2026-12-19").toEpochDay() * 86_400_000}, 1)")
        fake.db.execSQL("INSERT INTO events (calendar_id, title, description, dtstart, allDay) VALUES (3, 'Dentist', '', ${java.time.LocalDate.parse("2026-12-19").toEpochDay() * 86_400_000}, 1)")
        val wedding = held().filter { "Wedding" in it.first }
        val other = held(2)
        // Another name, another day, and a reminder on the day itself.
        s.store.upsert(s.store.book.get("s1")!!.copy(title = "Sara", titleEn = "Sara", day = 29u, alarm = 0))
        phone.add(3, setOf("s1"), emptySet(), TODAY, s.dates(listOf("s1")))
        val now = held()
        assertTrue(now.none { "Sara's birthday" in it.first })
        assertEquals(Triple("Sara (34 years)", "2026-12-20", -9 * 60), now.first { "Sara" in it.first })
        assertEquals(wedding, now.filter { "Wedding" in it.first })
        assertEquals(1, now.count { it.first == "Dentist" })
        assertEquals(other, held(2))
    }

    @Test fun anotherCalendarMovesThemAndDeletedOnesGo() {
        val s = testState(Lang.EN)
        phone.add(3, setOf("s1", "s2", "s3"), emptySet(), TODAY, s.dates(listOf("s1", "s2", "s3")))
        phone.add(2, setOf("s1"), setOf("s3"), TODAY, s.dates(listOf("s1")))
        assertEquals(s.dates(listOf("s1")).map { it.title }, held(2).map { it.first })
        // Left out this time, not deleted: it stays where it was.
        assertEquals(s.dates(listOf("s2")).map { it.title }, held(3).map { it.first })
    }

    /** Days gone by stay in the calendar when the event is added again a year later. */
    @Test fun pastDatesStay() {
        val s = testState(Lang.EN)
        phone.add(3, setOf("s1"), emptySet(), TODAY, s.dates(listOf("s1")))
        val later = opts().copy(from = "2027-12-25")
        phone.add(3, setOf("s1"), emptySet(), "2027-12-25", s.dates(listOf("s1"), later))
        assertEquals(listOf("2026-12-19", "2027-12-19"), held().map { it.second }.filter { it < "2027-12-25" })
        assertEquals(2 + 5, held().size)
    }

    @Test fun fewerYearsAndNoReminders() {
        val s = testState(Lang.EN)
        phone.add(3, setOf("s1"), emptySet(), TODAY, s.dates(listOf("s1"), opts(years = 20)))
        val five = s.dates(listOf("s1"), opts(years = 5, reminders = false))
        phone.add(3, setOf("s1"), emptySet(), TODAY, five)
        assertEquals(five.map { Triple(it.title, it.date, null) }, held())
    }

    @Test fun datesImportedFromTheFileAreNotAddedAgain() {
        val s = testState(Lang.EN)
        val dates = s.dates(listOf("s1"))
        val d = dates.first()
        fake.db.execSQL("INSERT INTO events (calendar_id, title, description, dtstart, allDay) VALUES (3, ?, ?, ?, 1)", arrayOf<Any>(d.title, d.description, java.time.LocalDate.parse(d.date).toEpochDay() * 86_400_000))
        assertEquals(dates.size - 1, phone.add(3, setOf("s1"), emptySet(), TODAY, dates).written)
        assertEquals(dates.size, held().size)
    }

    @Test fun datesImportedInTheOtherLanguageAreNotAddedAgain() {
        val s = testState(Lang.EN)
        val dates = s.dates(listOf("s1"))
        val persian = s.dates(listOf("s1"), opts().copy(lang = Lang.FA))
        assertTrue(dates.first().title != persian.first().title)
        for (d in persian) fake.db.execSQL("INSERT INTO events (calendar_id, title, description, dtstart, allDay) VALUES (3, ?, ?, ?, 1)", arrayOf<Any>(d.title, d.description, java.time.LocalDate.parse(d.date).toEpochDay() * 86_400_000))
        assertEquals(0, phone.add(3, setOf("s1"), emptySet(), TODAY, dates, persian).written)
        assertEquals(dates.size, held().size)
    }

    /** From the button to the calendar, with the pictures for the review. */
    @OptIn(ExperimentalRoborazziApi::class)
    private fun flow(lang: Lang, dark: Boolean) {
        shadowOf(ApplicationProvider.getApplicationContext<android.app.Application>()).grantPermissions(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
        val s = testState(lang)
        s.store.tourSeen = true
        s.exporting = true
        val t = s.fmt.t
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.onNodeWithTag("addDates").performClick()
        rule.waitUntil(5_000) { rule.onAllNodes(androidx.compose.ui.test.hasText(t.whichCalendar)).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText("Work").performClick()
        rule.waitForIdle()
        captureScreenRoboImage("build/screenshots/phone-export-which-${lang.name.lowercase()}.png")
        rule.onNodeWithTag("addNow").performClick()
        rule.waitUntil(10_000) { rule.waitForIdle(); !s.exporting }
        rule.waitForIdle()
        captureScreenRoboImage("build/screenshots/phone-export-added-${lang.name.lowercase()}.png")
        assertEquals(5 * 20, held(2).size)
        assertTrue(held(3).isEmpty())
        assertEquals(setOf("s1", "s2", "s3", "s4", "s5"), s.store.inCalendar)
    }

    @Test fun flowEn() = flow(Lang.EN, false)
    @Test fun flowFa() = flow(Lang.FA, true)

    /** The calendar answers from a background thread; what it changes on screen must happen on the main one. A window closed
     *  from another thread stops the app ("removeObserver must be called on the main thread", run 51752476364). */
    @Test fun screenChangesOnTheMainThread() {
        shadowOf(ApplicationProvider.getApplicationContext<android.app.Application>()).grantPermissions(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
        val s = testState(Lang.EN)
        s.store.tourSeen = true
        s.exporting = true
        rule.setContent { GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) } }
        val elsewhere = java.util.concurrent.ConcurrentLinkedQueue<String>()
        val watch = Snapshot.registerGlobalWriteObserver { if (Looper.myLooper() != Looper.getMainLooper()) elsewhere += "$it on ${Thread.currentThread().name}" }
        try {
            rule.onNodeWithTag("addDates").performClick()
            rule.waitUntil(5_000) { rule.onAllNodes(androidx.compose.ui.test.hasText(s.fmt.t.whichCalendar)).fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("addNow").performClick()
            rule.waitUntil(10_000) { rule.waitForIdle(); !s.exporting }
            rule.waitForIdle()
        } finally {
            watch.dispose()
        }
        assertEquals(emptyList<String>(), elsewhere.toList())
    }

    /** Without calendar access the app says so, and offers the settings. */
    @Test fun refused() {
        val s = testState(Lang.EN)
        s.exporting = true
        val registry = object : androidx.activity.result.ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: androidx.activity.result.contract.ActivityResultContract<I, O>, input: I, options: androidx.core.app.ActivityOptionsCompat?) {
                @Suppress("UNCHECKED_CAST")
                dispatchResult(requestCode, (input as Array<String>).associateWith { false } as O)
            }
        }
        val owner = object : androidx.activity.result.ActivityResultRegistryOwner {
            override val activityResultRegistry = registry
        }
        rule.setContent {
            androidx.compose.runtime.CompositionLocalProvider(androidx.activity.compose.LocalActivityResultRegistryOwner provides owner) {
                GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) }
            }
        }
        rule.onNodeWithTag("addDates").performClick()
        rule.waitForIdle()
        rule.onNodeWithText(s.fmt.t.calendarNotAllowed).assertExists()
        rule.onNodeWithText(s.fmt.t.openSettings).assertExists()
        captureRefused()
        assertFalse(held(3).isNotEmpty())
    }

    @OptIn(ExperimentalRoborazziApi::class)
    private fun captureRefused() = captureScreenRoboImage("build/screenshots/phone-export-refused-en.png")
}
