package org.gahshomar.app

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.dateGlyph
import org.gahshomar.shared.persianDayNumber
import org.gahshomar.shared.today

/** Quick Settings tile: "Gahshomar" with today's Persian date; a tap opens the app at today. */
class TodayTileService : TileService() {
    override fun onStartListening() {
        val tile = qsTile ?: return
        val p = Store.get(this).prefs
        val f = Fmt(p.lang, p.names)
        tile.label = f.t.app
        // The icon shows today's Persian day number; the tile is asked to redraw at midnight.
        val px = (resources.displayMetrics.density * 48).toInt()
        tile.icon = Icon.createWithBitmap(dateGlyph(px, persianDayNumber(f)))
        tile.state = Tile.STATE_INACTIVE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = f.persianLong(today())
        else tile.label = f.persianLong(today())
        tile.contentDescription = f.t.app + ", " + f.persianLong(today())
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
