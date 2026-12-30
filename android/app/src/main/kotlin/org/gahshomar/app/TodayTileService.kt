package org.gahshomar.app

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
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
    override fun onStartListening() {
        val tile = qsTile ?: return
        val p = Store.get(this).prefs
        val f = Fmt(p.lang, p.names)
        val day = today()
        val date = ymdOf(day, CalendarKind.PERSIAN)
        tile.label = f.monthName(CalendarKind.PERSIAN, date.month.toInt())
        // The tile is asked to redraw at midnight.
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
