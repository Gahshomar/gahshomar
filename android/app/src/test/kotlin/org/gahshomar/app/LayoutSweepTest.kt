package org.gahshomar.app

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import org.gahshomar.app.ui.AppState
import org.gahshomar.app.ui.GahshomarApp
import org.gahshomar.app.ui.GahshomarTheme
import org.gahshomar.app.ui.Tab
import org.gahshomar.core.Lang
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Every main screen at window sizes from a small phone to a big tablet, portrait and landscape,
 * in Persian and English, at normal text, at large text and at the largest Android has (2.0).
 * Fails when a control is squashed, two controls overlap, text breaks inside a word, or text is
 * cut. One pinned date has an event with a long name, which shows whole. Every check runs at
 * every size. Pictures land in app/build/screenshots/sweep/ for the visual review.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w2600dp-h1500dp-mdpi")
class LayoutSweepTest {
    @get:Rule val rule = createComposeRule()

    /** Thursday, 31 Ordibehesht 1405: the longest date there is. */
    private val LONGEST = "2026-05-21"

    data class Win(val name: String, val w: Int, val h: Int)

    private val windows = listOf(
        Win("phone-compact", 360, 640),
        Win("phone-small", 360, 740),
        Win("phone", 411, 915),
        Win("phone-land", 915, 411),
        Win("fold-inner", 673, 841),
        Win("tablet-small-portrait", 600, 960),
        Win("tablet-board-min-portrait", 720, 1152),
        Win("tablet-760-portrait", 760, 1216),
        Win("tablet-portrait", 800, 1280),
        Win("tablet-wide-portrait", 840, 1200),
        Win("tablet-small-land", 1024, 768),
        Win("tablet-land", 1280, 800),
        Win("fold-719", 719, 900),
        Win("three-panes-min", 1360, 850),
        Win("tablet-big-land", 1440, 900),
        Win("tablet-xl-land", 1600, 1000),
        Win("tablet-ultra-land", 1848, 1155),
        // Foldables opened: square, 4:3 on its side, and the usual one turned.
        Win("fold-square", 884, 884),
        Win("fold-square-small", 748, 748),
        Win("fold-4x3-land", 960, 720),
        Win("fold-inner-land", 841, 673),
        // Android XR opens an app as a panel of this size; the person can resize it.
        Win("xr-panel", 1024, 720),
        // Desktop windows (Chromebook, desktop mode): any size down to the system's smallest.
        Win("desktop-smallest", 386, 352),
        Win("desktop-small", 500, 400),
        Win("desktop-narrow-tall", 400, 1300),
        Win("desktop-wide-short", 1280, 360),
        Win("desktop-board-min-height", 1000, 480),
        Win("desktop-16x9", 1280, 720),
        Win("desktop-full", 1920, 1000),
        Win("desktop-big", 2560, 1300),
    )

    data class Case(val win: Win, val lang: Lang, val scale: Float, val tab: Tab)

    @Test fun noSquashedOrClippedControls() {
        val states = listOf(Lang.FA, Lang.EN).associateWith { testState(it, events = SAMPLES_AND_LONG, pins = listOf(LONGEST, TODAY, "2026-12-21", "2027-03-21")) }
        var case by mutableStateOf(Case(windows[0], Lang.EN, 1f, Tab.Calendar))
        rule.setContent {
            val c = case
            val s = states.getValue(c.lang)
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, c.scale)) {
                Box(Modifier.requiredSize(c.win.w.dp, c.win.h.dp).testTag("frame")) {
                    GahshomarTheme(rtl = c.lang == Lang.FA, dark = c.scale > 1f) { androidx.compose.runtime.key(c) { GahshomarApp(s) } }
                }
            }
        }
        val problems = mutableListOf<String>()
        val countAtLarge = mutableMapOf<Case, Int>()
        for (win in windows) for (lang in Lang.entries) for (scale in listOf(1f, 1.3f, 2f)) for (tab in Tab.entries) {
            val c = Case(win, lang, scale, tab)
            rule.runOnIdle { states.getValue(lang).tab = tab; case = c }
            rule.waitForIdle()
            val name = "${win.name}-${lang.name.lowercase()}-${(scale * 100).toInt()}-${tab.name.lowercase()}"
            val frame = rule.onNodeWithTag("frame").fetchSemanticsNode()
            val unmerged = rule.onNodeWithTag("frame", useUnmergedTree = true).fetchSemanticsNode()
            problems += todayNumberWhole(unmerged).map { "$name: $it" }
            problems += tabCountLeavesTheIcon(unmerged, scale, countAtLarge.getOrPut(c.copy(scale = 0f)) { -1 }) { countAtLarge[c.copy(scale = 0f)] = it }.map { "$name: $it" }
            problems += check(frame, unmerged, lang).map { "$name: $it" }
            problems += pinsShowBothDates(unmerged, states.getValue(lang), oneLine = scale == 1f).map { "$name: $it" }
            problems += longNameWhole(unmerged, if (lang == Lang.FA) LONG_TITLE_FA else LONG_TITLE_EN).map { "$name: $it" }
            rule.onNodeWithTag("frame").captureRoboImage("build/screenshots/sweep/$name.png")
        }
        assertTrue("no window showed the Pinned tab's count at text size 1.3", countAtLarge.values.any { it > 0 })
        assertTrue("Layout problems:\n" + problems.joinToString("\n"), problems.isEmpty())
    }

    /** Wherever pinned dates show, each one shows both its Persian and its Gregorian date in
     *  full, at normal text size on one line, and a table header over them names both calendars. */
    private fun pinsShowBothDates(frame: SemanticsNode, s: AppState, oneLine: Boolean): List<String> {
        val out = mutableListOf<String>()
        val pins = all(frame).firstOrNull { it.config.getOrNull(SemanticsProperties.TestTag) == "pins" } ?: return emptyList()
        val texts = all(pins).flatMap { n ->
            val results = mutableListOf<TextLayoutResult>()
            if (n.config.contains(SemanticsActions.GetTextLayoutResult)) n.config[SemanticsActions.GetTextLayoutResult].action?.invoke(results)
            for (r in results) if (oneLine && r.lineCount > 1 && s.pins.any { p -> org.gahshomar.core.CalendarKind.entries.any { s.fmt.long(p, it) in r.layoutInput.text.text } })
                out += "pinned date on ${r.lineCount} lines: ${r.layoutInput.text.text}"
            results.filter { r -> (0 until r.lineCount).none { r.isLineEllipsized(it) } }.map { it.layoutInput.text.text }
        }
        for (day in s.pins) for (cal in org.gahshomar.core.CalendarKind.entries) {
            val d = s.fmt.long(day, cal)
            if (texts.none { d in it }) out += "pinned $day does not show its ${cal.name.lowercase()} date \"$d\" in full"
        }
        val names = org.gahshomar.core.CalendarKind.entries.map { s.fmt.calName(it) }
        // One merged column header names both; three panes give each calendar its own column header.
        val heads = texts.filter { t -> names.any { it in t } && s.pins.none { p -> org.gahshomar.core.CalendarKind.entries.any { s.fmt.long(p, it) in t } } }
        val header = heads.joinToString(" | ")
        if (heads.isNotEmpty() && names.any { it !in header }) out += "pinned table header \"$header\" does not name both calendars"
        return out
    }

    /** The day number in the Today button's small calendar page: all of it on one line, no wider than the page inside
     *  its outline, and of one size from text size 1.3 on. [TodayGlyphTest] looks at the drawn number itself. */
    private fun todayNumberWhole(frame: SemanticsNode): List<String> {
        val out = mutableListOf<String>()
        val density = rule.density.density
        for (n in all(frame).filter { it.config.getOrNull(SemanticsProperties.TestTag) == "today-number" && it.boundsInRoot.overlaps(frame.boundsInRoot) }) {
            val r = mutableListOf<TextLayoutResult>().also { n.config[SemanticsActions.GetTextLayoutResult].action?.invoke(it) }.single()
            val t = r.layoutInput.text.text
            val page = n.parent!!.boundsInRoot
            val width = r.getLineRight(0) - r.getLineLeft(0)
            if (r.lineCount != 1 || r.getLineEnd(0) < t.length || r.isLineEllipsized(0)) out += "the Today button's day number \"$t\" is cut: ${r.lineCount} lines"
            if (width > r.size.width + 0.5f || width > page.width - 4 * density) out += "the Today button's day number \"$t\" is $width wide in a page of ${page.width}"
            // Letters as at text size 1.3 at most: 0.48 of the page there.
            val letters = with(r.layoutInput.density) { r.layoutInput.style.fontSize.toPx() }
            if (letters > page.width * 0.48f * 1.3f + 0.5f) out += "the Today button's day number \"$t\" has letters of $letters in a page of ${page.width}"
        }
        return out
    }

    /** The count on the Pinned tab's icon, in the bar or in the rail: at text size 2.0 it is as high
     *  as at 1.3 ([atLarge], kept with [keep]): its number grows with the text size up to 1.3 and no further.
     *  At 2.0 it covered the pin. */
    private fun tabCountLeavesTheIcon(frame: SemanticsNode, scale: Float, atLarge: Int, keep: (Int) -> Unit): List<String> {
        val counts = all(frame).filter { it.config.getOrNull(SemanticsProperties.TestTag) == "tab-count" }
        // A window wide enough for the board has no tabs.
        if (counts.isEmpty()) return emptyList()
        if (counts.size != 1) return listOf("${counts.size} counts on the Pinned tab's icon")
        val out = mutableListOf<String>()
        val n = counts.single()
        if (scale == 1.3f) keep(n.size.height)
        if (scale > 1.3f && n.size.height != atLarge) out += "the Pinned tab's count is ${n.size.height} px high, and $atLarge px at text size 1.3"
        for (r in all(n).flatMap { c -> mutableListOf<TextLayoutResult>().also { if (c.config.contains(SemanticsActions.GetTextLayoutResult)) c.config[SemanticsActions.GetTextLayoutResult].action?.invoke(it) } }) {
            if (r.layoutInput.density.fontScale > org.gahshomar.app.ui.TAB_COUNT_LARGEST + 0.001f) out += "the Pinned tab's count follows text size ${r.layoutInput.density.fontScale}"
        }
        return out
    }

    /** Wherever pinned dates show, the long event name of the longest date is there whole: on as
     *  many lines as it needs, none ending in "…" and none left out. */
    private fun longNameWhole(frame: SemanticsNode, title: String): List<String> {
        val pins = all(frame).firstOrNull { it.config.getOrNull(SemanticsProperties.TestTag) == "pins" } ?: return emptyList()
        val results = all(pins).flatMap { n ->
            mutableListOf<TextLayoutResult>().also { if (n.config.contains(SemanticsActions.GetTextLayoutResult)) n.config[SemanticsActions.GetTextLayoutResult].action?.invoke(it) }
        }.filter { it.layoutInput.text.text == title }
        if (results.isEmpty()) return listOf("the pinned date's long event name does not show")
        // The lines, not hasVisualOverflow: that one is also true for a text narrower than the room it was given.
        return results.filter { r ->
            (0 until r.lineCount).any { r.isLineEllipsized(it) } || r.getLineEnd(r.lineCount - 1) < title.length ||
                (0 until r.lineCount).any { r.getLineRight(it) - r.getLineLeft(it) > r.size.width + 2f } || r.multiParagraph.height > r.size.height + 0.5f
        }.map { "the pinned date's long event name is cut: on ${it.lineCount} lines" }
    }

    private fun all(n: SemanticsNode): List<SemanticsNode> = listOf(n) + n.children.flatMap { all(it) }

    private fun label(n: SemanticsNode) =
        (n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
            ?: n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: n.config.getOrNull(SemanticsProperties.TestTag) ?: "?").take(40)

    /** The controls of the frame, and every text in it. The texts are read from the [unmerged] tree: a row that
     *  can be pressed hands on only its first text in the merged one, and its other texts went unchecked. */
    private fun check(frame: SemanticsNode, unmerged: SemanticsNode, lang: Lang): List<String> {
        val out = mutableListOf<String>()
        val density = rule.density.density
        val area = frame.boundsInRoot
        val nodes = all(frame).filter { it.boundsInRoot.overlaps(area) }
        // Every text, also one scrolled out of the frame: it is laid out as it will show.
        for (n in all(unmerged)) {
            // Text: no break inside a word, no ellipsis that leaves only a few letters.
            val texts = n.config.getOrNull(SemanticsProperties.Text)
            if (texts != null && n.config.contains(SemanticsActions.GetTextLayoutResult)) {
                val results = mutableListOf<TextLayoutResult>()
                n.config[SemanticsActions.GetTextLayoutResult].action?.invoke(results)
                for (r in results) {
                    val t = r.layoutInput.text.text
                    // Persian separates with "، ": a middle dot reads like the Persian zero.
                    if ('·' in t && t.any { it in '\u0600'..'\u06FF' }) out += "middle dot in Persian text: \"${t.take(40)}\""
                    // The Persian UI writes every number in Persian digits (rule persian-digits-and-separator).
                    if (lang == Lang.FA && t.any { it in '0'..'9' }) out += "Latin digits in the Persian UI: \"${t.take(40)}\""
                    if (lang == Lang.FA && '·' in t) out += "middle dot in the Persian UI: \"${t.take(40)}\""
                    for (l in 0 until r.lineCount - 1) {
                        val e = r.getLineEnd(l)
                        if (e in 1 until t.length && t[e - 1].isLetterOrDigit() && t[e].isLetterOrDigit()) {
                            out += "text breaks inside a word: \"${t.take(40)}\""
                        }
                    }
                    val last = r.lineCount - 1
                    // Cut off without an ellipsis ("Gregoria"): the text is wider than its box.
                    val widest = (0 until r.lineCount).maxOfOrNull { r.getLineRight(it) - r.getLineLeft(it) } ?: 0f
                    val cutLines = last >= 0 && r.getLineEnd(last) < t.trimEnd().length
                    // Cut from below: the last line's letters, with what hangs under the line, reach past the
                    // box. The empty part of a tall line may.
                    val cutBelow = r.lineCount > 0 && r.lastBaseline + 0.2f * with(r.layoutInput.density) { r.layoutInput.style.fontSize.toPx() } > r.size.height + 0.5f
                    if ((widest > r.size.width + 2f || cutLines || cutBelow) && (0 until r.lineCount).none { r.isLineEllipsized(it) }) {
                        out += "text clipped: \"${t.take(40)}\""
                    }
                    // Names and dates are never shortened with "…": they wrap (rule no-overlap-any-width).
                    if ((0 until r.lineCount).any { r.isLineEllipsized(it) }) out += "text shortened with an ellipsis: \"${t.take(40)}\""
                }
            }
        }
        for (n in nodes) {
            val b = n.boundsInRoot
            // Controls: not squashed, and not under each other.
            if (n.config.contains(SemanticsActions.OnClick) && b.width > 0f) {
                // Measured size, not the part left visible at a scroll edge.
                val w = n.size.width / density
                val h = n.size.height / density
                if (w < 32f || h < 24f) out += "control squashed to ${w.toInt()}x${h.toInt()}dp: ${label(n)}"
                if (b.left < area.left - 1f || b.right > area.right + 1f) out += "control off screen sideways: ${label(n)}"
            }
        }
        // The floating action button floats over the scrolling list by design (the list has room
        // to scroll past it), so it is left out of the overlap check.
        val clicks = nodes.filter {
            it.config.contains(SemanticsActions.OnClick) && !it.boundsInRoot.isEmpty &&
                it.config.getOrNull(SemanticsProperties.TestTag) != "tour-New"
        }
        for (i in clicks.indices) for (j in i + 1 until clicks.size) {
            val a = clicks[i].boundsInRoot
            val c = clicks[j].boundsInRoot
            if (contains(a, c) || contains(c, a)) continue
            val x = a.intersect(c)
            if (x.width > 2f && x.height > 2f && x.width * x.height > 0.25f * minOf(a.width * a.height, c.width * c.height)) {
                out += "controls overlap: ${label(clicks[i])} / ${label(clicks[j])}"
            }
        }
        return out.distinct()
    }

    private fun contains(a: Rect, b: Rect) = a.left <= b.left + 1 && a.top <= b.top + 1 && a.right >= b.right - 1 && a.bottom >= b.bottom - 1
}
