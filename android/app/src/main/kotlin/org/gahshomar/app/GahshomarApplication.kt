package org.gahshomar.app

import android.app.Application
import android.content.res.Configuration
import org.gahshomar.shared.Store
import org.gahshomar.shared.today

class GahshomarApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // Before anything draws a widget. Never a reason not to start.
        runCatching { Surfaces.settleWidgetWork(this) }
        // Widgets, the Quick Settings tile and the watch follow every change, and so does
        // Android's App languages screen.
        Store.get(this).onChange { AppLanguage.toSystem(this); Surfaces.refresh(this) }
        // After the line above, so that a language taken from the system redraws them too.
        AppLanguage.fromSystem(this)
        // First the alarms, then the day: the other way round, a midnight between the two would be lost.
        Surfaces.scheduleMidnight(this)
        if (Surfaces.drawnDay(this) == null) Surfaces.keepDrawnDay(this, today()) else Surfaces.turnToToday(this)
        runCatching { Surfaces.updateTodayShortcut(this) }
    }

    /** A language chosen in Android's App languages while the app runs arrives here, with or
     *  without an open window. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        AppLanguage.fromSystem(this)
    }
}
