package org.gahshomar.app

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import com.github.takahirom.roborazzi.ExperimentalRoborazziApi
import com.github.takahirom.roborazzi.captureScreenRoboImage
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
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

/** The fields of a yearly event and of the calendar export show their value whole on every phone, also
 *  with large text: a narrow Day field once showed "2" for the 28th. Ordibehesht is the longest month. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class EditorFieldsTest {
    @get:Rule val rule = createComposeRule()

    @OptIn(ExperimentalRoborazziApi::class)
    private fun check(lang: Lang, scale: Float, export: Boolean = false) {
        RuntimeEnvironment.setFontScale(scale)
        val s = testState(lang)
        if (export) s.exporting = true
        else s.edit(YearlyEvent("x", if (lang == Lang.FA) "تولد آرش" else "Arash's birthday", null, CalendarKind.PERSIAN, 2u, 28u, 1371, 1, "", false))
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = false) { GahshomarApp(s) } }
        rule.waitForIdle()
        val width = RuntimeEnvironment.getApplication().resources.configuration.screenWidthDp
        captureScreenRoboImage("build/screenshots/fields-${if (export) "export" else "editor"}-$width-${(scale * 100).toInt()}-${lang.name.lowercase()}.png")
        val drops = rule.onAllNodes(SemanticsMatcher("a field") { it.config.getOrNull(SemanticsProperties.EditableText)?.text?.isNotEmpty() == true }, useUnmergedTree = true)
            .fetchSemanticsNodes()
        assertEquals("fields with a value", if (export) 1 else 5, drops.size)
        for (n in drops) {
            val value = n.config[SemanticsProperties.EditableText].text
            val text = mutableListOf<TextLayoutResult>().also { n.config[SemanticsActions.GetTextLayoutResult].action!!(it) }.single()
            val arrow = n.config.getOrNull(SemanticsProperties.IsEditable) == false
            val room = n.size.width - with(rule.density) { (if (arrow) 64 else 32) * density }
            val needs = (0 until text.lineCount).maxOf { text.getLineRight(it) - text.getLineLeft(it) }
            assertTrue("\"$value\" needs $needs and has $room", needs <= room + 0.5f)
        }
    }

    @Test @Config(qualifiers = SMALL) fun smallEn() = check(Lang.EN, 1f)
    @Test @Config(qualifiers = SMALL) fun smallFa() = check(Lang.FA, 1f)
    @Test @Config(qualifiers = SMALL) fun smallLargestTextEn() = check(Lang.EN, 2f)
    @Test @Config(qualifiers = SMALL) fun smallLargestTextFa() = check(Lang.FA, 2f)
    @Test @Config(qualifiers = COMMON) fun commonEn() = check(Lang.EN, 1f)
    @Test @Config(qualifiers = COMMON) fun commonFa() = check(Lang.FA, 1f)
    @Test @Config(qualifiers = COMMON) fun commonLargeTextEn() = check(Lang.EN, 1.3f)
    @Test @Config(qualifiers = COMMON) fun commonLargeTextFa() = check(Lang.FA, 1.3f)
    @Test @Config(qualifiers = PHONE) fun wideEn() = check(Lang.EN, 1f)
    @Test @Config(qualifiers = PHONE) fun wideFa() = check(Lang.FA, 1f)
    @Test @Config(qualifiers = COMMON) fun exportLargestTextEn() = check(Lang.EN, 2f, export = true)
    @Test @Config(qualifiers = COMMON) fun exportLargestTextFa() = check(Lang.FA, 2f, export = true)

    private companion object {
        const val SMALL = "w320dp-h640dp-xhdpi"
        const val COMMON = "w360dp-h740dp-xhdpi"
    }
}
