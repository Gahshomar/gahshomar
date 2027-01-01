package org.gahshomar.app

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.pm.PackageManager
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * A new installation's first widget keeps today's date: WorkManager's receiver is switched on at
 * the app's start, not a second after the widget was drawn (see [Surfaces.settleWidgetWork]; on a
 * device, scripts/released-widgets.sh).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class WidgetWorkTest {
    private val app = ApplicationProvider.getApplicationContext<GahshomarApplication>()
    private val receiver = ComponentName(app, Surfaces.WORK_RESCHEDULE_RECEIVER)
    private fun setting() = app.packageManager.getComponentEnabledSetting(receiver)

    /** The name is WorkManager's own, and the receiver is off in its manifest: a new version that changes either fails here. */
    @Test fun theReceiverIsWorkManagersAndOffUntilSwitchedOn() {
        assertTrue(BroadcastReceiver::class.java.isAssignableFrom(Class.forName(Surfaces.WORK_RESCHEDULE_RECEIVER)))
        assertFalse(app.packageManager.getReceiverInfo(receiver, PackageManager.MATCH_DISABLED_COMPONENTS).enabled)
    }

    @Test fun theAppsStartSwitchesItOn() {
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_ENABLED, setting()) // the test runner started the app
        app.packageManager.setComponentEnabledSetting(receiver, PackageManager.COMPONENT_ENABLED_STATE_DEFAULT, PackageManager.DONT_KILL_APP)
        app.onCreate()
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_ENABLED, setting())
    }
}
