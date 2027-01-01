package org.gahshomar.app

import android.content.Intent
import android.content.res.Configuration
import android.app.Application
import android.content.Context
import android.os.Bundle
import android.view.View
import androidx.activity.viewModels
import androidx.lifecycle.AndroidViewModel
import org.gahshomar.core.weekdayOf
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.LocalFold
import org.gahshomar.app.ui.TOUR_STEPS
import org.gahshomar.app.ui.Tab
import org.gahshomar.app.ui.rememberFold
import org.gahshomar.core.Lang
import org.gahshomar.shared.Store
import java.util.Locale

/** Keeps the screen state (tab, selected day, open editor) across rotation. */
class StateHolder(app: Application) : AndroidViewModel(app) {
    val state = AppState(Store.get(app))
}

class MainActivity : ComponentActivity() {
    private val holder: StateHolder by viewModels()
    private val state get() = holder.state

    /** The app's language, not the device's, gives the window its direction: dialogs and menus have
     *  windows of their own, which would otherwise draw their first frame the other way round. */
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        // A language chosen in Android's App languages while the app was closed: take it before the direction.
        AppLanguage.fromSystem(base)
        val rtl = Store.get(base).prefs.lang == Lang.FA
        applyOverrideConfiguration(Configuration().apply { setLayoutDirection(Locale.forLanguageTag(if (rtl) "fa" else "en")) })
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val store = Store.get(this)
        // The screen state outlives the activity, and the language may have changed in between.
        state.reloadPrefs()
        // After a rotation the launch intent was handled already.
        if (savedInstanceState == null) handle(intent)
        // The date changes at midnight while the app is open.
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                while (true) { state.refreshToday(); delay(30_000) }
            }
        }
        setContent {
            val s = remember { state }
            val rtl = s.prefs.lang == Lang.FA
            // A new language starts the window again in its direction, as Android's own language setting does.
            LaunchedEffect(rtl) {
                if (rtl != (resources.configuration.layoutDirection == View.LAYOUT_DIRECTION_RTL)) recreate()
            }
            GahshomarTheme(rtl = rtl) {
                CompositionLocalProvider(LocalFold provides rememberFold(this)) { GahshomarApp(s) }
            }
            // A first run opens the guided tour once, after the first frame (so its targets exist).
            LaunchedEffect(Unit) {
                if (store.firstRun && !store.tourSeen && savedInstanceState == null && intent?.action == Intent.ACTION_MAIN) {
                    delay(400); s.tour = TOUR_STEPS.first()
                }
            }
        }
    }

    /**
     * A change of language comes here and does not start the window again by itself (configChanges
     * in the manifest): the app's own copy written to Android at the first start changes nothing on
     * screen, and a restart then once closed the first run's tour before it opened. A language
     * chosen in Android's App languages is taken over here, and the new direction starts the
     * window again once, as a change in the app's settings does (setContent above).
     */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        AppLanguage.fromSystem(this)
        state.reloadPrefs()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    /** App shortcuts, widgets and the tile open the app at a day or a new event. */
    private fun handle(i: Intent?) {
        when (i?.action) {
            ACTION_NEW_EVENT -> { state.tab = Tab.Calendar; state.goToday(); state.newEvent() }
            ACTION_TODAY -> { state.tab = Tab.Calendar; state.goToday() }
            // Other apps can send this: a date the core cannot read is ignored.
            ACTION_DAY -> i.getStringExtra(EXTRA_DAY)?.takeIf { runCatching { weekdayOf(it) }.isSuccess }?.let {
                state.tab = Tab.Calendar
                state.select(it)
            }
        }
    }

    companion object {
        const val ACTION_NEW_EVENT = "org.gahshomar.action.NEW_EVENT"
        const val ACTION_TODAY = "org.gahshomar.action.TODAY"
        const val ACTION_DAY = "org.gahshomar.action.DAY"
        const val EXTRA_DAY = "day"
    }
}
