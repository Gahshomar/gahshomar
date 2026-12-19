package org.gahshomar.app

import android.graphics.Bitmap
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.dateGlyph
import org.gahshomar.shared.persianDayNumber
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assert.assertEquals
import org.junit.Test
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

    @Test fun pictures() {
        for ((name, n) in listOf("en" to "27", "fa" to "۲۷", "fa-1" to "۱")) {
            val b = dateGlyph(144, n, 0xFF000000.toInt())
            val out = Bitmap.createBitmap(144, 144, Bitmap.Config.ARGB_8888)
            android.graphics.Canvas(out).apply { drawColor(0xFFFFFFFF.toInt()); drawBitmap(b, 0f, 0f, null) }
            out.captureRoboImage("build/screenshots/icon-date-$name.png")
        }
    }
}
