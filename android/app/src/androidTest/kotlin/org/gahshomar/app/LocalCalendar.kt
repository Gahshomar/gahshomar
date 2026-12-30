package org.gahshomar.app

import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.UiDevice
import org.junit.Assert.assertTrue

/**
 * A calendar kept only on the device, for one that has no account and so none of its own. The shell
 * makes it with Android's `content` command, because the app itself has not asked the user yet:
 * lending the app the shell's permissions is not enough on Android 11, which then drops the calendar
 * without an error. Names have no spaces, as the command is split at them.
 */
object LocalCalendar {
    private const val ACCOUNT = "gahshomar-tests"
    private val uri = Calendars.CONTENT_URI.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(Calendars.ACCOUNT_NAME, ACCOUNT)
        .appendQueryParameter(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL).build()

    /** Android's number for the user the tests run as, which is not always 0. */
    private val user = android.os.Process.myUid() / 100_000

    private fun content(command: String) =
        UiDevice.getInstance(InstrumentationRegistry.getInstrumentation()).executeShellCommand("content $command --user $user")

    private fun named(name: String) = "--where ${Calendars.CALENDAR_DISPLAY_NAME}='$name'"

    fun create(name: String) {
        delete(name)
        val values = listOf(
            "${Calendars.ACCOUNT_NAME}:s:$ACCOUNT",
            "${Calendars.ACCOUNT_TYPE}:s:${CalendarContract.ACCOUNT_TYPE_LOCAL}",
            "${Calendars.NAME}:s:$name",
            "${Calendars.CALENDAR_DISPLAY_NAME}:s:$name",
            "${Calendars.CALENDAR_COLOR}:i:${0xFF3F7DD8.toInt()}",
            "${Calendars.CALENDAR_ACCESS_LEVEL}:i:${Calendars.CAL_ACCESS_OWNER}",
            "${Calendars.OWNER_ACCOUNT}:s:$ACCOUNT",
            "${Calendars.VISIBLE}:i:1",
            "${Calendars.SYNC_EVENTS}:i:1",
        )
        content("insert --uri $uri " + values.joinToString(" ") { "--bind $it" })
        val made = content("query --uri $uri --projection ${Calendars.ACCOUNT_NAME} ${named(name)}")
        assertTrue("The test could not make its calendar: $made", ACCOUNT in made)
    }

    fun delete(name: String) {
        content("delete --uri $uri ${named(name)}")
    }
}
