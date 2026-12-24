package org.gahshomar.app

import android.content.Context

/** F-Droid build: no watch sync. Wear OS's Data Layer is not free software, so this build
 *  leaves it out (the watch app comes only with the Play build). */
object WatchSync {
    @Suppress("UNUSED_PARAMETER")
    fun send(context: Context) = Unit
}
