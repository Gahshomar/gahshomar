package org.gahshomar.app.glance

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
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
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.RowScope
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
import androidx.glance.text.TextAlign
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
import org.gahshomar.shared.textGlyph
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

    /** The app's language reads the other way than the phone's, which is what Glance lays out by. */
    val flip = f.rtl != (ctx.resources.configuration.layoutDirection == android.view.View.LAYOUT_DIRECTION_RTL)
    val start get() = if (flip) Alignment.End else Alignment.Start
}

/** A row whose [parts] run in the app's reading direction. */
@Composable
private fun Line(d: Data, modifier: GlanceModifier, vararg parts: @Composable RowScope.() -> Unit) {
    Row(modifier, horizontalAlignment = d.start, verticalAlignment = Alignment.CenterVertically) { (if (d.flip) parts.reversed() else parts.toList()).forEach { it() } }
}

/** Text that starts at, and is ordered from, the app's reading side. */
@Composable
private fun Words(d: Data, text: String, style: TextStyle, modifier: GlanceModifier = GlanceModifier, maxLines: Int = Int.MAX_VALUE) {
    // The phone orders mixed text by its own language ("۳ روز" on an English phone): the marks isolate ours.
    val t = if (d.flip && text.any { it.isDigit() } && text.any { it.isLetter() }) (if (d.f.rtl) "\u2067" else "\u2066") + text + "\u2069" else text
    Text(t, modifier, maxLines = maxLines, style = if (style.textAlign == null && d.flip) style.copy(textAlign = TextAlign.End) else style)
}

@Composable
private fun Dot(it: Item, size: Int = 8) {
    Box(GlanceModifier.size(size.dp).cornerRadius((size / 2).dp).background(Color(itemColor(it.kind)))) {}
}

private val dim @Composable get() = GlanceTheme.colors.onSurfaceVariant

/**
 * The size a launcher tells can include its own margin of 8 dp a side (the Pixel's does on Android 17),
 * so a widget that fills it exactly is cut. Texts are measured for this much less, and what has room to
 * grow takes the rest. The smallest widgets have no such room to give away: they do without when a name
 * would be cut.
 */
private const val MARGIN = 16f

/** The sizes of the date's lines: the weekday, the day number, the month and the year. */
private class DateSizes(val small: Float, val big: Float)

@Composable
private fun DateBlock(d: Data, z: DateSizes, compact: Boolean) {
    val p = ymdOf(d.today, CalendarKind.PERSIAN)
    val month = d.f.monthName(CalendarKind.PERSIAN, p.month.toInt())
    val on = GlanceTheme.colors.onSurface
    Column(horizontalAlignment = d.start) {
        Words(d, d.f.wday(d.today), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = (14 * z.small).sp, fontWeight = FontWeight.Medium))
        Words(d, d.f.num(p.day.toInt()), style = TextStyle(color = on, fontSize = z.big.sp, fontWeight = FontWeight.Normal))
        if (compact) {
            Words(d, month + " " + d.f.num(p.year), style = TextStyle(color = on, fontSize = (15 * z.small).sp, fontWeight = FontWeight.Medium))
        } else {
            Words(d, month, style = TextStyle(color = on, fontSize = (16 * z.small).sp, fontWeight = FontWeight.Medium))
            Words(d, d.f.num(p.year), style = TextStyle(color = dim, fontSize = (15 * z.small).sp))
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

/** The largest date that fits [height] by [width] dp: the largest lines, then the largest day number with them. */
private fun dateSizes(context: Context, d: Data, height: Float, width: Float, compact: Boolean): DateSizes {
    // Persian digits need more line height: keep the block about the same height in both languages.
    val k = if (d.f.rtl) 0.75f else 1f
    val sizes = listOf(1f to 28f, 0.85f to 24f, 0.75f to 20f, 0.65f to 18f, 0.55f to 15f, 0.45f to 13f, 0.35f to 10f, 0.28f to 8f)
        .flatMap { (small, least) -> listOf(44f, 38f, 32f, 28f, 24f, 20f, 18f, 15f, 13f, 10f, 8f).filter { it >= least }.map { DateSizes(small, it * k) } }
    return sizes.firstOrNull { z -> dateBox(context, d, z, compact).let { l -> l.sumOf { it.height.toDouble() } <= height && l.all { it.width <= width } } } ?: sizes.last()
}

/** Below this width or height (dp) the Today widget is about the size of an app icon. */
private const val ICON_SIZE = 100
private const val ICON_PAD = 6f
private const val ICON_GAP = 6f

/** Today at icon size (1×1): the day over the month, or side by side in a low cell, as large as they fit. */
@Composable
private fun DayAndMonth(context: Context, d: Data) {
    val p = ymdOf(d.today, CalendarKind.PERSIAN)
    val size = LocalSize.current
    val density = context.resources.displayMetrics.density
    val pad = 2 * ICON_PAD
    val row = size.width > size.height * 1.5f
    val (day, month) = dayAndMonth(
        d.f.num(p.day.toInt()), d.f.monthName(CalendarKind.PERSIAN, p.month.toInt()), d.f.rtl, row,
        (size.width.value - pad) * density, (size.height.value - pad) * density, density,
    )
    // Two pictures of the whole room, one on the other: each in its colour, and both scale alike when the launcher gives less.
    Box(GlanceModifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Image(ImageProvider(day), null, GlanceModifier.fillMaxSize(), ContentScale.Fit, ColorFilter.tint(GlanceTheme.colors.onSurface))
        Image(ImageProvider(month), null, GlanceModifier.fillMaxSize(), ContentScale.Fit, ColorFilter.tint(GlanceTheme.colors.primary))
    }
}

/** The day and the month, each alone in a clear picture of [width] by [height] pixels, placed beside or over each other. */
private fun dayAndMonth(dayText: String, monthText: String, rtl: Boolean, row: Boolean, width: Float, height: Float, density: Float): Pair<Bitmap, Bitmap> {
    val gap = ICON_GAP * density
    fun glyph(text: String, w: Float, h: Float, bold: Boolean, like: String) = textGlyph(text, w.toInt(), h.toInt(), bold, like)
    // The month takes its room first, since its name is the longer; the day gets what is left, up to a size that suits it.
    val month = glyph(monthText, if (row) width * 0.62f else width, if (row) minOf(height * 0.5f, 24 * density) else minOf(height * 0.34f, 20 * density), true, if (rtl) "آگ" else "Ag")
    val day = glyph(
        dayText, if (row) width - month.width - gap else width * 0.9f,
        minOf(if (row) height * 0.8f else height - month.height - gap, 40 * density), false, if (rtl) "۲۸" else "28",
    )
    fun placed(b: Bitmap, x: Float, y: Float) = Bitmap.createBitmap(width.toInt(), height.toInt(), Bitmap.Config.ARGB_8888).also { Canvas(it).drawBitmap(b, x, y, null) }
    if (row) {
        val left = (width - day.width - gap - month.width) / 2
        val dayX = if (rtl) left + month.width + gap else left
        val monthX = if (rtl) left else left + day.width + gap
        return placed(day, dayX, (height - day.height) / 2) to placed(month, monthX, (height - month.height) / 2)
    }
    val top = (height - day.height - gap - month.height) / 2
    return placed(day, (width - day.width) / 2, top) to placed(month, (width - month.width) / 2, top + day.height + gap)
}

/** "Today": the Persian date only (rule glance-persian-only), 2×2 and down to the size of an app icon. Tap opens the app. */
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
    val icon = LocalSize.current.let { minOf(it.width, it.height) < ICON_SIZE.dp }
    GlanceTheme {
        val card = GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(if (icon) 16.dp else 24.dp)
            .padding(if (icon) ICON_PAD.dp else 16.dp)
            .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_TODAY)))
            .semantics { contentDescription = d.f.wday(d.today) + " " + d.f.persianLong(d.today) }
        if (icon) Box(card, contentAlignment = Alignment.Center) { DayAndMonth(context, d) }
        else Column(card, horizontalAlignment = d.start) {
            DateBlock(d, dateSizes(context, d, LocalSize.current.height.value - 32 - MARGIN, LocalSize.current.width.value - 32 - MARGIN, compact = true), compact = true)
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
        fun forItems(z: DateSizes, margin: Float) = size.width.value - 32 - margin - dateBox(context, d, z, compact = false).maxOf { it.width } - 16
        // A long month name gets smaller when the next event's whole name needs the room.
        val dates = listOf(MARGIN, 0f).flatMap { m -> listOf(2000f, 72f, 60f).map { dateSizes(context, d, size.height.value - 32 - m, it, compact = false) to m } }
        val (date, margin) = dates.firstOrNull { (z, m) -> d.up.isEmpty() || chip(d, d.up[0], context, forItems(z, m), size.height.value - 32 - m - CHIP_GAP).whole } ?: dates.last()
        val height = size.height.value - 32 - margin
        val width = forItems(date, margin)
        // The heading and "+" give way when the next name would not fit whole under them.
        val head = d.up.isEmpty() || chip(d, d.up[0], context, width).height + CHIP_GAP <= height - 38
        val dateSide: @Composable RowScope.() -> Unit = { DateBlock(d, date, compact = false) }
        val items: @Composable RowScope.() -> Unit = {
            Column(GlanceModifier.defaultWeight(), horizontalAlignment = d.start) {
                if (head) {
                    Line(
                        d, GlanceModifier.fillMaxWidth(),
                        { Words(d, d.f.t.widgetComingUp, modifier = GlanceModifier.defaultWeight(), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 14.sp, fontWeight = FontWeight.Medium)) },
                        {
                            CircleIconButton(
                                imageProvider = ImageProvider(R.drawable.ic_shortcut_add), contentDescription = d.f.t.editorNew,
                                onClick = actionStartActivity(openIntent(context, MainActivity.ACTION_NEW_EVENT)),
                                modifier = GlanceModifier.size(32.dp),
                            )
                        },
                    )
                    Spacer(GlanceModifier.height(6.dp))
                }
                if (d.up.isEmpty()) Words(d, d.f.t.nothingComingUp, style = TextStyle(color = dim, fontSize = 13.sp))
                chips(d, d.up.take(6), context, width, room = if (head) height - 38 else height).forEach { ItemChip(d, it, context) }
            }
        }
        Row(
            GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(16.dp)
                .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_TODAY))),
        ) {
            (if (d.flip) items else dateSide)()
            Spacer(GlanceModifier.width(16.dp))
            (if (d.flip) dateSide else items)()
        }
    }
}

/** How an item is drawn: its countdown beside the name, or under it when that is what a long name needs. */
private class Chip(val item: Item, val lines: Int, val under: Boolean, val height: Float, val scale: Float, val whole: Boolean)

private const val CHIP_GAP = 4f

/**
 * The lowest chip [width] dp wide that shows the item's whole name. When that is higher than
 * [room], the text gets smaller, down to 11 dp letters; only then does the name end in "…".
 */
private fun chip(d: Data, item: Item, context: Context, width: Float, room: Float = Float.MAX_VALUE): Chip {
    val letters = 13 * context.resources.configuration.fontScale
    val least = (11 / letters).coerceAtMost(1f)
    val scales = listOf(1f, 0.92f, 0.85f, 0.75f, 0.65f, 0.55f, 0.45f).filter { it > least } + least
    return scales.firstNotNullOfOrNull { k -> chipAt(d, item, context, width, room, k).takeIf { it.whole } } ?: chipAt(d, item, context, width, room, scales.last())
}

/** The chip at text scale [k]. */
private fun chipAt(d: Data, item: Item, context: Context, width: Float, room: Float, k: Float): Chip {
    val text = width - 36 // the paddings, the dot and its space
    val left = measure(context, d.f.countdownShort(d.today, item.date), 12 * k, bold = true)
    // A little slack: the launcher's own font may be a touch wider.
    val beside = measure(context, d.title(item), 13 * k, text - left.width - 12)
    val under = measure(context, d.title(item), 13 * k, text - 4)
    val isUnder = text - left.width < 60 || beside.broken || beside.height > under.height + left.height
    val name = if (isUnder) under else beside
    val rest = 10 + if (isUnder) left.height else 0f
    val line = name.height / name.lines
    val lines = name.lines.coerceAtMost(((room - rest) / line).toInt().coerceAtLeast(1))
    val height = (lines * line + rest).coerceAtLeast(34f)
    return Chip(item, lines, isUnder, height, k, whole = lines == name.lines && height <= room && !name.broken)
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
        Words(d, d.f.countdownShort(d.today, it.date), maxLines = 1, style = TextStyle(color = GlanceTheme.colors.primary, fontSize = (12 * chip.scale).sp, fontWeight = FontWeight.Medium))
    Row(
        GlanceModifier.fillMaxWidth().padding(bottom = CHIP_GAP.dp),
    ) {
        Line(
            d,
            GlanceModifier.fillMaxWidth().height(chip.height.dp).background(GlanceTheme.colors.secondaryContainer).cornerRadius(12.dp).padding(horizontal = 10.dp)
                .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, it.date))),
            { Dot(it) },
            { Spacer(GlanceModifier.width(8.dp)) },
            {
                Column(GlanceModifier.defaultWeight(), horizontalAlignment = d.start) {
                    Words(d, d.title(it), maxLines = chip.lines, style = TextStyle(color = GlanceTheme.colors.onSecondaryContainer, fontSize = (13 * chip.scale).sp))
                    if (chip.under) countdown()
                }
            },
            { if (!chip.under) Spacer(GlanceModifier.width(8.dp)) },
            { if (!chip.under) countdown() },
        )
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
            GlanceTheme { MonthContent(context, emptyPreferences()) }
        }
    }
}

/** [sp] and smaller sizes, down to 9 dp letters at the user's text size. */
private fun letterSizes(context: Context, sp: Float): List<Float> {
    val least = minOf(sp, 9 / context.resources.configuration.fontScale)
    return listOf(1f, 0.92f, 0.85f, 0.78f, 0.7f, 0.62f, 0.55f, 0.48f, 0.42f).map { sp * it }.filter { it > least } + least
}

/** The Month widget's measures, in dp, at text scale [k]. */
private class MonthSizes(
    val k: Float, val switchUnder: Boolean, val seg: Float, val pill: Float, val pad: Int, val arrow: Int,
    val dateLines: Int, val nextLines: Int, val weekday: Float, val rows: Int,
    /** What is left under the buttons, and whether everything is whole. */
    val room: Float, val whole: Boolean,
)

/**
 * The largest text with which the Month widget shows its date, the next event's whole name, the
 * calendar switch, the month, the arrows and Today, and leaves the grid readable. The switch is
 * beside the date, or under it when that is too narrow.
 */
private fun monthSizes(context: Context, d: Data, width: Float, height: Float, date: String, next: String?, title: String, weekday: String, rows: Int, months: Boolean): MonthSizes {
    val f = d.f
    val scale = context.resources.configuration.fontScale
    val cell = if (months) (1..12).maxOf { measure(context, f.monthName(CalendarKind.PERSIAN, it), letterSizes(context, 13f).last()).height } + 6
    else measure(context, f.num(30), letterSizes(context, 12f).last(), bold = true).height + 3
    fun at(k: Float, under: Boolean): MonthSizes {
        val q = (k * scale).coerceAtMost(1f) // buttons shrink only with text below its normal size
        val names = listOf(CalendarKind.PERSIAN, CalendarKind.GREGORIAN).map { measure(context, f.calName(it), 12 * k, bold = true) }
        val switchW = names.sumOf { it.width + 24.0 }.toFloat()
        val seg = maxOf(30 * q, names.maxOf { it.height })
        val headW = (if (under) width else width - switchW) - 6
        val dateBox = measure(context, date, 14 * k, headW, bold = true)
        val nextBox = next?.let { measure(context, it, 12 * k, headW) }
        val titleBox = measure(context, title, 14 * k, bold = true)
        val labels = titleBox.width + measure(context, f.t.today, 14 * k, bold = true).width
        val wide = labels + 4 * 12 + 2 * 40 + 8 <= width
        val pad = if (wide) 12 else 7
        val arrow = if (wide) 40 else 30
        val pill = maxOf(36 * q, titleBox.height)
        val weekdayH = if (months) 0f else measure(context, weekday, 11 * k).height
        val left = height - pill - 10 - (if (under) seg + 6 else 0f)
        fun head(lines: Int) = (dateBox.height + if (nextBox == null) 0f else nextBox.height / nextBox.lines * lines).coerceAtLeast(if (under) 0f else seg)
        val smallest = weekdayH + rows * cell
        val all = nextBox?.lines ?: 0
        val lines = (all downTo 1).firstOrNull { left - head(it) >= smallest } ?: minOf(all, 1)
        val whole = lines == all && left - head(lines) >= smallest && switchW <= width && labels + 4 * pad + 2 * arrow + 8 <= width &&
            (under || headW >= 110 && dateBox.lines == 1 && all <= 3)
        return MonthSizes(k, under, seg, pill, pad, arrow, dateBox.lines, lines, weekdayH, rows, left - head(lines), whole)
    }
    val scales = letterSizes(context, 12f).map { it / 12 }
    return scales.firstNotNullOfOrNull { k -> at(k, false).takeIf { it.whole } ?: at(k, true).takeIf { it.whole } } ?: at(scales.last(), true)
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
    val grid = d.store.book.monthGrid(month, d.prefs.week, d.today, d.prefs.occasions)
    val weeks = grid.days.chunked(7)
    val date = f.wday(sel) + " " + f.persianLong(sel)
    val up = d.store.book.comingUp(sel, d.prefs.occasions)
    val next = up.firstOrNull()?.let { d.title(it) + f.sep.replaceFirst(" ·", "\u00A0·") + f.countdown(sel, it.date, sel == d.today) }
    val title = (if (months) f.num(month.year) else f.monthTitle(month)) + if (months) " ▴" else " ▾"
    // Less the paddings, and 2 dp for rounding.
    fun sizes(margin: Float) = monthSizes(context, d, size.width.value - 24 - margin, size.height.value - 26 - margin, date, next, title, weekdayName(grid.weekdays[0], f.lang, true).take(1), rows = if (months) 4 else weeks.size, months)
    val roomy = sizes(MARGIN)
    val z = if (roomy.whole) roomy else sizes(0f)
    val width = size.width.value - 24 - if (roomy.whole) MARGIN else 0f

    // "Coming up" under the grid, two items or one, when they fit whole and the grid stays easy to tap.
    val good = z.weekday + z.rows * (if (months) 36 else 27)
    val listHead = 4 + measure(context, f.t.widgetComingUp, 13f, bold = true).height
    val listRoom = z.room - listHead - good
    val list = up.take(2).map { chip(d, it, context, width) }.takeIf { l -> l.size == 2 && l.sumOf { it.height + CHIP_GAP.toDouble() } <= listRoom }
        ?: up.take(1).map { chip(d, it, context, width, listRoom - CHIP_GAP) }.filter { it.whole }
    val gridH = z.room - if (list.isEmpty()) 0f else listHead + list.sumOf { it.height + CHIP_GAP.toDouble() }.toFloat()

    Column(GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(12.dp), horizontalAlignment = d.start) {
        @Composable fun switch(kind: CalendarKind) = Seg(d, f.calName(kind), cal == kind, act(Nav.CAL, kind.name), z)
        val gap: @Composable RowScope.() -> Unit = { Spacer(GlanceModifier.width(4.dp)) }
        Line(
            d, GlanceModifier.fillMaxWidth(),
            {
                Column(GlanceModifier.defaultWeight().clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, sel))), horizontalAlignment = d.start) {
                    Words(d, date, maxLines = z.dateLines, style = TextStyle(color = GlanceTheme.colors.onSurface, fontSize = (14 * z.k).sp, fontWeight = FontWeight.Medium))
                    if (next != null) Words(d, next, maxLines = z.nextLines, style = TextStyle(color = dim, fontSize = (12 * z.k).sp))
                }
            },
            *(if (z.switchUnder) arrayOf() else arrayOf(gap, { switch(CalendarKind.PERSIAN) }, gap, { switch(CalendarKind.GREGORIAN) })),
        )
        // One child: a Glance column keeps at most 10.
        Column(GlanceModifier.fillMaxWidth()) {
            if (z.switchUnder) {
                Spacer(GlanceModifier.height(6.dp))
                Line(d, GlanceModifier.fillMaxWidth(), { switch(CalendarKind.PERSIAN) }, gap, { switch(CalendarKind.GREGORIAN) })
            }
            Spacer(GlanceModifier.height(6.dp))
            Line(
                d, GlanceModifier.fillMaxWidth(),
                { Pill(d, title, true, act(Nav.MODE, if (months) "days" else "months"), z) },
                { Spacer(GlanceModifier.defaultWeight()) },
                { Pill(d, if (d.flip) "›" else "‹", false, act(Nav.STEP, "-1"), z, arrow = true) }, gap,
                { Pill(d, if (d.flip) "‹" else "›", false, act(Nav.STEP, "1"), z, arrow = true) }, gap,
                { Pill(d, f.t.today, false, act(Nav.TODAY, ""), z) },
            )
            Spacer(GlanceModifier.height(4.dp))
        }
        if (months) {
            val rowH = (gridH / 4).coerceAtMost(48f)
            val names = (1..12).map { f.monthName(cal, it) }
            val nameSp = letterSizes(context, 13f).let { l -> l.firstOrNull { sp -> names.all { n -> measure(context, n, sp).let { it.width <= width / 3 - 6 && it.height <= rowH - 4 } } } ?: l.last() }
            // Its own column, like the weeks below: a Glance column keeps at most 10 children.
            Column(GlanceModifier.fillMaxWidth().defaultWeight()) {
            for (r in 0 until 4) {
                Row(GlanceModifier.fillMaxWidth().defaultWeight().padding(vertical = 2.dp)) {
                    for (c in if (d.flip) 2 downTo 0 else 0..2) {
                        val m = r * 3 + c + 1
                        val on = m == month.month.toInt()
                        Box(
                            GlanceModifier.defaultWeight().fillMaxHeight().padding(horizontal = 2.dp),
                        ) {
                            Box(
                                GlanceModifier.fillMaxSize().cornerRadius(16.dp).background(if (on) GlanceTheme.colors.primary else GlanceTheme.colors.surfaceVariant)
                                    .clickable(act(Nav.MONTH, m.toString())),
                                contentAlignment = Alignment.Center,
                            ) {
                                Words(d, f.monthName(cal, m), maxLines = 1, style = TextStyle(color = if (on) GlanceTheme.colors.onPrimary else GlanceTheme.colors.onSurface, fontSize = nameSp.sp))
                            }
                        }
                    }
                }
            }
            }
        } else {
            val cellH = ((gridH - z.weekday) / weeks.size).coerceIn(12f, 44f)
            // The number, its event dot and the round mark around them fit the cell both ways.
            val cell = minOf(cellH, width / 7 - 1)
            val daySp = letterSizes(context, 12f).let { l -> l.firstOrNull { sp -> measure(context, f.num(30), sp, bold = true).let { it.height + 3 <= cell && it.width <= cell - 2 } } ?: l.last() }
            val dayH = measure(context, f.num(30), daySp, bold = true).height
            val dots = dayH + 3 <= cellH
            // The round mark: at most 30 dp, but never less than its number and event dot need.
            val mark = maxOf((cellH - 6).coerceAtMost(30f), dayH + if (dots) 3 else 0).coerceAtMost(cell)
            // Its own column: a Glance column keeps at most 10 children, and a 6-week month
            // with its header rows went past that, dropping the last week (30 Azar, Yalda).
            Column(GlanceModifier.fillMaxWidth().defaultWeight()) {
            Row(GlanceModifier.fillMaxWidth()) {
                (if (d.flip) grid.weekdays.reversed() else grid.weekdays).forEach { w ->
                    Words(d, weekdayName(w, f.lang, true).take(1), modifier = GlanceModifier.defaultWeight(), style = TextStyle(color = dim, fontSize = (11 * z.k).sp, textAlign = TextAlign.Center))
                }
            }
            weeks.forEach { week ->
                Row(GlanceModifier.fillMaxWidth().defaultWeight()) {
                    (if (d.flip) week.reversed() else week).forEach { g ->
                        val isSel = g.date == sel
                        Box(GlanceModifier.defaultWeight().fillMaxHeight().clickable(act(Nav.SELECT, g.date)), contentAlignment = Alignment.Center) {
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
                                    Words(
                                        d, f.num(g.dayOfMonth.toInt()),
                                        style = TextStyle(
                                            fontSize = daySp.sp, textAlign = TextAlign.Center,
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
            Words(d, f.t.widgetComingUp, style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 13.sp, fontWeight = FontWeight.Medium))
            list.forEach { ItemChip(d, it, context) }
        }
    }
}

@Composable
private fun Seg(d: Data, label: String, on: Boolean, action: androidx.glance.action.Action, z: MonthSizes) {
    Box(
        GlanceModifier.height(z.seg.dp).cornerRadius((z.seg / 2).dp)
            .background(if (on) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant)
            .padding(horizontal = 10.dp).clickable(action),
        contentAlignment = Alignment.Center,
    ) {
        Words(d, label, maxLines = 1, style = TextStyle(fontSize = (12 * z.k).sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal, color = if (on) GlanceTheme.colors.onSecondaryContainer else GlanceTheme.colors.onSurfaceVariant))
    }
}

@Composable
private fun Pill(d: Data, label: String, strong: Boolean, action: androidx.glance.action.Action, z: MonthSizes, arrow: Boolean = false) {
    Box(
        (if (arrow) GlanceModifier.width(z.arrow.dp) else GlanceModifier).height(z.pill.dp).cornerRadius((z.pill / 2).dp)
            .background(if (strong) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant)
            .padding(horizontal = (if (arrow) 0 else z.pad).dp).clickable(action),
        contentAlignment = Alignment.Center,
    ) {
        Words(d, label, maxLines = 1, style = TextStyle(fontSize = (14 * z.k).sp, fontWeight = FontWeight.Medium, color = if (strong) GlanceTheme.colors.onSecondaryContainer else GlanceTheme.colors.primary))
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
