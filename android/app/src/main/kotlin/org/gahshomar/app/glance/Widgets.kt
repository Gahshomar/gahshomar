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

@Composable
private fun DateBlock(d: Data, bigSize: Int, compact: Boolean) {
    val p = ymdOf(d.today, CalendarKind.PERSIAN)
    Column {
        Text(d.f.wday(d.today), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 14.sp, fontWeight = FontWeight.Medium))
        // Persian digits need more line height: keep the block the same height in both languages.
        val big = if (d.f.rtl) bigSize * 3 / 4 else bigSize
        Text(d.f.num(p.day.toInt()), style = TextStyle(color = GlanceTheme.colors.onSurface, fontSize = big.sp, fontWeight = FontWeight.Normal))
        if (compact) {
            Text(d.f.monthName(CalendarKind.PERSIAN, p.month.toInt()) + " " + d.f.num(p.year), style = TextStyle(color = GlanceTheme.colors.onSurface, fontSize = 15.sp, fontWeight = FontWeight.Medium))
        } else {
            Text(d.f.monthName(CalendarKind.PERSIAN, p.month.toInt()), style = TextStyle(color = GlanceTheme.colors.onSurface, fontSize = 16.sp, fontWeight = FontWeight.Medium))
            Text(d.f.num(p.year), style = TextStyle(color = dim, fontSize = 15.sp))
        }
    }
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
            DateBlock(d, 44, compact = true)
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
        Row(
            GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(16.dp)
                .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_TODAY))),
        ) {
            DateBlock(d, 44, compact = false)
            Spacer(GlanceModifier.width(16.dp))
            Column(GlanceModifier.defaultWeight()) {
                Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(d.f.t.widgetComingUp, GlanceModifier.defaultWeight(), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 14.sp, fontWeight = FontWeight.Medium))
                    CircleIconButton(
                        imageProvider = ImageProvider(R.drawable.ic_shortcut_add), contentDescription = d.f.t.editorNew,
                        onClick = actionStartActivity(openIntent(context, MainActivity.ACTION_NEW_EVENT)),
                        modifier = GlanceModifier.size(32.dp),
                    )
                }
                Spacer(GlanceModifier.height(6.dp))
                if (d.up.isEmpty()) Text(d.f.t.nothingComingUp, style = TextStyle(color = dim, fontSize = 13.sp))
                // What the paddings, the date, the dot and the countdown leave for a name.
                ItemChips(d, d.up.take(6), context, nameWidth = size.width.value - 208, room = size.height.value - 72)
            }
        }
    }
}

/** As many chips as fit [room] dp, at least one. */
@Composable
private fun ItemChips(d: Data, items: List<Item>, context: Context, nameWidth: Float, room: Float) {
    var left = room
    for ((n, it) in items.withIndex()) {
        val lines = nameLines(context, d.title(it), nameWidth)
        left -= chipHeight(lines) + 4
        if (n > 0 && left < 0) break
        ItemChip(d, it, context, lines)
    }
}

private fun chipHeight(lines: Int) = 16 + 18 * lines

/** How many lines a chip's name takes in [width] dp, up to three; a longer name gets a taller chip. */
private fun nameLines(context: Context, name: String, width: Float): Int {
    val m = context.resources.displayMetrics
    val paint = android.text.TextPaint().apply { textSize = android.util.TypedValue.applyDimension(android.util.TypedValue.COMPLEX_UNIT_SP, 13f, m) }
    return android.text.StaticLayout.Builder.obtain(name, 0, name.length, paint, (width * m.density).toInt().coerceAtLeast(1)).build().lineCount.coerceAtMost(3)
}

@Composable
private fun ItemChip(d: Data, it: Item, context: Context, lines: Int) {
    Row(
        GlanceModifier.fillMaxWidth().padding(bottom = 4.dp),
    ) {
        Row(
            GlanceModifier.fillMaxWidth().height(chipHeight(lines).dp).background(GlanceTheme.colors.secondaryContainer).cornerRadius(12.dp).padding(horizontal = 10.dp)
                .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, it.date))),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Dot(it)
            Spacer(GlanceModifier.width(8.dp))
            Text(d.title(it), GlanceModifier.defaultWeight(), maxLines = lines, style = TextStyle(color = GlanceTheme.colors.onSecondaryContainer, fontSize = 13.sp))
            Spacer(GlanceModifier.width(8.dp))
            Text(d.f.countdownShort(d.today, it.date), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 12.sp, fontWeight = FontWeight.Medium))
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
    Column(GlanceModifier.fillMaxSize().background(bg).cornerRadius(24.dp).padding(12.dp)) {
        // Top line: the selected day's Persian date, and its first item with a countdown.
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(GlanceModifier.defaultWeight().clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, sel)))) {
                Text(f.wday(sel) + " " + f.persianLong(sel), maxLines = 1, style = TextStyle(color = GlanceTheme.colors.onSurface, fontSize = 14.sp, fontWeight = FontWeight.Medium))
                val first = d.store.book.comingUp(sel, d.prefs.occasions).firstOrNull()
                if (first != null) Text(d.title(first) + f.sep + f.countdown(sel, first.date, sel == d.today), maxLines = 2, style = TextStyle(color = dim, fontSize = 12.sp))
            }
            Seg(f.calName(CalendarKind.PERSIAN), cal == CalendarKind.PERSIAN, act(Nav.CAL, CalendarKind.PERSIAN.name))
            Seg(f.calName(CalendarKind.GREGORIAN), cal == CalendarKind.GREGORIAN, act(Nav.CAL, CalendarKind.GREGORIAN.name))
        }
        Spacer(GlanceModifier.height(6.dp))
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Pill((if (months) f.num(month.year) else f.monthTitle(month)) + if (months) " ▴" else " ▾", true, act(Nav.MODE, if (months) "days" else "months"))
            Spacer(GlanceModifier.defaultWeight())
            Pill("‹", false, act(Nav.STEP, "-1"), 40)
            Spacer(GlanceModifier.width(4.dp))
            Pill("›", false, act(Nav.STEP, "1"), 40)
            Spacer(GlanceModifier.width(4.dp))
            Pill(f.t.today, false, act(Nav.TODAY, ""))
        }
        Spacer(GlanceModifier.height(4.dp))
        val listRows = if (size.height.value > 380) 2 else if (size.height.value > 300) 1 else 0
        // The list costs its "Coming up" heading (22dp) as well as 38dp per row.
        // Persian lines are taller: the header and the heading take about 16dp more.
        val gridH = size.height.value - 24 - 44 - 46 - listRows * 38 - (if (listRows > 0) 22 else 0) - (if (f.rtl) 16 else 0)
        if (months) {
            val rowH = (gridH / 4).coerceAtMost(48f)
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
                                Text(f.monthName(cal, m), maxLines = 1, style = TextStyle(color = if (on) GlanceTheme.colors.onPrimary else GlanceTheme.colors.onSurface, fontSize = 13.sp))
                            }
                        }
                    }
                }
            }
            }
        } else {
            val grid = d.store.book.monthGrid(month, d.prefs.week, d.today, d.prefs.occasions)
            val weeks = grid.days.chunked(7)
            val cellH = ((gridH - 18) / weeks.size).coerceIn(20f, 44f)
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
                            val c = (cellH - 6).coerceAtMost(30f)
                            Box(
                                GlanceModifier.size(c.dp).cornerRadius((c / 2).dp).background(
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
                                            fontSize = 12.sp, textAlign = androidx.glance.text.TextAlign.Center,
                                            fontWeight = if (isSel || g.isToday) FontWeight.Bold else FontWeight.Normal,
                                            color = when {
                                                isSel -> GlanceTheme.colors.onPrimary
                                                g.isToday -> GlanceTheme.colors.onPrimaryContainer
                                                !g.inMonth -> GlanceTheme.colors.outline
                                                else -> GlanceTheme.colors.onSurface
                                            },
                                        ),
                                    )
                                    if (g.hasEvents || g.hasOccasions) {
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
        val up = d.store.book.comingUp(sel, d.prefs.occasions).take(listRows)
        val nameWidth = LocalSize.current.width.value - 138
        // With room for one short row only, a name of two lines is left to the header, which has it already.
        if (up.isNotEmpty() && (listRows > 1 || nameLines(context, d.title(up[0]), nameWidth) == 1)) {
            Spacer(GlanceModifier.height(4.dp))
            Text(f.t.widgetComingUp, style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 13.sp, fontWeight = FontWeight.Medium))
            ItemChips(d, up, context, nameWidth, room = listRows * 38f)
        }
    }
}

@Composable
private fun Seg(label: String, on: Boolean, action: androidx.glance.action.Action) {
    Box(
        GlanceModifier.height(30.dp).padding(start = 4.dp),
    ) {
        Box(
            GlanceModifier.fillMaxHeight().cornerRadius(15.dp)
                .background(if (on) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant)
                .padding(horizontal = 10.dp).clickable(action),
            contentAlignment = Alignment.Center,
        ) {
            Text(label, style = TextStyle(fontSize = 12.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal, color = if (on) GlanceTheme.colors.onSecondaryContainer else GlanceTheme.colors.onSurfaceVariant))
        }
    }
}

@Composable
private fun Pill(label: String, strong: Boolean, action: androidx.glance.action.Action, width: Int = 0) {
    Box(
        (if (width > 0) GlanceModifier.width(width.dp) else GlanceModifier).height(36.dp).cornerRadius(18.dp)
            .background(if (strong) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant)
            .padding(horizontal = 12.dp).clickable(action),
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
