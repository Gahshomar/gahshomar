package org.gahshomar.app

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import androidx.compose.ui.unit.dp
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

    /** The window's fold, for foldables. */
    open val fold: org.gahshomar.app.ui.Fold? = null

    private fun check(lang: Lang) {
        val s = testState(lang)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = false) { androidx.compose.runtime.CompositionLocalProvider(org.gahshomar.app.ui.LocalFold provides fold) { GahshomarApp(s) } } }
        for (step in TourStep.entries) {
            rule.runOnIdle { s.tour = step }
            rule.waitForIdle()
            val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
            val card = rule.onNodeWithTag("tour-card", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            val hole = s.targets[step]
            assertTrue("$lang $step: no target", hole != null && hole.width > 0f && hole.height > 0f)
            assertTrue("$lang $step: only a sliver of the target shows: $hole", hole!!.height >= with(rule.density) { 16.dp.toPx() })
            assertTrue("$lang $step: target $hole off screen", hole.left >= 0f && hole.right <= root.right + 1f && hole.top >= 0f && hole.bottom <= root.bottom + 1f)
            assertTrue("$lang $step: card $card off screen", card.left >= 0f && card.right <= root.right + 1f && card.top >= 0f && card.bottom <= root.bottom + 1f)
            fold?.let { val d = rule.density; with(d) {
                val from = (it.middle - it.clear).toPx() + 1; val to = (it.middle + it.clear).toPx() - 1
                assertTrue("$lang $step: card $card on the fold", if (it.vertical) card.right <= from || card.left >= to else card.bottom <= from || card.top >= to)
            } }
            shots?.let { rule.onRoot().captureRoboImage("build/screenshots/tour/$it-${lang.name.lowercase()}-${step.ordinal + 1}-${step.name.lowercase()}.png") }
        }
    }

    @Test fun persian() = check(Lang.FA)
    @Test fun english() = check(Lang.EN)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = PHONE)
class PhoneTourTest : TourSteps()

/** A half open foldable, like a small laptop. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w820dp-h792dp-land-xhdpi")
class TabletopTourTest : TourSteps() {
    override val shots = "tabletop"
    override val fold = org.gahshomar.app.ui.Fold(396.dp, 0.dp, vertical = false, halfOpen = true)
}

/** An open foldable with the fold from top to bottom. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w820dp-h840dp-port-xhdpi")
class BookTourTest : TourSteps() {
    override val shots = "book"
    override val fold = org.gahshomar.app.ui.Fold(410.dp, 0.dp, vertical = true, halfOpen = false)
}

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

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w386dp-h352dp-land-xhdpi")
class DesktopSmallestTourTest : TourSteps() {
    override val shots = "desktop-smallest-tour"
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w500dp-h400dp-land-xhdpi")
class DesktopSmallTourTest : TourSteps() {
    override val shots = "desktop-small-tour"
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w1280dp-h360dp-land-xhdpi")
class DesktopLowTourTest : TourSteps() {
    override val shots = "desktop-low-tour"
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w884dp-h884dp-xhdpi")
class SquareFoldTourTest : TourSteps() {
    override val shots = "fold-square-tour"
}
