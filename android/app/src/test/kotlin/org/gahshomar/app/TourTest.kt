package org.gahshomar.app

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.Lang
import org.gahshomar.shared.TourStep
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Every tour step rings a control that is on screen, and its card is fully on screen too. */
abstract class TourSteps {
    @get:Rule val rule = createComposeRule()

    /** When set, a picture of every step goes to build/screenshots/tour/<shots>-<lang>-<n>-<step>.png. */
    open val shots: String? = null

    private fun check(lang: Lang) {
        val s = testState(lang)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = false) { GahshomarApp(s) } }
        for (step in TourStep.entries) {
            rule.runOnIdle { s.tour = step }
            rule.waitForIdle()
            val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
            val card = rule.onNodeWithTag("tour-card", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            val hole = s.targets[step]
            assertTrue("$lang $step: no target", hole != null && hole.width > 0f && hole.height > 0f)
            assertTrue("$lang $step: target $hole off screen", hole!!.left >= 0f && hole.right <= root.right + 1f && hole.top >= 0f && hole.bottom <= root.bottom + 1f)
            assertTrue("$lang $step: card $card off screen", card.left >= 0f && card.right <= root.right + 1f && card.top >= 0f && card.bottom <= root.bottom + 1f)
            shots?.let { rule.onRoot().captureRoboImage("build/screenshots/tour/$it-${lang.name.lowercase()}-${step.ordinal + 1}-${step.name.lowercase()}.png") }
        }
    }

    @Test fun persian() = check(Lang.FA)
    @Test fun english() = check(Lang.EN)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = PHONE)
class PhoneTourTest : TourSteps()

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = TABLET)
class TabletTourTest : TourSteps()

/** The narrowest portrait tablet with the board (720 dp): every step, pictured. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w720dp-h1152dp-port-xhdpi")
class TabletPortraitTourTest : TourSteps() {
    override val shots = "tablet-portrait-tour"
}
