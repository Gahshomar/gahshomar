package org.gahshomar.app

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import com.github.takahirom.roborazzi.ExperimentalRoborazziApi
import com.github.takahirom.roborazzi.captureScreenRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.YearlyEvent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * The 3×4 grid of months, where a month is picked and in the event editor, with Iranian, Afghan
 * and Gregorian names at normal, large and the largest text: every name stands whole, all twelve
 * in one size, and that is the usual size unless the longest name would not fit.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w360dp-h740dp-xhdpi")
class MonthGridTest {
    @get:Rule val rule = createComposeRule()

    private enum class Place { Picker, Editor }

    @OptIn(ExperimentalRoborazziApi::class)
    private fun check(lang: Lang, scale: Float, window: String = "", dark: Boolean = false) {
        RuntimeEnvironment.setFontScale(scale)
        var state by mutableStateOf(testState(lang))
        var usual = TextStyle.Default
        rule.setContent {
            GahshomarTheme(rtl = lang == Lang.FA, dark = dark) {
                usual = MaterialTheme.typography.labelLarge
                key(state) { GahshomarApp(state) }
            }
        }
        val sets = listOf(MonthNames.IRANIAN to CalendarKind.PERSIAN, MonthNames.AFGHAN to CalendarKind.PERSIAN, MonthNames.IRANIAN to CalendarKind.GREGORIAN)
        for ((names, cal) in sets) for (place in Place.entries) {
            val s = testState(lang, names = names)
            s.setCalendar(cal)
            if (place == Place.Editor) s.edit(YearlyEvent("x", "x", null, cal, 2u, 28u, null, 1, "", false))
            rule.runOnIdle { state = s }
            rule.waitForIdle()
            if (place == Place.Picker) rule.onNode(hasContentDescription(s.fmt.t.month + ": " + s.fmt.monthTitle(s.view))).performClick()
            // The editor's drop-downs in order: day, month, reminder.
            else rule.onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.DropdownList))[1].performClick()
            rule.waitForIdle()
            val what = window + (if (dark) "dark-" else "") + "${place.name.lowercase()}-${lang.name.lowercase()}-${names.name.lowercase()}-${cal.name.lowercase()}-${(scale * 100).toInt()}"
            captureScreenRoboImage("build/screenshots/month-grid-$what.png")
            grid(what, s, cal, scale, usual)
        }
    }

    private fun grid(what: String, s: AppState, cal: CalendarKind, scale: Float, usual: TextStyle) {
        val want = (1..12).map { s.fmt.monthName(cal, it) }
        fun name(n: SemanticsNode) = n.children.firstOrNull { it.config.contains(SemanticsProperties.Text) }
        val cells = rule.onAllNodes(SemanticsMatcher("a month of the grid") {
            it.config.contains(SemanticsProperties.Selected) && it.config.getOrNull(SemanticsProperties.Role) == Role.Button &&
                name(it)?.config?.get(SemanticsProperties.Text)?.singleOrNull()?.text in want
        }, useUnmergedTree = true).fetchSemanticsNodes()
        assertEquals("$what: the months in order", want, cells.map { name(it)!!.config[SemanticsProperties.Text].single().text })
        assertEquals("$what: one month is marked", 1, cells.count { it.config[SemanticsProperties.Selected] })
        assertEquals("$what: three columns", 3, cells.map { it.positionInRoot.x }.distinct().size)
        assertEquals("$what: four rows", 4, cells.map { it.positionInRoot.y }.distinct().size)
        val dp = rule.density.density
        val sizes = mutableSetOf<Float>()
        var widest = 0f
        var tallest = 0f
        for (cell in cells) {
            val text = name(cell)!!
            val t = text.config[SemanticsProperties.Text].single().text
            assertEquals("$what: $t is as high as a finger needs", 44f, cell.size.height / dp, 0.5f)
            assertEquals("$what: $t is as wide as the others", cells[0].size.width, cell.size.width)
            val r = mutableListOf<TextLayoutResult>().also { text.config[SemanticsActions.GetTextLayoutResult].action!!(it) }.single()
            assertEquals("$what: $t on one line", 1, r.lineCount)
            assertTrue("$what: $t ends in an ellipsis", !r.isLineEllipsized(0))
            assertEquals("$what: $t is cut", t.length, r.getLineEnd(0))
            val w = r.getLineRight(0) - r.getLineLeft(0)
            assertTrue("$what: $t needs $w and has ${r.size.width}", w <= r.size.width + 0.5f)
            assertTrue("$what: $t is ${r.multiParagraph.height} high in ${r.size.height} of ${cell.size.height}", r.multiParagraph.height <= r.size.height + 0.5f && text.size.height <= cell.size.height)
            // Clear of the cell's round ends.
            val left = text.positionInRoot.x - cell.positionInRoot.x
            val right = cell.size.width - left - text.size.width
            assertTrue("$what: $t stands $left and $right from the ends of its cell", left >= 3 * dp && right >= 3 * dp)
            sizes += r.layoutInput.style.fontSize.value
            widest = maxOf(widest, w)
            tallest = maxOf(tallest, r.multiParagraph.height)
        }
        assertEquals("$what: one text size for all twelve: $sizes", 1, sizes.size)
        val size = sizes.single()
        if (scale == 1f) assertEquals("$what: the usual size at normal text", usual.fontSize.value, size)
        assertTrue("$what: never larger than usual", size <= usual.fontSize.value)
        // Smaller only as far as the longest or the tallest name needs, and large text is still no smaller than normal text.
        if (size < usual.fontSize.value) {
            assertTrue(
                "$what: the names take $widest of ${cells[0].size.width} and $tallest of ${cells[0].size.height}",
                widest >= (cells[0].size.width - 8 * dp) * 0.93f || tallest >= cells[0].size.height * 0.93f,
            )
            assertTrue("$what: $size at $scale is smaller than normal text", size * scale >= usual.fontSize.value)
        }
    }

    @Test fun normalTextFa() = check(Lang.FA, 1f)
    @Test fun normalTextEn() = check(Lang.EN, 1f)
    @Test fun largeTextFa() = check(Lang.FA, 1.3f)
    @Test fun largeTextEn() = check(Lang.EN, 1.3f)
    @Test fun largestTextFa() = check(Lang.FA, 2f)
    @Test fun largestTextEn() = check(Lang.EN, 2f)
    @Test fun darkFa() = check(Lang.FA, 1f, dark = true)
    @Test fun darkEn() = check(Lang.EN, 1f, dark = true)

    // Tablets: the same grid opens in the calendar's pane and in the editor's window.
    @Test @Config(qualifiers = TABLET_PORTRAIT) fun tabletPortraitFa() = check(Lang.FA, 1f, "tablet-portrait-")
    @Test @Config(qualifiers = TABLET_PORTRAIT) fun tabletPortraitEn() = check(Lang.EN, 1f, "tablet-portrait-")
    @Test @Config(qualifiers = TABLET_PORTRAIT) fun tabletPortraitLargestTextFa() = check(Lang.FA, 2f, "tablet-portrait-")
    @Test @Config(qualifiers = TABLET_PORTRAIT) fun tabletPortraitLargestTextEn() = check(Lang.EN, 2f, "tablet-portrait-")
    @Test @Config(qualifiers = TABLET) fun tabletLandscapeFa() = check(Lang.FA, 1f, "tablet-land-")
    @Test @Config(qualifiers = TABLET) fun tabletLandscapeEn() = check(Lang.EN, 1f, "tablet-land-")
    @Test @Config(qualifiers = TABLET) fun tabletLandscapeLargestTextFa() = check(Lang.FA, 2f, "tablet-land-")
    @Test @Config(qualifiers = TABLET) fun tabletLandscapeLargestTextEn() = check(Lang.EN, 2f, "tablet-land-")
}
