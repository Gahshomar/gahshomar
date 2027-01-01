package org.gahshomar.app

import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.Lang
import org.gahshomar.shared.TourStep
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The phone's Pinned tab: the month grid is on top, and a tap on a day pins or unpins it. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = PHONE)
class PinnedTabTest {
    @get:Rule val rule = createComposeRule()

    @Test fun tapOnADayPinsAndUnpinsIt() {
        val s = testState(Lang.EN)
        s.tab = Tab.Pinned
        rule.setContent { GahshomarTheme(rtl = false, dark = false) { GahshomarApp(s) } }
        val day = "2026-12-24"
        val cell = rule.onNode(hasContentDescription(s.fmt.long(day, s.cal), substring = true))
        assertFalse(day in s.pins)
        cell.performClick()
        rule.waitForIdle()
        assertTrue(day in s.pins)
        rule.onRoot().captureRoboImage("build/screenshots/phone-pinned-en-after-tap.png")
        cell.performClick()
        rule.waitForIdle()
        assertFalse(day in s.pins)
    }

    /** The row of [day]: its height, and the lines of the event name in it. */
    private fun height(day: String) = rule.onNodeWithTag("pin-$day", useUnmergedTree = true).fetchSemanticsNode().size.height
    private fun lines(title: String): TextLayoutResult = mutableListOf<TextLayoutResult>().also {
        rule.onNode(hasText(title) and hasAnyAncestor(hasTestTag("pins")), useUnmergedTree = true).fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action!!(it)
    }.single()

    /** A long event name shows whole, on as many lines as it needs, and only its own row grows. */
    private fun longName(lang: Lang, title: String, dark: Boolean = false, scale: Float = 1f, window: String = "phone") {
        org.robolectric.RuntimeEnvironment.setFontScale(scale)
        val long = "2026-05-21"
        val pins = listOf(TODAY, "2026-12-21", long)
        var s by mutableStateOf(testState(lang, pins = pins).also { it.tab = Tab.Pinned })
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { key(s) { GahshomarApp(s) } } }
        val before = pins.associateWith { height(it) }
        rule.runOnIdle { s = testState(lang, events = SAMPLES_AND_LONG, pins = pins).also { it.tab = Tab.Pinned } }
        rule.waitForIdle()
        rule.onNodeWithTag("pin-$long").performScrollTo()
        rule.onRoot().captureRoboImage("build/screenshots/$window-pinned-long-name-${lang.name.lowercase()}${if (dark) "-dark" else ""}${if (scale != 1f) "-" + (scale * 100).toInt() else ""}.png")
        if (lang == Lang.FA) assertPersianDigits(rule)
        val r = lines(title)
        assertTrue("on ${r.lineCount} lines", r.lineCount >= 2)
        assertEquals("the whole name", title.length, r.getLineEnd(r.lineCount - 1))
        for (l in 0 until r.lineCount) {
            assertFalse("line $l ends in an ellipsis", r.isLineEllipsized(l))
            assertTrue("line $l is wider than its room", r.getLineRight(l) - r.getLineLeft(l) <= r.size.width + 0.5f)
            val e = r.getLineEnd(l)
            if (l < r.lineCount - 1) assertFalse("line $l ends inside a word", title[e - 1].isLetterOrDigit() && title[e].isLetterOrDigit())
        }
        assertTrue("its row grows: ${height(long)} from ${before[long]}", height(long) > before.getValue(long))
        for (day in pins - long) assertEquals("the row of $day stays as it was", before[day], height(day))
        // The taller row's button still takes its date away.
        rule.onNode(hasContentDescription(s.fmt.t.remove) and hasAnyAncestor(hasTestTag("pin-$long"))).performClick()
        rule.waitForIdle()
        assertEquals(pins - long, s.pins)
    }

    @Test fun aLongEventNameShowsWholeFa() = longName(Lang.FA, LONG_TITLE_FA)
    @Test fun aLongEventNameShowsWholeEn() = longName(Lang.EN, LONG_TITLE_EN)
    @Test fun aLongEventNameShowsWholeFaDark() = longName(Lang.FA, LONG_TITLE_FA, dark = true)
    @Test fun aLongEventNameShowsWholeEnDark() = longName(Lang.EN, LONG_TITLE_EN, dark = true)

    // The smallest phone at large and the largest text: the row is below the calendar and is scrolled to.
    @Test @Config(qualifiers = COMPACT) fun aLongEventNameShowsWholeOnASmallPhoneFa() = longName(Lang.FA, LONG_TITLE_FA, window = "phone-compact")
    @Test @Config(qualifiers = COMPACT) fun aLongEventNameShowsWholeOnASmallPhoneEn() = longName(Lang.EN, LONG_TITLE_EN, window = "phone-compact")
    @Test @Config(qualifiers = COMPACT) fun aLongEventNameShowsWholeOnASmallPhoneLargeTextFa() = longName(Lang.FA, LONG_TITLE_FA, scale = 1.3f, window = "phone-compact")
    @Test @Config(qualifiers = COMPACT) fun aLongEventNameShowsWholeOnASmallPhoneLargeTextEn() = longName(Lang.EN, LONG_TITLE_EN, scale = 1.3f, window = "phone-compact")
    @Test @Config(qualifiers = COMPACT) fun aLongEventNameShowsWholeOnASmallPhoneLargestTextFa() = longName(Lang.FA, LONG_TITLE_FA, scale = 2f, window = "phone-compact")
    @Test @Config(qualifiers = COMPACT) fun aLongEventNameShowsWholeOnASmallPhoneLargestTextEn() = longName(Lang.EN, LONG_TITLE_EN, scale = 2f, window = "phone-compact")

    /** In the first row, which has no days between to say, the name has the row's whole width: no more lines than beside the days. */
    private fun longNameFirst(lang: Lang, title: String, long: String, other: String) {
        var s by mutableStateOf(testState(lang, events = SAMPLES_AND_LONG, pins = listOf(other, long)).also { it.tab = Tab.Pinned })
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = false) { key(s) { GahshomarApp(s) } } }
        // The days between have their own place beside the dates here, and the name ends before it.
        val between = java.time.temporal.ChronoUnit.DAYS.between(java.time.LocalDate.parse(other), java.time.LocalDate.parse(long)).toInt()
        val days = s.fmt.days(between).let { if (between < 0) s.fmt.t.earlier(it) else it }
        val name = rule.onNode(hasText(title) and hasAnyAncestor(hasTestTag("pins")), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val place = rule.onNode(hasText(days) and hasAnyAncestor(hasTestTag("pin-$long")), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue("the days between are beside the name: $place, $name", place.top < name.bottom && place.bottom > name.top)
        val beside = lines(title)
        val short = height(other)
        rule.runOnIdle { s = testState(lang, events = SAMPLES_AND_LONG, pins = listOf(long, other)).also { it.tab = Tab.Pinned } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/phone-pinned-long-name-first-${lang.name.lowercase()}.png")
        val first = lines(title)
        assertTrue("${first.size.width} wide in the first row, ${beside.size.width} beside the days", first.size.width > beside.size.width)
        assertTrue("on ${first.lineCount} lines, ${beside.lineCount} beside the days", first.lineCount <= beside.lineCount)
        assertEquals("the whole name", title.length, first.getLineEnd(first.lineCount - 1))
        for (l in 0 until first.lineCount) assertFalse("line $l ends in an ellipsis", first.isLineEllipsized(l))
        // A row with a short name is as high in either place.
        assertEquals("the short row", short, height(other))
    }

    // In English the days between stand beside the dates only with shorter dates than the longest: a Friday in May.
    @Test fun aLongNameInTheFirstRowTakesTheRoomOfTheDaysFa() = longNameFirst(Lang.FA, LONG_TITLE_FA, "2026-05-21", TODAY)
    @Test fun aLongNameInTheFirstRowTakesTheRoomOfTheDaysEn() = longNameFirst(Lang.EN, LONG_TITLE_EN, "2027-05-21", "2027-01-01")
}

/** Landscape phones: rail, grid beside the list; the tour's New step rings the rail's button. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w915dp-h411dp-land-xxhdpi")
class PhoneLandscapeScreenshots {
    @get:Rule val rule = createComposeRule()

    private fun shot(name: String, lang: Lang, dark: Boolean = false, setup: (org.gahshomar.app.ui.AppState) -> Unit) {
        val s = testState(lang)
        setup(s)
        rule.setContent { GahshomarTheme(rtl = lang == Lang.FA, dark = dark) { GahshomarApp(s) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
        if (lang == Lang.FA) assertPersianDigits(rule)
    }

    @Test fun tourNewFa() = shot("phone-land-tour-new-fa", Lang.FA) { it.tour = TourStep.New }
    @Test fun tourNewEn() = shot("phone-land-tour-new-en", Lang.EN) { it.tour = TourStep.New }
    @Test fun calendarFa() = shot("phone-land-calendar-fa", Lang.FA) {}
    @Test fun pinnedEn() = shot("phone-land-pinned-en", Lang.EN) { it.tab = Tab.Pinned }
    @Test fun calendarFaDark() = shot("phone-land-calendar-fa-dark", Lang.FA, dark = true) {}
    @Test fun calendarEnDark() = shot("phone-land-calendar-en-dark", Lang.EN, dark = true) {}
    @Test fun pinnedFaDark() = shot("phone-land-pinned-fa-dark", Lang.FA, dark = true) { it.tab = Tab.Pinned }
    @Test fun pinnedEnDark() = shot("phone-land-pinned-en-dark", Lang.EN, dark = true) { it.tab = Tab.Pinned }
}

private const val COMPACT = "w360dp-h640dp-xhdpi"
