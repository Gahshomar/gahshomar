package org.gahshomar.app

import android.content.Context

/** F-Droid build: no watch sync. Wear OS's Data Layer and Garmin's Connect IQ SDK are not free
 *  software, so this build leaves them out (the watch apps come only with the Play build). */
object WatchSync {
    @Suppress("UNUSED_PARAMETER")
    fun send(context: Context) = Unit
}
