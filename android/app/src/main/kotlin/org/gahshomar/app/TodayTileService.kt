package org.gahshomar.app

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.drawable.Icon
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import androidx.core.content.ContextCompat
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.dayGlyph
import org.gahshomar.shared.persianDayNumber
import org.gahshomar.shared.today

/**
 * Quick Settings tile: today's Persian date and nothing else (rule quick-settings-date-only). The
 * day is the icon and the month the label, which every phone shows with it; the weekday and year are
 * the second line, which many leave out. A tap opens the app at today.
 */
class TodayTileService : TileService() {
    /** Once a minute, and when the clock or the time zone is changed: only while the panel is open. */
    private var clock: BroadcastReceiver? = null

    /** Android asks each time the panel opens, and not again while it stays open. */
    override fun onStartListening() {
        draw()
        if (clock != null) return
        clock = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = draw()
        }
        val changes = IntentFilter().apply { listOf(Intent.ACTION_TIME_TICK, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED).forEach(::addAction) }
        ContextCompat.registerReceiver(this, clock, changes, ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    override fun onStopListening() {
        clock?.let(::unregisterReceiver)
        clock = null
    }

    private fun draw() {
        val tile = qsTile ?: return
        val p = Store.get(this).prefs
        val f = Fmt(p.lang, p.names)
        val day = today()
        val date = ymdOf(day, CalendarKind.PERSIAN)
        tile.label = f.monthName(CalendarKind.PERSIAN, date.month.toInt())
        val px = (resources.displayMetrics.density * 48).toInt()
        tile.icon = Icon.createWithBitmap(dayGlyph(px, persianDayNumber(f, day)))
        tile.state = Tile.STATE_INACTIVE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = f.wday(day) + " " + f.num(date.year)
        tile.contentDescription = f.wday(day) + " " + f.persianLong(day)
        tile.updateTile()
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    override fun onClick() {
        val i = Intent(this, MainActivity::class.java).setAction(MainActivity.ACTION_TODAY).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, i, PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION") startActivityAndCollapse(i)
        }
    }
}
