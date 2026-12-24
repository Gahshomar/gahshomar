package org.gahshomar.app.glance

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.datastore.preferences.core.emptyPreferences
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.components.CircleIconButton
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import org.gahshomar.app.MainActivity
import org.gahshomar.app.R
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Item
import org.gahshomar.core.daysBetween
import org.gahshomar.core.makeMonth
import org.gahshomar.core.monthOf
import org.gahshomar.core.monthWithYear
import org.gahshomar.core.nextMonth
import org.gahshomar.core.prevMonth
import org.gahshomar.core.weekdayName
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.TextBox
import org.gahshomar.shared.measure
import org.gahshomar.shared.today

// Home-screen widgets. Glance surfaces show only the Persian date: the system already shows the
// Gregorian one. Colours are the launcher's own (GlanceTheme follows dynamic colour).

private fun openIntent(ctx: Context, action: String, day: String? = null) =
    Intent(ctx, MainActivity::class.java).setAction(action).apply { day?.let { putExtra(MainActivity.EXTRA_DAY, it) } }
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)

private class Data(ctx: Context) {
    val store = Store.get(ctx)
    val prefs = store.prefs
    val f = Fmt(prefs.lang, prefs.names)
    val today = today()
    val up: List<Item> = store.book.comingUp(today, prefs.occasions)
    fun title(it: Item) = f.itemTitle(it, store.book)
}

@Composable
private fun Dot(it: Item, size: Int = 8) {
    Box(GlanceModifier.size(size.dp).cornerRadius((size / 2).dp).background(Color(itemColor(it.kind)))) {}
}

private val dim @Composable get() = GlanceTheme.colors.onSurfaceVariant

/** The sizes of the date's lines: the weekday, the day number, the month and the year. */
private class DateSizes(val small: Float, val big: Float)

@Composable
private fun DateBlock(d: Data, z: DateSizes, compact: Boolean) {
    val p = ymdOf(d.today, CalendarKind.PERSIAN)
    val month = d.f.monthName(CalendarKind.PERSIAN, p.month.toInt())
    val on = GlanceTheme.colors.onSurface
    Column {
        Text(d.f.wday(d.today), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = (14 * z.small).sp, fontWeight = FontWeight.Medium))
        Text(d.f.num(p.day.toInt()), style = TextStyle(color = on, fontSize = z.big.sp, fontWeight = FontWeight.Normal))
        if (compact) {
            Text(month + " " + d.f.num(p.year), style = TextStyle(color = on, fontSize = (15 * z.small).sp, fontWeight = FontWeight.Medium))
        } else {
            Text(month, style = TextStyle(color = on, fontSize = (16 * z.small).sp, fontWeight = FontWeight.Medium))
            Text(d.f.num(p.year), style = TextStyle(color = dim, fontSize = (15 * z.small).sp))
        }
    }
}

/** What [DateBlock] needs at sizes [z]. */
private fun dateBox(context: Context, d: Data, z: DateSizes, compact: Boolean): List<TextBox> {
    val p = ymdOf(d.today, CalendarKind.PERSIAN)
    val month = d.f.monthName(CalendarKind.PERSIAN, p.month.toInt())
    return listOf(d.f.wday(d.today) to 14 * z.small, d.f.num(p.day.toInt()) to z.big, *(
        if (compact) arrayOf(month + " " + d.f.num(p.year) to 15 * z.small) else arrayOf(month to 16 * z.small, d.f.num(p.year) to 15 * z.small)
        )).map { (t, sp) -> measure(context, t, sp, bold = true) }
}

/** The largest date that fits [room] dp of height: first the day number gives way, then the other lines. */
private fun dateSizes(context: Context, d: Data, room: Float, compact: Boolean): DateSizes {
    // Persian digits need more line height: keep the block about the same height in both languages.
    val k = if (d.f.rtl) 0.75f else 1f
    val sizes = listOf(44f to 1f, 38f to 1f, 32f to 1f, 28f to 1f, 28f to 0.85f, 24f to 0.75f, 20f to 0.65f, 16f to 0.55f, 13f to 0.45f, 10f to 0.35f, 8f to 0.28f).map { (b, small) -> DateSizes(small, b * k) }
    return sizes.firstOrNull { z -> dateBox(context, d, z, compact).sumOf { it.height.toDouble() } <= room } ?: sizes.last()
}

/** Small (2×2) "Today": the Persian date only (rule glance-persian-only). Tap opens the app. */
class TodayWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent { TodayUi(context) }
    }

    override suspend fun providePreview(context: Context, widgetCategory: Int) {
        provideContent { TodayUi(context) }
    }
}

@Composable
private fun TodayUi(context: Context) {
    // Read inside the composition: an update of a running session recomposes it.
    val d = Data(context)
    GlanceTheme {
        Column(
            GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(16.dp)
                .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_TODAY)))
                .semantics { contentDescription = d.f.wday(d.today) + " " + d.f.persianLong(d.today) },
        ) {
            DateBlock(d, dateSizes(context, d, LocalSize.current.height.value - 32, compact = true), compact = true)
        }
    }
}

/** Medium (4×2) "Coming up": the Persian date, the next items with countdowns, and "+" for a new event. */
class ComingUpWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent { ComingUpUi(context) }
    }

    override suspend fun providePreview(context: Context, widgetCategory: Int) {
        provideContent { ComingUpUi(context) }
    }
}

@Composable
private fun ComingUpUi(context: Context) {
    // Read inside the composition: an update of a running session recomposes it.
    val d = Data(context)
    GlanceTheme {
        val size = LocalSize.current
        val height = size.height.value - 32
        val date = dateSizes(context, d, height, compact = false)
        val dateWidth = dateBox(context, d, date, compact = false).maxOf { it.width }
        val width = size.width.value - 32 - dateWidth - 16
        // The heading and "+" give way when the next name would not fit whole under them.
        val head = d.up.isEmpty() || chip(d, d.up[0], context, width).height + CHIP_GAP <= height - 38
        Row(
            GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(16.dp)
                .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_TODAY))),
        ) {
            DateBlock(d, date, compact = false)
            Spacer(GlanceModifier.width(16.dp))
            Column(GlanceModifier.defaultWeight()) {
                if (head) {
                    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(d.f.t.widgetComingUp, GlanceModifier.defaultWeight(), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 14.sp, fontWeight = FontWeight.Medium))
                        CircleIconButton(
                            imageProvider = ImageProvider(R.drawable.ic_shortcut_add), contentDescription = d.f.t.editorNew,
                            onClick = actionStartActivity(openIntent(context, MainActivity.ACTION_NEW_EVENT)),
                            modifier = GlanceModifier.size(32.dp),
                        )
                    }
                    Spacer(GlanceModifier.height(6.dp))
                }
                if (d.up.isEmpty()) Text(d.f.t.nothingComingUp, style = TextStyle(color = dim, fontSize = 13.sp))
                chips(d, d.up.take(6), context, width, room = if (head) height - 38 else height).forEach { ItemChip(d, it, context) }
            }
        }
    }
}

/** How an item is drawn: its countdown beside the name, or under it when that is what a long name needs. */
private class Chip(val item: Item, val lines: Int, val under: Boolean, val height: Float, val scale: Float)

private const val CHIP_GAP = 4f

/**
 * The lowest chip [width] dp wide that shows the item's whole name. When that is higher than
 * [room], the text gets smaller, down to 11 dp letters; only then does the name end in "…".
 */
private fun chip(d: Data, item: Item, context: Context, width: Float, room: Float = Float.MAX_VALUE): Chip {
    val letters = 13 * context.resources.configuration.fontScale
    val scales = listOf(1f, 0.92f, 0.85f, 0.75f, 0.65f, 0.55f, 0.45f).filter { it == 1f || letters * it >= 11 }
    return scales.firstNotNullOfOrNull { k -> chipAt(d, item, context, width, room, k).takeIf { it.second }?.first } ?: chipAt(d, item, context, width, room, scales.last()).first
}

/** The chip at text scale [k], and whether it is whole. */
private fun chipAt(d: Data, item: Item, context: Context, width: Float, room: Float, k: Float): Pair<Chip, Boolean> {
    val text = width - 36 // the paddings, the dot and its space
    val left = measure(context, d.f.countdownShort(d.today, item.date), 12 * k, bold = true)
    // A little slack: the launcher's own font may be a touch wider.
    val beside = measure(context, d.title(item), 13 * k, text - left.width - 12)
    val under = measure(context, d.title(item), 13 * k, text - 4)
    val isUnder = text - left.width < 60 || beside.height > under.height + left.height
    val name = if (isUnder) under else beside
    val rest = 10 + if (isUnder) left.height else 0f
    val line = name.height / name.lines
    val lines = name.lines.coerceAtMost(((room - rest) / line).toInt().coerceAtLeast(1))
    val height = (lines * line + rest).coerceAtLeast(34f)
    return Chip(item, lines, isUnder, height, k) to (lines == name.lines && height <= room)
}

/** The first of [items] in as much of [room] dp as there is, then those that still fit whole. */
private fun chips(d: Data, items: List<Item>, context: Context, width: Float, room: Float): List<Chip> {
    var left = room
    return items.mapIndexed { n, it -> if (n == 0) chip(d, it, context, width, room - CHIP_GAP) else chip(d, it, context, width) }
        .takeWhile { c -> (left == room || c.height + CHIP_GAP <= left).also { left -= c.height + CHIP_GAP } }
}

@Composable
private fun ItemChip(d: Data, chip: Chip, context: Context) {
    val it = chip.item
    @Composable fun countdown() =
        Text(d.f.countdownShort(d.today, it.date), maxLines = 1, style = TextStyle(color = GlanceTheme.colors.primary, fontSize = (12 * chip.scale).sp, fontWeight = FontWeight.Medium))
    Row(
        GlanceModifier.fillMaxWidth().padding(bottom = CHIP_GAP.dp),
    ) {
        Row(
            GlanceModifier.fillMaxWidth().height(chip.height.dp).background(GlanceTheme.colors.secondaryContainer).cornerRadius(12.dp).padding(horizontal = 10.dp)
                .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, it.date))),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Dot(it)
            Spacer(GlanceModifier.width(8.dp))
            Column(GlanceModifier.defaultWeight()) {
                Text(d.title(it), maxLines = chip.lines, style = TextStyle(color = GlanceTheme.colors.onSecondaryContainer, fontSize = (13 * chip.scale).sp))
                if (chip.under) countdown()
            }
            if (!chip.under) {
                Spacer(GlanceModifier.width(8.dp))
                countdown()
            }
        }
    }
}

private val K_CAL = stringPreferencesKey("cal")
private val K_YEAR = intPreferencesKey("year")
private val K_MONTH = intPreferencesKey("month")
private val K_SEL = stringPreferencesKey("sel")
private val K_MODE = stringPreferencesKey("mode") // "days" or "months"
private val K_ON = stringPreferencesKey("on") // the day the state above was saved; stale the next day

/**
 * Large "Month" (4×3 up to 5×5): interactive. Persian/Gregorian switch, the month title (tap
 * for the 12 months as a 3×4 grid), ‹ ›, Today; tap a day to see its Persian date and countdown.
 * Opens on the Persian month in both languages.
 */
class MonthWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact
    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            GlanceTheme { MonthContent(context, currentState()) }
        }
    }

    override suspend fun providePreview(context: Context, widgetCategory: Int) {
        provideContent {
            GlanceTheme { MonthContent(context, androidx.datastore.preferences.core.emptyPreferences()) }
        }
    }
}

@Composable
private fun MonthContent(context: Context, saved: Preferences) {
    val d = Data(context)
    // A selection or month from an earlier day is dropped: the widget follows today again.
    val st = if (saved[K_ON] == d.today) saved else emptyPreferences().toMutablePreferences().apply { saved[K_CAL]?.let { this[K_CAL] = it } }
    val f = d.f
    val cal = st[K_CAL]?.let { runCatching { CalendarKind.valueOf(it) }.getOrNull() } ?: CalendarKind.PERSIAN
    val sel = st[K_SEL] ?: d.today
    val month = st[K_YEAR]?.let { y -> st[K_MONTH]?.let { m -> runCatching { makeMonth(cal, y, m.toUByte()) }.getOrNull() } } ?: monthOf(cal, sel)
    val months = st[K_MODE] == "months"
    val size = LocalSize.current
    val bg = GlanceTheme.colors.widgetBackground
    val width = size.width.value - 24
    val grid = d.store.book.monthGrid(month, d.prefs.week, d.today, d.prefs.occasions)
    val weeks = grid.days.chunked(7)
    val weekdayH = measure(context, weekdayName(grid.weekdays[0], f.lang, true).take(1), 11f).height

    // Top line: the selected day's Persian date, and its first item with a countdown; the calendar
    // switch is beside them, or under them on a narrow widget.
    val date = f.wday(sel) + " " + f.persianLong(sel)
    val up = d.store.book.comingUp(sel, d.prefs.occasions)
    val next = up.firstOrNull()?.let { d.title(it) + f.sep + f.countdown(sel, it.date, sel == d.today) }
    val kinds = listOf(CalendarKind.PERSIAN, CalendarKind.GREGORIAN)
    fun switchW(sp: Float) = kinds.sumOf { measure(context, f.calName(it), sp, bold = true).width + 24.0 }.toFloat()
    val segSp = listOf(12f, 10f, 8f).firstOrNull { switchW(it) <= width } ?: 6f
    val segH = kinds.maxOf { measure(context, f.calName(it), segSp, bold = true).height }.coerceAtLeast(30f)
    val switchUnder = width - switchW(segSp) < 130
    val headW = (if (switchUnder) width else width - switchW(segSp)) - 6
    val dateBox = measure(context, date, 14f, headW, bold = true)
    val nextBox = next?.let { measure(context, it, 12f, headW) }

    // ‹ title › Today, with narrower buttons when they need it, and no Today when even those don't fit.
    val title = (if (months) f.num(month.year) else f.monthTitle(month)) + if (months) " ▴" else " ▾"
    val labels = measure(context, title, 14f, bold = true).width + measure(context, f.t.today, 14f, bold = true).width
    val pad = if (labels + 4 * 12 + 2 * 40 + 8 <= width) 12 else 7
    val arrow = if (pad == 12) 40 else 30
    val showToday = labels + 4 * pad + 2 * arrow + 8 <= width
    val pillH = measure(context, title, 14f, bold = true).height.coerceAtLeast(36f)
    val smallest = if (months) 4 * 28f else weekdayH + weeks.size * 20
    // On a narrow and short widget the days come before the calendar switch, which the app has too.
    val switchFits = !switchUnder || size.height.value - 24 - pillH - 10 - dateBox.height - (nextBox?.let { it.height / it.lines } ?: 0f) - segH - 6 >= smallest
    val navH = pillH + 10 + if (switchUnder && switchFits) segH + 6 else 0f

    // The grid gets at least its smallest size: a long next name is shortened only for that.
    val room = size.height.value - 26 - navH // the paddings, and 2 dp for rounding
    val nextLines = nextBox?.let { b -> (b.lines downTo 1).firstOrNull { room - dateBox.height - b.height / b.lines * it >= smallest } ?: 1 } ?: 0
    val headH = (dateBox.height + if (nextBox == null) 0f else nextBox.height / nextBox.lines * nextLines).coerceAtLeast(if (switchUnder) 0f else segH)

    // "Coming up" under the grid, two items or one, when they fit whole and the grid stays easy to tap.
    val good = if (months) 4 * 36f else weekdayH + weeks.size * 27
    val listHead = 4 + measure(context, f.t.widgetComingUp, 13f, bold = true).height
    val list = (2 downTo 1).map { n -> up.take(n).map { chip(d, it, context, width) } }
        .firstOrNull { l -> l.isNotEmpty() && room - headH - listHead - l.sumOf { it.height + CHIP_GAP.toDouble() } >= good } ?: emptyList()
    val gridH = room - headH - if (list.isEmpty()) 0f else listHead + list.sumOf { it.height + CHIP_GAP.toDouble() }.toFloat()

    Column(GlanceModifier.fillMaxSize().background(bg).cornerRadius(24.dp).padding(12.dp)) {
        @Composable fun switch() {
            Seg(f.calName(CalendarKind.PERSIAN), cal == CalendarKind.PERSIAN, act(Nav.CAL, CalendarKind.PERSIAN.name), segH, segSp)
            Seg(f.calName(CalendarKind.GREGORIAN), cal == CalendarKind.GREGORIAN, act(Nav.CAL, CalendarKind.GREGORIAN.name), segH, segSp)
        }
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(GlanceModifier.defaultWeight().clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, sel)))) {
                Text(date, maxLines = dateBox.lines, style = TextStyle(color = GlanceTheme.colors.onSurface, fontSize = 14.sp, fontWeight = FontWeight.Medium))
                if (next != null) Text(next, maxLines = nextLines, style = TextStyle(color = dim, fontSize = 12.sp))
            }
            if (!switchUnder) switch()
        }
        // One child: a Glance column keeps at most 10.
        Column(GlanceModifier.fillMaxWidth()) {
            if (switchUnder && switchFits) Row(GlanceModifier.padding(top = 6.dp)) { switch() }
            Spacer(GlanceModifier.height(6.dp))
            Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Pill(title, true, act(Nav.MODE, if (months) "days" else "months"), pillH, pad)
                Spacer(GlanceModifier.defaultWeight())
                Pill("‹", false, act(Nav.STEP, "-1"), pillH, pad, arrow)
                Spacer(GlanceModifier.width(4.dp))
                Pill("›", false, act(Nav.STEP, "1"), pillH, pad, arrow)
                if (showToday) {
                    Spacer(GlanceModifier.width(4.dp))
                    Pill(f.t.today, false, act(Nav.TODAY, ""), pillH, pad)
                }
            }
            Spacer(GlanceModifier.height(4.dp))
        }
        if (months) {
            val rowH = (gridH / 4).coerceAtMost(48f)
            val names = (1..12).map { f.monthName(cal, it) }
            val nameSp = listOf(13f, 12f, 11f, 10f, 9f, 8f, 7f).firstOrNull { sp -> names.all { n -> measure(context, n, sp).let { it.width <= width / 3 - 6 && it.height <= rowH - 4 } } } ?: 6f
            // Its own column, like the weeks below: a Glance column keeps at most 10 children.
            Column(GlanceModifier.fillMaxWidth()) {
            for (r in 0 until 4) {
                Row(GlanceModifier.fillMaxWidth().padding(vertical = 2.dp)) {
                    for (c in 0 until 3) {
                        val m = r * 3 + c + 1
                        val on = m == month.month.toInt()
                        Box(
                            GlanceModifier.defaultWeight().height((rowH - 4).dp).padding(horizontal = 2.dp),
                        ) {
                            Box(
                                GlanceModifier.fillMaxSize().cornerRadius(16.dp).background(if (on) GlanceTheme.colors.primary else GlanceTheme.colors.surfaceVariant)
                                    .clickable(act(Nav.MONTH, m.toString())),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(f.monthName(cal, m), maxLines = 1, style = TextStyle(color = if (on) GlanceTheme.colors.onPrimary else GlanceTheme.colors.onSurface, fontSize = nameSp.sp))
                            }
                        }
                    }
                }
            }
            }
        } else {
            val cellH = ((gridH - weekdayH) / weeks.size).coerceIn(12f, 44f)
            val daySp = listOf(12f, 11f, 10f, 9f, 8f, 7f, 6f).firstOrNull { measure(context, f.num(30), it, bold = true).height <= cellH } ?: 5f
            val dayH = measure(context, f.num(30), daySp, bold = true).height
            val dots = dayH + 3 <= cellH
            // The round mark: at most 30 dp, but never less than its number and event dot need.
            val mark = maxOf((cellH - 6).coerceAtMost(30f), dayH + if (dots) 3 else 0)
            // Its own column: a Glance column keeps at most 10 children, and a 6-week month
            // with its header rows went past that, dropping the last week (30 Azar, Yalda).
            Column(GlanceModifier.fillMaxWidth()) {
            Row(GlanceModifier.fillMaxWidth()) {
                grid.weekdays.forEach { w ->
                    Text(weekdayName(w, f.lang, true).take(1), GlanceModifier.defaultWeight(), style = TextStyle(color = dim, fontSize = 11.sp, textAlign = androidx.glance.text.TextAlign.Center))
                }
            }
            weeks.forEach { week ->
                Row(GlanceModifier.fillMaxWidth()) {
                    week.forEach { g ->
                        val isSel = g.date == sel
                        Box(GlanceModifier.defaultWeight().height(cellH.dp).clickable(act(Nav.SELECT, g.date)), contentAlignment = Alignment.Center) {
                            Box(
                                GlanceModifier.size(mark.dp).cornerRadius((mark / 2).dp).background(
                                    when {
                                        isSel -> GlanceTheme.colors.primary
                                        g.isToday -> GlanceTheme.colors.primaryContainer
                                        else -> ColorProvider(Color.Transparent)
                                    },
                                ),
                                contentAlignment = Alignment.Center,
                            ) {
                                // The event mark is a small round box under the number, never a "·" beside it:
                                // next to a Persian number a dot reads as the digit zero.
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text(
                                        f.num(g.dayOfMonth.toInt()),
                                        style = TextStyle(
                                            fontSize = daySp.sp, textAlign = androidx.glance.text.TextAlign.Center,
                                            fontWeight = if (isSel || g.isToday) FontWeight.Bold else FontWeight.Normal,
                                            color = when {
                                                isSel -> GlanceTheme.colors.onPrimary
                                                g.isToday -> GlanceTheme.colors.onPrimaryContainer
                                                !g.inMonth -> GlanceTheme.colors.outline
                                                else -> GlanceTheme.colors.onSurface
                                            },
                                        ),
                                    )
                                    if (dots && (g.hasEvents || g.hasOccasions)) {
                                        Box(GlanceModifier.size(3.dp).cornerRadius(2.dp).background(if (isSel) GlanceTheme.colors.onPrimary else GlanceTheme.colors.primary)) {}
                                }
                                }
                            }
                        }
                    }
                }
            }
            }
        }
        if (list.isNotEmpty()) {
            Spacer(GlanceModifier.height(4.dp))
            Text(f.t.widgetComingUp, style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 13.sp, fontWeight = FontWeight.Medium))
            list.forEach { ItemChip(d, it, context) }
        }
    }
}

@Composable
private fun Seg(label: String, on: Boolean, action: androidx.glance.action.Action, height: Float, sp: Float) {
    Box(
        GlanceModifier.height(height.dp).padding(start = 4.dp),
    ) {
        Box(
            GlanceModifier.fillMaxHeight().cornerRadius(15.dp)
                .background(if (on) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant)
                .padding(horizontal = 10.dp).clickable(action),
            contentAlignment = Alignment.Center,
        ) {
            Text(label, maxLines = 1, style = TextStyle(fontSize = sp.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal, color = if (on) GlanceTheme.colors.onSecondaryContainer else GlanceTheme.colors.onSurfaceVariant))
        }
    }
}

@Composable
private fun Pill(label: String, strong: Boolean, action: androidx.glance.action.Action, height: Float, pad: Int, width: Int = 0) {
    Box(
        (if (width > 0) GlanceModifier.width(width.dp) else GlanceModifier).height(height.dp).cornerRadius(18.dp)
            .background(if (strong) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant)
            .padding(horizontal = (if (width > 0) 0 else pad).dp).clickable(action),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, maxLines = 1, style = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.Medium, color = if (strong) GlanceTheme.colors.onSecondaryContainer else GlanceTheme.colors.primary))
    }
}

private object Nav {
    const val CAL = "cal"; const val MODE = "mode"; const val STEP = "step"; const val TODAY = "today"; const val MONTH = "month"; const val SELECT = "select"
}

private val KIND = ActionParameters.Key<String>("kind")
private val VALUE = ActionParameters.Key<String>("value")
private fun act(kind: String, value: String) = actionRunCallback<MonthWidgetAction>(actionParametersOf(KIND to kind, VALUE to value))

/** Handles taps in the Month widget: its state is per widget, the app is not opened. */
class MonthWidgetAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val kind = parameters[KIND] ?: return
        val v = parameters[VALUE] ?: ""
        val t = today()
        updateAppWidgetState(context, glanceId) { p ->
            if (p[K_ON] != t) { p.remove(K_SEL); p.remove(K_YEAR); p.remove(K_MONTH); p.remove(K_MODE) }
            p[K_ON] = t
            val cal = p[K_CAL]?.let { runCatching { CalendarKind.valueOf(it) }.getOrNull() } ?: CalendarKind.PERSIAN
            val sel = p[K_SEL] ?: t
            val cur = p[K_YEAR]?.let { y -> p[K_MONTH]?.let { m -> runCatching { makeMonth(cal, y, m.toUByte()) }.getOrNull() } } ?: monthOf(cal, sel)
            fun show(m: org.gahshomar.core.Month) { p[K_YEAR] = m.year; p[K_MONTH] = m.month.toInt() }
            when (kind) {
                Nav.CAL -> { val c = CalendarKind.valueOf(v); p[K_CAL] = c.name; show(monthOf(c, sel)) }
                Nav.MODE -> p[K_MODE] = v
                Nav.STEP -> if (p[K_MODE] == "months") show(monthWithYear(cur, cur.year + v.toInt())) else show(if (v == "1") nextMonth(cur) else prevMonth(cur))
                Nav.TODAY -> { p.remove(K_SEL); p.remove(K_YEAR); p.remove(K_MONTH); p[K_MODE] = "days" }
                Nav.MONTH -> { show(makeMonth(cal, cur.year, v.toUByte())); p[K_MODE] = "days" }
                Nav.SELECT -> { p[K_SEL] = v; if (daysBetween(cur.firstDay, v) !in 0 until cur.length.toInt()) show(monthOf(cal, v)) }
            }
        }
        MonthWidget().update(context, glanceId)
    }
}

class TodayWidgetReceiver : GlanceAppWidgetReceiver() { override val glanceAppWidget: GlanceAppWidget = TodayWidget() }
class ComingUpWidgetReceiver : GlanceAppWidgetReceiver() { override val glanceAppWidget: GlanceAppWidget = ComingUpWidget() }
class MonthWidgetReceiver : GlanceAppWidgetReceiver() { override val glanceAppWidget: GlanceAppWidget = MonthWidget() }
