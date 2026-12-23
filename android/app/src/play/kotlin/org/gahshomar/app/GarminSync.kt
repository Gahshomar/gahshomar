package org.gahshomar.app

import android.content.Context
import com.garmin.android.connectiq.ConnectIQ
import com.garmin.android.connectiq.IQApp
import com.garmin.android.connectiq.IQDevice
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Prefs
import org.gahshomar.core.YearlyEvent
import org.gahshomar.shared.Store

/**
 * Sends the events and preferences to the Gahshomar app on Garmin watches, through
 * Garmin Connect on the phone (Connect IQ Mobile SDK). Without Garmin Connect, a
 * Garmin watch or the watch app, this does nothing and shows nothing.
 */
object GarminSync {
    /** The watch app's id (garmin/manifest.xml), and the id of its private beta: Garmin never
     *  turns a beta into the public app, so the beta has its own. */
    val APP_IDS = listOf("4a1f6c0e-9b3d-4e57-8a2c-6d1e0f5b7c93", "3cb8784e-b74d-430a-b185-60c18885ebde")

    private var ciq: ConnectIQ? = null
    private var ready = false
    private var initializing = false
    private var pending: Map<String, Any>? = null

    /** The watch keeps at most this many events, titles cut to [MAX_TITLE] (garmin/source/Store.mc). */
    const val MAX_EVENTS = 200
    const val MAX_TITLE = 60

    /** The message the watch reads (garmin/source/Store.mc). */
    fun message(events: List<YearlyEvent>, prefs: Prefs): Map<String, Any> = mapOf(
        "lang" to if (prefs.lang == Lang.FA) "fa" else "en",
        "afghan" to (prefs.names == MonthNames.AFGHAN),
        "occ" to prefs.occasions,
        "events" to events.take(MAX_EVENTS).map { e ->
            val title = (if (prefs.lang != Lang.FA && e.titleEn != null) e.titleEn!! else e.title).take(MAX_TITLE)
            buildMap<String, Any> {
                put("t", title)
                put("c", if (e.calendar == CalendarKind.GREGORIAN) 1 else 0)
                put("m", e.month.toInt())
                put("d", e.day.toInt())
                e.year?.let { put("y", it) }
            }
        },
    )

    fun send(context: Context) {
        val store = Store.get(context)
        val msg = message(store.book.events(), store.prefs)
        runCatching {
            val c = ciq ?: ConnectIQ.getInstance(context.applicationContext, ConnectIQ.IQConnectType.WIRELESS).also { ciq = it }
            if (ready) {
                deliver(c, msg)
                return
            }
            pending = msg
            // Started once: later sends while it starts only replace the pending message.
            if (initializing) return
            initializing = true
            c.initialize(context.applicationContext, false, object : ConnectIQ.ConnectIQListener {
                override fun onSdkReady() {
                    initializing = false
                    ready = true
                    pending?.let { m -> runCatching { deliver(c, m) } }
                    pending = null
                }

                override fun onInitializeError(status: ConnectIQ.IQSdkErrorStatus) {
                    // No Garmin Connect on this phone (or too old): nothing to send to.
                    initializing = false
                    ready = false
                    pending = null
                    ciq = null
                }

                override fun onSdkShutDown() {
                    ready = false
                }
            })
        }
    }

    private fun deliver(c: ConnectIQ, msg: Map<String, Any>) {
        for (device in c.connectedDevices.orEmpty()) for (id in APP_IDS) runCatching {
            c.getApplicationInfo(id, device, object : ConnectIQ.IQApplicationInfoListener {
                override fun onApplicationInfoReceived(app: IQApp) {
                    runCatching { c.sendMessage(device, app, msg) { _: IQDevice, _: IQApp, _: ConnectIQ.IQMessageStatus -> } }
                }

                override fun onApplicationNotInstalled(applicationId: String) {}
            })
        }
    }
}
