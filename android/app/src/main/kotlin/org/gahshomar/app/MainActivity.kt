package org.gahshomar.app

import android.content.Intent
import android.os.Bundle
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

class MainActivity : ComponentActivity() {
    private lateinit var state: AppState

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val store = Store.get(this)
        state = AppState(store)
        handle(intent)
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
            ACTION_DAY -> i.getStringExtra(EXTRA_DAY)?.let { state.tab = Tab.Calendar; state.select(it) }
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
