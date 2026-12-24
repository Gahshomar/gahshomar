package org.gahshomar.app

import android.Manifest
import android.content.ContentValues
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import androidx.test.platform.app.InstrumentationRegistry

/** A calendar kept only on the emulator, which has no account and so none of its own (Android 10+). */
object LocalCalendar {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val uri = Calendars.CONTENT_URI.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(Calendars.ACCOUNT_NAME, "gahshomar-tests")
        .appendQueryParameter(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL).build()

    /** As the shell, which may write calendars: the app itself has not asked the user yet. */
    private fun asShell(block: () -> Unit) {
        ins.uiAutomation.adoptShellPermissionIdentity(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
        try {
            block()
        } finally {
            ins.uiAutomation.dropShellPermissionIdentity()
        }
    }

    fun create(name: String) {
        delete(name)
        asShell {
            ins.targetContext.contentResolver.insert(uri, ContentValues().apply {
                put(Calendars.ACCOUNT_NAME, "gahshomar-tests")
                put(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
                put(Calendars.NAME, name)
                put(Calendars.CALENDAR_DISPLAY_NAME, name)
                put(Calendars.CALENDAR_COLOR, 0xFF3F7DD8.toInt())
                put(Calendars.CALENDAR_ACCESS_LEVEL, Calendars.CAL_ACCESS_OWNER)
                put(Calendars.OWNER_ACCOUNT, "gahshomar-tests")
                put(Calendars.VISIBLE, 1)
                put(Calendars.SYNC_EVENTS, 1)
            })
        }
    }

    fun delete(name: String) = asShell { ins.targetContext.contentResolver.delete(uri, "${Calendars.CALENDAR_DISPLAY_NAME} = ?", arrayOf(name)) }
}
