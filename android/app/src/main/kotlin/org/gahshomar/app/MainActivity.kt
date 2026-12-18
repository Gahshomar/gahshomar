package org.gahshomar.app

import android.content.Intent
import android.app.Application
import android.os.Bundle
import androidx.activity.viewModels
import androidx.lifecycle.AndroidViewModel
import org.gahshomar.core.weekdayOf
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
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
import org.gahshomar.app.ui.TOUR_STEPS
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.Lang
import org.gahshomar.shared.Store

/** Keeps the screen state (tab, selected day, open editor) across rotation. */
class StateHolder(app: Application) : AndroidViewModel(app) {
    val state = AppState(Store.get(app))
}

class MainActivity : ComponentActivity() {
    private val holder: StateHolder by viewModels()
    private val state get() = holder.state

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val store = Store.get(this)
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
            GahshomarTheme(rtl = s.prefs.lang == Lang.FA) {
                GahshomarApp(s)
            }
            // A first run opens the guided tour once, after the first frame (so its targets exist).
            LaunchedEffect(Unit) {
                if (store.firstRun && !store.tourSeen && savedInstanceState == null && intent?.action == Intent.ACTION_MAIN) {
                    delay(400); s.tour = TOUR_STEPS.first()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    /** App shortcuts, widgets and the tile open the app at a day, a new event, or the pins. */
    private fun handle(i: Intent?) {
        when (i?.action) {
            ACTION_NEW_EVENT -> { state.tab = Tab.Calendar; state.goToday(); state.newEvent() }
            ACTION_TODAY -> { state.tab = Tab.Calendar; state.goToday() }
            ACTION_PINNED -> state.tab = Tab.Pinned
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
        const val ACTION_PINNED = "org.gahshomar.action.PINNED"
        const val ACTION_DAY = "org.gahshomar.action.DAY"
        const val EXTRA_DAY = "day"
    }
}
