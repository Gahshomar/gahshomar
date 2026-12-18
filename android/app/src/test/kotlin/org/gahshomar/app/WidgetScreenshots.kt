package org.gahshomar.app

import android.content.Context
import android.view.View
import android.widget.FrameLayout
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.appwidget.ExperimentalGlanceRemoteViewsApi
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.compose
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import kotlinx.coroutines.runBlocking
import org.gahshomar.app.glance.ComingUpWidget
import org.gahshomar.app.glance.MonthWidget
import org.gahshomar.app.glance.TodayWidget
import org.gahshomar.core.Lang
import org.gahshomar.shared.clock
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode


/** The home-screen widgets at their default sizes, rendered from their real RemoteViews. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
@OptIn(ExperimentalGlanceRemoteViewsApi::class)
class WidgetScreenshots {
    private fun shot(name: String, lang: Lang, w: GlanceAppWidget, size: DpSize) {
        clock = { TODAY }
        testState(lang)
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        val rv = runBlocking { w.compose(ctx, size = size) }
        val activity = Robolectric.buildActivity(android.app.Activity::class.java).setup().get()
        val frame = FrameLayout(activity)
        val d = activity.resources.displayMetrics.density
        val pad = (16 * d).toInt()
        frame.setPadding(pad, pad, pad, pad)
        frame.setBackgroundColor(0xFF7C8DA6.toInt())
        val v = rv.apply(activity, frame)
        frame.addView(v, FrameLayout.LayoutParams((size.width.value * d).toInt(), (size.height.value * d).toInt()))
        activity.setContentView(frame, FrameLayout.LayoutParams((size.width.value * d).toInt() + 2 * pad, (size.height.value * d).toInt() + 2 * pad))
        frame.captureRoboImage("build/screenshots/$name.png")
    }

    @Test fun todayFa() = shot("widget-today-fa", Lang.FA, TodayWidget(), DpSize(170.dp, 170.dp))
    @Test fun todayEn() = shot("widget-today-en", Lang.EN, TodayWidget(), DpSize(170.dp, 170.dp))
    @Test fun comingUpEn() = shot("widget-coming-en", Lang.EN, ComingUpWidget(), DpSize(360.dp, 170.dp))
    @Test fun comingUpFa() = shot("widget-coming-fa", Lang.FA, ComingUpWidget(), DpSize(360.dp, 170.dp))
    @Test fun monthEn() = shot("widget-month-en", Lang.EN, MonthWidget(), DpSize(360.dp, 380.dp))
    @Test fun monthFa() = shot("widget-month-fa", Lang.FA, MonthWidget(), DpSize(360.dp, 380.dp))
}
