package org.gahshomar.app

import android.graphics.Bitmap
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.clock
import org.gahshomar.shared.dateGlyph
import org.gahshomar.shared.dayGlyph
import org.gahshomar.shared.persianDayNumber
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assert.assertEquals
import org.junit.Test
import org.robolectric.Robolectric
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The date icon of the Quick Settings tile and the launcher shortcut. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class DateIconTest {
    @Test fun dayNumberInEachLanguage() {
        assertEquals("27", persianDayNumber(Fmt(Lang.EN, MonthNames.IRANIAN), TODAY))
        assertEquals("۲۷", persianDayNumber(Fmt(Lang.FA, MonthNames.IRANIAN), TODAY))
    }

    /** The Quick Settings tile says the date, not the app's name (rule quick-settings-date-only). */
    @Test fun tileSaysTheDate() {
        for ((lang, texts) in listOf(
            Lang.EN to listOf("Azar", "Friday 1405", "Friday 27 Azar 1405"),
            Lang.FA to listOf("آذر", "جمعه ۱۴۰۵", "جمعه ۲۷ آذر ۱۴۰۵"),
        )) {
            clock = { TODAY }
            testState(lang)
            val service = Robolectric.setupService(TodayTileService::class.java)
            service.onStartListening()
            assertEquals(texts, service.qsTile.run { listOf(label, subtitle, contentDescription).map { it.toString() } })
        }
    }

    @Test fun pictures() {
        val page = listOf("en" to "27", "fa" to "۲۷", "fa-1" to "۱").map { (name, n) -> name to dateGlyph(144, n, 0xFF000000.toInt()) }
        val tile = listOf("en" to "27", "fa" to "۲۷", "en-31" to "31", "fa-31" to "۳۱", "fa-1" to "۱", "en-1" to "1").map { (name, n) -> "tile-$name" to dayGlyph(144, n) }
        for ((name, b) in page + tile) {
            val out = Bitmap.createBitmap(144, 144, Bitmap.Config.ARGB_8888)
            android.graphics.Canvas(out).apply { drawColor(if ("tile" in name) 0xFF303034.toInt() else 0xFFFFFFFF.toInt()); drawBitmap(b, 0f, 0f, null) }
            out.captureRoboImage("build/screenshots/icon-date-$name.png")
        }
    }
}
