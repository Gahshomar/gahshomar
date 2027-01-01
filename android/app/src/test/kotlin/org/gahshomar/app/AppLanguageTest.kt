package org.gahshomar.app

import android.app.LocaleManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.ActivityInfo
import android.os.LocaleList
import android.view.View
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ApplicationProvider
import org.gahshomar.app.ui.TOUR_STEPS
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.Weekday
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.strings
import org.gahshomar.shared.withLang
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private fun app() = ApplicationProvider.getApplicationContext<GahshomarApplication>()
private fun system() = app().getSystemService(LocaleManager::class.java)

/** What Android's App languages screen shows for the app ("" for "System default"). */
private fun systemChoice() = system().applicationLocales.toLanguageTags()
private fun chooseInSystem(tags: String) { system().applicationLocales = LocaleList.forLanguageTags(tags) }

/** The app's start with this store: the store is there before anything else reads it. (The test
 *  runner has started the app once already, on another store, so each test sets the system's choice.) */
private fun start(store: Store): Store {
    assertEquals(store, Store.get(app()))
    app().onCreate()
    return store
}

/** A first start on a phone with these languages. */
private fun firstStart(vararg phone: String): Store {
    val sp = app().getSharedPreferences("test-" + System.nanoTime(), Context.MODE_PRIVATE)
    return start(Store.forTest(sp, phone.toList()))
}

/** The language in the app's settings and Android's App languages screen are one choice (Android 13+). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AppLanguageTest {
    @Test fun aChoiceInTheSystemIsTakenOverLikeOneInTheApp() {
        val s = testState(Lang.EN).store
        s.prefs = s.prefs.copy(names = MonthNames.AFGHAN, occasions = false)
        chooseInSystem("fa")
        var told = 0
        s.onChange { told++ }
        start(s)
        // The language with its calendar and week; the month names and the rest stay.
        assertEquals(Prefs(Lang.FA, CalendarKind.PERSIAN, false, Weekday.SATURDAY, MonthNames.AFGHAN), s.prefs)
        assertEquals("fa", systemChoice())
        assertEquals("widgets, tile and watch are told once", 1, told)
        // The same as the change in the app's settings.
        val inApp = testState(Lang.EN)
        inApp.updatePrefs(inApp.prefs.copy(names = MonthNames.AFGHAN, occasions = false))
        inApp.updatePrefs(inApp.prefs.withLang(Lang.FA))
        assertEquals(inApp.store.prefs, s.prefs)
    }

    @Test fun aChoiceInTheSystemReachesTheRunningApp() {
        chooseInSystem("")
        val s = start(testState(Lang.FA).store)
        assertEquals("fa", systemChoice())
        var told = 0
        s.onChange { told++ }
        chooseInSystem("en")
        app().onConfigurationChanged(app().resources.configuration)
        assertEquals(Prefs(Lang.EN, CalendarKind.GREGORIAN, true, Weekday.MONDAY, MonthNames.IRANIAN), s.prefs)
        assertEquals("en", systemChoice())
        assertEquals(1, told)
        // Nothing more to do: no change goes round between the two.
        app().onConfigurationChanged(app().resources.configuration)
        assertEquals(1, told)
    }

    @Test fun aChangeInTheAppReachesTheSystem() {
        chooseInSystem("")
        val state = testState(Lang.FA)
        start(state.store)
        assertEquals("fa", systemChoice())
        state.updatePrefs(state.prefs.withLang(Lang.EN))
        assertEquals("en", systemChoice())
        state.updatePrefs(state.prefs.withLang(Lang.FA))
        assertEquals("fa", systemChoice())
        // Another setting leaves it alone.
        state.updatePrefs(state.prefs.copy(occasions = false))
        assertEquals("fa", systemChoice())
    }

    @Test fun systemDefaultKeepsTheChoiceAndShowsIt() {
        val s = testState(Lang.FA).store
        val before = s.prefs
        var told = 0
        s.onChange { told++ }
        chooseInSystem("")
        start(s)
        assertEquals(before, s.prefs)
        assertEquals("fa", systemChoice())
        // "System default" chosen later, while the app runs.
        chooseInSystem("")
        app().onConfigurationChanged(app().resources.configuration)
        assertEquals(before, s.prefs)
        assertEquals("fa", systemChoice())
        // A language the app does not have is no choice either.
        chooseInSystem("de")
        app().onConfigurationChanged(app().resources.configuration)
        assertEquals(before, s.prefs)
        assertEquals("fa", systemChoice())
        assertEquals(0, told)
    }

    @Test fun firstStartFollowsThePhone() {
        chooseInSystem("")
        firstStart("fa-IR").let {
            assertEquals(Prefs(Lang.FA, CalendarKind.PERSIAN, true, Weekday.SATURDAY, MonthNames.IRANIAN), it.prefs)
            assertEquals("fa", systemChoice())
        }
        chooseInSystem("")
        firstStart("fa-AF", "en-US").let {
            assertEquals(Lang.FA to MonthNames.AFGHAN, it.prefs.lang to it.prefs.names)
            assertEquals("fa", systemChoice())
        }
        chooseInSystem("")
        firstStart("de-CH").let {
            assertEquals(Prefs(Lang.EN, CalendarKind.GREGORIAN, true, Weekday.MONDAY, MonthNames.IRANIAN), it.prefs)
            assertEquals("en", systemChoice())
        }
    }

    /** Chosen in App languages before the app was ever opened: Android puts it first in the phone's list. */
    @Test fun firstStartWithAChoiceInTheSystem() {
        chooseInSystem("fa")
        val s = firstStart("fa", "en-US")
        assertEquals(Lang.FA, s.prefs.lang)
        assertEquals("fa", systemChoice())
    }
}

/** Before Android 13 there is no App languages screen: the setting in the app is all there is. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31])
class AppLanguageOlderAndroidTest {
    @Test fun onlyTheSettingInTheApp() {
        assertNull(app().getSystemService("locale"))
        val state = testState(Lang.EN)
        start(state.store)
        assertEquals(Lang.EN, state.store.prefs.lang)
        state.updatePrefs(state.prefs.withLang(Lang.FA))
        app().onConfigurationChanged(app().resources.configuration)
        assertEquals(Prefs(Lang.FA, CalendarKind.PERSIAN, true, Weekday.SATURDAY, MonthNames.IRANIAN), state.store.prefs)
        assertEquals(Lang.FA to MonthNames.IRANIAN, firstStart("fa-IR").prefs.let { it.lang to it.names })
        assertEquals(Lang.EN, firstStart("de-CH").prefs.lang)
    }
}

/** The real activity: the English app, then Persian is chosen in Android's App languages. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "en-" + PHONE)
class AppLanguageActivityTest {
    init {
        val s = Store.get(app())
        s.tourSeen = true
        s.prefs = Prefs(Lang.EN, CalendarKind.GREGORIAN, true, Weekday.MONDAY, MonthNames.IRANIAN)
        chooseInSystem("fa")
    }
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    private fun state() = ViewModelProvider(rule.activity)[StateHolder::class.java].state
    private val persian = Prefs(Lang.FA, CalendarKind.PERSIAN, true, Weekday.SATURDAY, MonthNames.IRANIAN)
    private val english = Prefs(Lang.EN, CalendarKind.GREGORIAN, true, Weekday.MONDAY, MonthNames.IRANIAN)

    @Test fun theAppOpensInTheSystemsChoice() {
        assertEquals(persian, Store.get(app()).prefs)
        assertEquals(persian, state().prefs)
        assertEquals(View.LAYOUT_DIRECTION_RTL, rule.activity.resources.configuration.layoutDirection)
        rule.onNodeWithText(strings(Lang.FA).pinnedTab).assertExists()
        rule.onNodeWithText(strings(Lang.EN).pinnedTab).assertDoesNotExist()
    }

    /** Android starts the activity again after a choice in App languages; the screen state is kept. */
    @Test fun aChoiceWhileOpenTurnsTheApp() {
        rule.runOnIdle { state().settings = true }
        chooseInSystem("en")
        rule.activityRule.scenario.recreate()
        rule.waitForIdle()
        assertEquals(english, Store.get(app()).prefs)
        assertEquals(english, state().prefs)
        assertEquals("Settings stays open", true, state().settings)
        assertEquals(View.LAYOUT_DIRECTION_LTR, rule.activity.resources.configuration.layoutDirection)
        rule.onNodeWithText(strings(Lang.EN).language).assertExists()
    }

    /**
     * On a phone Android does not start the window again for a language (configChanges in the
     * manifest): the app's own copy written at the first start changes nothing on screen, and a
     * restart then closed the first run's tour before it opened (seen on an emulator, 3 first
     * starts of 8 on a Persian phone).
     */
    @Test fun androidLeavesTheWindowOpenForALanguage() {
        val info = app().packageManager.getActivityInfo(ComponentName(app(), MainActivity::class.java), 0)
        val language = ActivityInfo.CONFIG_LOCALE or ActivityInfo.CONFIG_LAYOUT_DIRECTION
        assertEquals(language, info.configChanges and language)
    }

    /** So the choice in App languages comes to the open window itself, which takes it over and turns once. */
    @Test fun aChoiceWhileOpenComesToTheWindow() {
        rule.runOnIdle { state().settings = true }
        chooseInSystem("en")
        rule.runOnIdle { rule.activity.onConfigurationChanged(rule.activity.resources.configuration) }
        rule.waitForIdle()
        assertEquals(english, Store.get(app()).prefs)
        assertEquals(english, state().prefs)
        assertEquals("Settings stays open", true, state().settings)
        assertEquals(View.LAYOUT_DIRECTION_LTR, rule.activity.resources.configuration.layoutDirection)
        rule.onNodeWithText(strings(Lang.EN).language).assertExists()
    }

    /** The app's own language coming back from Android (the first start, "System default") changes nothing. */
    @Test fun theAppsOwnLanguageComingBackChangesNothing() {
        val before = rule.activity
        rule.runOnIdle { state().tour = TOUR_STEPS.first() }
        chooseInSystem("")
        rule.runOnIdle { before.onConfigurationChanged(before.resources.configuration) }
        rule.waitForIdle()
        assertEquals("fa", systemChoice())
        assertEquals(persian, state().prefs)
        assertEquals("the window was not started again", false, before.isDestroyed)
        assertEquals("the tour stays open", TOUR_STEPS.first(), state().tour)
    }

    @Test fun theSettingInTheAppReachesTheSystem() {
        rule.runOnIdle { state().settings = true }
        rule.onNodeWithText(strings(Lang.FA).language).performClick()
        rule.onNodeWithText("English").performClick()
        rule.waitForIdle()
        assertEquals(english, Store.get(app()).prefs)
        assertEquals("en", systemChoice())
        assertEquals(View.LAYOUT_DIRECTION_LTR, rule.activity.resources.configuration.layoutDirection)
    }
}
