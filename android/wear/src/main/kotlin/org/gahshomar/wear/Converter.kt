package org.gahshomar.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.hierarchicalFocusGroup
import androidx.wear.compose.foundation.requestFocusOnHierarchyActive
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Picker
import androidx.wear.compose.material3.PickerState
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Lang
import org.gahshomar.core.clampDay
import org.gahshomar.core.fromYmd
import org.gahshomar.core.makeMonth
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt

internal enum class Part { DAY, MONTH, YEAR }

/** The converter covers the Persian years 1201 to 1599, as in the Garmin app. */
private val FIRST = fromYmd(CalendarKind.PERSIAN, 1201, 1u, 1u)
private val LAST = clampDay(makeMonth(CalendarKind.PERSIAN, 1599, 12u), 31u)

/** The value of `part` in the date `iso`, and the values it can take there. */
internal fun valueAndRange(iso: String, cal: CalendarKind, part: Part): Pair<Int, IntRange> {
    val d = ymdOf(iso, cal)
    return when (part) {
        // As long as the month is: a Persian month of 1290 to 1303 can have 32 days.
        Part.DAY -> d.day.toInt() to 1..makeMonth(cal, d.year, d.month).length.toInt()
        Part.MONTH -> d.month.toInt() to 1..12
        Part.YEAR -> d.year to ymdOf(FIRST, cal).year..ymdOf(LAST, cal).year
    }
}

/** `iso` with one part of its date in `cal` changed; the day stays inside the month (31 Shahrivar and one month on is 30 Mehr). */
internal fun withPart(iso: String, cal: CalendarKind, part: Part, to: Int): String {
    val d = ymdOf(iso, cal)
    val month = makeMonth(cal, if (part == Part.YEAR) to else d.year, if (part == Part.MONTH) to.toUByte() else d.month)
    return clampDay(month, if (part == Part.DAY) to.toUByte() else d.day).coerceIn(FIRST, LAST)
}

/** The size of one part on a watch `k` of the way from the board's small one (192 dp) to its large one (227 dp). */
internal fun partSize(part: Part, k: Float) = DpSize(
    when (part) { Part.DAY -> 31 + 7 * k; Part.MONTH -> 84 + 6 * k; Part.YEAR -> 45 + 7 * k }.dp, (32 + 6 * k).dp,
)
internal fun scaleOf(screenWidthDp: Int) = ((screenWidthDp - 192) / 35f).coerceIn(-0.3f, 2f)

/**
 * The converter: the same day in both calendars, with its weekday between them (canvas board
 * Android-Wear). Every part of both dates is one of Wear OS's own pickers, one value high: tap it,
 * then turn the crown or bezel, or slide a finger on it; the other date follows at once.
 */
@Composable
fun ConverterScreen(fmt: Fmt, day: String, today: String = day) {
    var date by rememberSaveable { mutableStateOf(day.coerceIn(FIRST, LAST)) }
    // A new day moves the date along only while it is still on the old today (as the phone app's selected day does).
    var was by rememberSaveable { mutableStateOf(today) }
    LaunchedEffect(today) {
        if (date == was) date = today.coerceIn(FIRST, LAST)
        was = today
    }
    var chosen by rememberSaveable { mutableIntStateOf(0) } // 0 to 2 the Persian date's parts, 3 to 5 the Gregorian one's
    val k = scaleOf(LocalConfiguration.current.screenWidthDp)
    // Large text grows the dates; the small lines around them grow only where the clock leaves room.
    val fontScale = LocalDensity.current.fontScale
    val small = { size: Float -> (size * minOf(fontScale, 1f + 0.24f * k.coerceIn(0f, 1f)) / fontScale).sp }
    ScreenScaffold {
        Column(
            Modifier.fillMaxSize().testTag("converter"),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
        ) {
            val row = @Composable { cal: CalendarKind, first: Int ->
                Row(Modifier.clip(CircleShape).background(MaterialTheme.colorScheme.surfaceContainer).padding(4.dp)) {
                    Part.entries.forEachIndexed { i, part ->
                        PartPicker(fmt, date, cal, part, k, chosen == first + i, choose = { chosen = first + i }) { date = it }
                    }
                }
            }
            val name = @Composable { cal: CalendarKind ->
                Text(fmt.calName(cal), fontSize = small(13 + k), lineHeight = small(17 + 3 * k), color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
            }
            name(CalendarKind.PERSIAN)
            row(CalendarKind.PERSIAN, 0)
            Text(
                fmt.wday(date), fontSize = small(14 + k), lineHeight = small(22 + 4 * k), fontWeight = FontWeight.Medium,
                color = MaterialTheme.colorScheme.primary, maxLines = 1, modifier = Modifier.testTag("weekday"),
            )
            row(CalendarKind.GREGORIAN, 3)
            name(CalendarKind.GREGORIAN)
        }
    }
}

@Composable
private fun PartPicker(fmt: Fmt, date: String, cal: CalendarKind, part: Part, k: Float, chosen: Boolean, choose: () -> Unit, change: (String) -> Unit) {
    val (at, range) = valueAndRange(date, cal, part)
    val state = remember { PickerState(range.count(), at - range.first, shouldRepeatOptions = part != Part.YEAR) }
    val now by rememberUpdatedState(date)
    val isChosen by rememberUpdatedState(chosen)
    val onChange by rememberUpdatedState(change)
    val onChoose by rememberUpdatedState(choose)
    LaunchedEffect(state) {
        // The picker being turned sets the date; the five others, and one stopped between, follow it.
        snapshotFlow { Triple(state.selectedOptionIndex, state.isScrollInProgress, now to isChosen) }.collect { (index, moving, _) ->
            val (value, values) = valueAndRange(now, cal, part)
            if (state.numberOfOptions != values.count()) state.numberOfOptions = values.count()
            if (index == value - values.first) return@collect
            if (isChosen && moving) onChange(withPart(now, cal, part, values.first + index)) else state.scrollToOption(value - values.first)
        }
    }
    val text = { index: Int -> if (part == Part.MONTH) fmt.monthName(cal, index + 1) else fmt.num(range.first + index) }
    val label = when (part) { Part.DAY -> fmt.t.day; Part.MONTH -> fmt.t.month; Part.YEAR -> fmt.t.year }
    val size = partSize(part, k)
    Picker(
        state, contentDescription = { listOf(fmt.calName(cal), label, text(at - range.first)).joinToString(if (fmt.lang == Lang.FA) "، " else ", ") },
        modifier = Modifier.size(size).clip(CircleShape)
            .background(if (chosen) MaterialTheme.colorScheme.primary else Color.Transparent)
            // As in Google's PickerGroup: a touch chooses the picker under it, which then has the crown.
            .pointerInput(chosen) { if (!chosen) awaitEachGesture { awaitFirstDown(); onChoose() } }
            .hierarchicalFocusGroup(chosen).requestFocusOnHierarchyActive()
            .testTag((if (cal == CalendarKind.PERSIAN) "persian-" else "gregorian-") + part.name.lowercase()),
        readOnly = !chosen, onSelected = choose, gradientRatio = 0f, gradientColor = Color.Unspecified,
    ) { index -> PartText(text(index), k, size, if (chosen) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface) }
}

/** Long names shrink to fit; none is ever cut. */
@Composable
internal fun PartText(text: String, k: Float, size: DpSize, color: Color) =
    Box(Modifier.size(size).padding(horizontal = (2 + k).dp), contentAlignment = Alignment.Center) {
        BasicText(
            text, maxLines = 1, softWrap = false,
            autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = (18 + 2 * k).sp, stepSize = 0.5.sp),
            style = MaterialTheme.typography.titleMedium.copy(color = color, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center),
        )
    }
