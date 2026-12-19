package org.gahshomar.app

import android.app.Application
import org.gahshomar.shared.Store

class GahshomarApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // Widgets, the Quick Settings tile and the watch follow every change.
        Store.get(this).onChange { Surfaces.refresh(this) }
        Surfaces.scheduleMidnight(this)
        runCatching { Surfaces.updateTodayShortcut(this) }
    }
}
