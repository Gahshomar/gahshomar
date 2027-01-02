package org.gahshomar.app.glance

import android.app.ActivityOptions
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.os.Bundle
import android.text.StaticLayout
import android.view.Display
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.ButtonDefaults
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.components.CircleIconButton
import androidx.glance.appwidget.components.FilledButton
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
import kotlin.math.ceil
import org.gahshomar.app.AppLanguage
import org.gahshomar.app.MainActivity
import org.gahshomar.app.R
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.Item
import org.gahshomar.core.ItemKind
import org.gahshomar.core.daysBetween
import org.gahshomar.core.makeMonth
import org.gahshomar.core.monthOf
import org.gahshomar.core.monthWithYear
import org.gahshomar.core.nextMonth
import org.gahshomar.core.prevMonth
import org.gahshomar.core.weekdayName
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.INK
import org.gahshomar.shared.PERSIAN
import org.gahshomar.shared.Store
import org.gahshomar.shared.breaksWord
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.drawText
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.layoutText
import org.gahshomar.shared.measure
import org.gahshomar.shared.textGlyph
import org.gahshomar.shared.textWidth
import org.gahshomar.shared.today
import org.gahshomar.shared.weighted

// Home-screen widgets. Their dates are Persian only: the system already shows the
// Gregorian one. Colours are the launcher's own (GlanceTheme follows dynamic colour).

private fun openIntent(ctx: Context, action: String, day: String? = null) =
    Intent(ctx, MainActivity::class.java).setAction(action).apply { day?.let { putExtra(MainActivity.EXTRA_DAY, it) } }
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)

/**
 * What a tap does: opens the app. With [options] (the cover-screen widget's, [mainScreen]) it opens where
 * they say; without them, as for every home-screen widget, where the launcher is.
 */
// Glance marks the options of a start as experimental (1.2): only the cover-screen widget passes any.
@OptIn(androidx.glance.ExperimentalGlanceApi::class)
private fun open(ctx: Context, action: String, day: String? = null, options: Bundle? = null) =
    if (options == null) actionStartActivity(openIntent(ctx, action, day)) else actionStartActivity(openIntent(ctx, action, day), activityOptions = options)

/** On the phone's main screen: the app has no room on a Flip's outer one, and the phone asks to be opened. */
private fun mainScreen(): Bundle = ActivityOptions.makeBasic().setLaunchDisplayId(Display.DEFAULT_DISPLAY).toBundle()

private class Data(ctx: Context) {
    val store = Store.get(ctx)
    val prefs = store.prefs
    val f = Fmt(prefs.lang, prefs.names)
    val today = today()
    val up: List<Item> = store.book.comingUp(today, prefs.occasions)
    fun title(it: Item) = f.itemTitle(it, store.book)

    /** The app's language reads the other way than the phone's, which is what Glance lays out by. */
    val flip = f.rtl != AppLanguage.phoneRtl(ctx)
    val start get() = if (flip) Alignment.End else Alignment.Start
}

/** How often the widgets were asked to read the day, the events and the settings again. */
internal val redraws = mutableIntStateOf(0)

/**
 * To be called before the widgets are updated. Glance keeps a widget's composition for about 45
 * seconds after it was drawn, and an update in that time sends the same widget again: nothing tells
 * it that the day or the events are others now. Yesterday then stayed on the Home Screen.
 */
fun readWidgetsAgain() = Snapshot.withMutableSnapshot { redraws.intValue++ }

/** What a widget shows now, read again after each [readWidgetsAgain], also by a composition that still runs. */
@Composable
private fun data(context: Context): Data {
    redraws.intValue
    return Data(context)
}

/** A row whose [parts] run in the app's reading direction. */
@Composable
private fun Line(d: Data, modifier: GlanceModifier, vararg parts: @Composable RowScope.() -> Unit) {
    Row(modifier, horizontalAlignment = d.start, verticalAlignment = Alignment.CenterVertically) { (if (d.flip) parts.reversed() else parts.toList()).forEach { it() } }
}

/**
 * The phone orders mixed text by its own language ("۳ روز" on an English phone, and a sentence's
 * full stop at its beginning): the marks isolate ours. Words alone need none.
 */
private fun ordered(d: Data, text: String) =
    if (d.flip && text.any { it.isLetter() } && text.any { it.isDigit() || it in SENTENCE_MARKS }) (if (d.f.rtl) "\u2067" else "\u2066") + text + "\u2069" else text

/** What ends or divides a sentence and has no direction of its own. */
private const val SENTENCE_MARKS = ".!?:;,…؟؛،"

/**
 * Text that starts at, and is ordered from, the app's reading side. Persian on an English phone is set
 * "right" and not "end": in a launcher that does not support right-to-left layouts Android takes the end
 * from the text's own letters, and a Persian heading stood at the left.
 */
@Composable
private fun Words(d: Data, text: String, style: TextStyle, modifier: GlanceModifier = GlanceModifier, maxLines: Int = Int.MAX_VALUE) {
    Text(ordered(d, text), modifier, maxLines = maxLines, style = if (style.textAlign == null && d.flip) style.copy(textAlign = if (d.f.rtl) TextAlign.Right else TextAlign.End) else style)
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

/** Below this width or height (dp) the Today widget is about the size of an app icon. */
private const val ICON_SIZE = 100

/** From this width (dp), and this many times as wide as high, the date alone has two lines beside the day: the month, and under it the weekday and year. */
private const val ROW_WIDTH = 160
private const val ROW_SHAPE = 2.2f

/**
 * What the date is made of: the day number with the weekday over it and the month (and year) under
 * it, or in a [row] the month beside it and the weekday with the year in smaller letters under that.
 */
private class DateWords(val day: String, val above: String?, val below: List<String>, val row: Boolean = false)

/** The names of the days of the week, longest first. */
private fun weekdays(f: Fmt) = (18..24).map { f.wday("2026-12-$it") }.sortedByDescending { it.length }

/** The date as large as [width] by [height] dp allow, drawn: a font's own line height would leave much of the room empty. */
@Composable
private fun DatePicture(context: Context, d: Data, words: DateWords, width: Float, height: Float, modifier: GlanceModifier) {
    val screen = context.resources.displayMetrics
    // Sharp up to half the screen's width, larger ones are scaled: pictures of a widget may not take more memory than the launcher allows.
    val scale = minOf(screen.density, minOf(screen.widthPixels, screen.heightPixels) / 2f / maxOf(width, height))
    val (day, rest) = datePictures(words, weekdays(d.f).first(), d.f.rtl, width * scale, height * scale, monthInAccent = words.above == null)
    // Two pictures, one on the other: each in its colour, and both scale alike when the launcher gives less.
    Box(modifier, contentAlignment = Alignment.Center) {
        Image(ImageProvider(day), null, GlanceModifier.fillMaxSize(), ContentScale.Fit, ColorFilter.tint(GlanceTheme.colors.onSurface))
        Image(ImageProvider(rest), null, GlanceModifier.fillMaxSize(), ContentScale.Fit, ColorFilter.tint(GlanceTheme.colors.primary))
    }
}

/** The date's words, drawn and placed: the day number over or beside the rest. */
private class DateLayout(val day: Bitmap, val lines: List<Bitmap>, val gap: Float, val beside: Boolean)

/** The words as large as they get over each other, or [beside] each other, in [width] by [height] pixels. */
private fun dateLayout(words: DateWords, longWeekday: String, rtl: Boolean, width: Float, height: Float, beside: Boolean): DateLayout {
    val like = if (rtl) "آگ" else "Ag"
    val digits = if (rtl) "۲۸" else "28"
    if (words.row) {
        val gap = minOf(height, width * 0.5f) * 0.1f
        val (month, under) = words.below
        val room = (width * 0.5f).toInt()
        // As large on every day of the week: the longest one sets the size.
        val small = textGlyph(longWeekday + " " + under.substringAfterLast(' '), room, (height * 0.3f).toInt(), false, like).height
        val lines = listOf(textGlyph(month, room, (height * 0.46f).toInt(), true, like), textGlyph(under, room, small, false, like))
        return DateLayout(textGlyph(words.day, (width - lines.maxOf { it.width } - 2 * gap).toInt(), height.toInt(), false, digits), lines, gap, true)
    }
    // Beside the day there is height for a line each, and a narrow column leaves the day more room.
    val lines = listOfNotNull(words.above) + if (beside) words.below.flatMap { it.split(' ') } else words.below
    val gap = if (beside) minOf(height, width * 0.5f) * 0.1f else minOf(height, width * 1.5f) * 0.07f
    val room = if (beside) width * 0.45f else width
    val line = when {
        beside && lines.size == 1 -> height * 0.5f
        beside -> (height - gap * (lines.size - 1)) / lines.size * 0.75f
        else -> height * when (lines.size) { 1 -> 0.3f; 2 -> 0.15f; else -> 0.12f }
    }
    // The same letter size on every line: the longest one sets it.
    val size = lines.minOf { textGlyph(it, room.toInt(), line.toInt(), true, like).height }
    val small = lines.map { textGlyph(it, room.toInt(), size, true, like) }
    val day = textGlyph(
        words.day, (if (beside) width - small.maxOf { it.width } - 2 * gap else width).toInt(),
        (if (beside) height else height - small.sumOf { it.height } - gap * small.size).toInt(), false, digits,
    )
    return DateLayout(day, small, gap, beside)
}

/**
 * The date's words in the text colour and those in the accent colour (the weekday, or at icon size
 * the month), each in a clear picture of the same size.
 */
private fun datePictures(words: DateWords, longWeekday: String, rtl: Boolean, width: Float, height: Float, monthInAccent: Boolean): Pair<Bitmap, Bitmap> {
    // A wide widget has the words beside the day when that makes the day larger. Judged by a two-digit
    // day and the longest weekday, so that it does not change from day to day.
    val usual = DateWords(if (rtl) "۲۸" else "28", words.above?.let { longWeekday }, words.below)
    val beside = words.row || width > height * 1.25f && dateLayout(usual, longWeekday, rtl, width, height, true).day.height > dateLayout(usual, longWeekday, rtl, width, height, false).day.height
    val l = dateLayout(words, longWeekday, rtl, width, height, beside)
    fun page() = Bitmap.createBitmap(width.toInt(), height.toInt(), Bitmap.Config.ARGB_8888)
    val main = page()
    val accent = page()
    fun put(b: Bitmap, x: Float, y: Float, inAccent: Boolean) = Canvas(if (inAccent) accent else main).drawBitmap(b, x.toInt().toFloat(), y.toInt().toFloat(), null)
    fun inAccent(n: Int) = n == 0 || monthInAccent && !words.row
    if (l.beside) {
        val wide = l.lines.maxOf { it.width }
        val left = (width - l.day.width - 2 * l.gap - wide) / 2
        put(l.day, if (rtl) left + wide + 2 * l.gap else left, (height - l.day.height) / 2, false)
        val linesX = if (rtl) left else left + l.day.width + 2 * l.gap
        var y = (height - l.lines.sumOf { it.height } - l.gap * (l.lines.size - 1)) / 2
        l.lines.forEachIndexed { n, b ->
            put(b, if (rtl) linesX + wide - b.width else linesX, y, inAccent(n))
            y += b.height + l.gap
        }
    } else {
        val all = l.lines.toMutableList().apply { add(if (words.above == null) 0 else 1, l.day) }
        var y = (height - all.sumOf { it.height } - l.gap * (all.size - 1)) / 2
        for (b in all) {
            put(b, (width - b.width) / 2, y, b !== l.day && inAccent(l.lines.indexOf(b)))
            y += b.height + l.gap
        }
    }
    return main to accent
}

/** A widget of about 2×2 cells or more: from this many dp each way the Today widget has room for events. */
private const val EVENTS_SIZE = 140

/** The size (dp) the Today widget is drawn for; larger ones are the same, larger. */
private const val TODAY_SIZE = 178f

/** Orange dark enough for white text. */
private const val EVENT_BLOCK = 0xFFC85000

/**
 * "Today": at about 2×2 cells the Persian date with the next events under it (rule
 * android-today-widget-events). Down to the size of an app icon, and in one low row, it is the
 * date alone, as large as it fits: at 3×1 with the weekday and year, at 1×1 the day and month. Tap opens the app, on the event's day when an event is tapped.
 */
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
    val d = data(context)
    val size = LocalSize.current
    val plan = if (minOf(size.width, size.height) < EVENTS_SIZE.dp) null
        else todayPlan(d, context, size.width.value - MARGIN, size.height.value - MARGIN)
    GlanceTheme { if (plan != null) TodayEvents(context, d, plan) else TodayDate(context, d) }
}

/** The date alone, filling the widget. */
@Composable
private fun TodayDate(context: Context, d: Data) {
    val size = LocalSize.current
    val icon = minOf(size.width, size.height) < ICON_SIZE.dp
    val pad = if (icon) 6 else if (minOf(size.width, size.height) < 150.dp) 10 else 14
    val p = ymdOf(d.today, CalendarKind.PERSIAN)
    val day = d.f.num(p.day.toInt())
    val month = d.f.monthName(CalendarKind.PERSIAN, p.month.toInt())
    val year = d.f.num(p.year)
    val words = when {
        size.width >= ROW_WIDTH.dp && size.width >= size.height * ROW_SHAPE -> DateWords(day, null, listOf(month, d.f.wday(d.today) + " " + year), row = true)
        icon -> DateWords(day, null, listOf(month))
        else -> DateWords(day, d.f.wday(d.today), listOf("$month $year"))
    }
    DatePicture(
        context, d, words, size.width.value - 2 * pad, size.height.value - 2 * pad,
        GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(if (icon) 16.dp else 24.dp).padding(pad.dp)
            .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_TODAY)))
            .semantics { contentDescription = d.f.wday(d.today) + " " + d.f.persianLong(d.today) },
    )
}

/** An event's block in dp at text scale [k]; [tight] when three or more share the widget. */
private class Block(val item: Item, val name: StaticLayout, val under: StaticLayout, val tight: Boolean, val k: Float) {
    val pad = if (tight) 2f else 4f
    val nameLine = (if (tight) 14 else 16) * k
    val underLine = (if (tight) 13 else 14) * k
    val height = 2 * pad + name.lineCount * nameLine + underLine
    val whole = under.lineCount == 1 && !breaksWord(name)
}

/** What the Today widget shows: the date's size, the event blocks and the line for the events left out. */
private class TodayPlan(val date: Float, val width: Float, val top: Float, val bottom: Float, val blocks: List<Block>, val more: More?)

/** "3 more" in one line, with a dot each for the first of them. */
private class More(val text: StaticLayout, val dots: List<Item>, val k: Float, val height: Float)

private const val SIDE = 10f
private const val BLOCK_SIDE = 9f
private const val BLOCK_GAP = 4f
private const val TIGHT_GAP = 3f

/**
 * All the events when they fit under the date, else as many as fit whole and "3 more". The text
 * has the user's size, or as near to it as lets the next event's whole name in; a name takes two
 * lines, more only when nothing else helps. Null when not even the next event fits.
 */
private fun todayPlan(d: Data, context: Context, width: Float, height: Float): TodayPlan? {
    val grow = minOf(width, height) / (TODAY_SIZE - MARGIN)
    val date = grow.coerceIn(0.75f, 2f)
    val small = date.coerceAtMost(1f)
    val inner = width - 2 * SIDE
    val scale = context.resources.configuration.fontScale * grow.coerceIn(1f, 1.3f)
    val scales = generateSequence(scale) { it * 0.95f }.takeWhile { it > 0.85f }.toList() + 0.85f // 11 dp letters
    fun block(item: Item, k: Float, tight: Boolean): Block {
        val room = inner - 2 * BLOCK_SIDE
        // In the low blocks the dots under a Persian name would touch the line below it.
        val persian = if (tight) 1f else PERSIAN
        val under = d.f.dm(item.date, CalendarKind.PERSIAN) + d.f.sep + d.f.countdown(d.today, item.date, true)
        return Block(
            item, layoutText(context, d.title(item), (if (tight) 12 else 13) * k, (if (tight) 14 else 16) * k, 600, room, d.f.rtl, persian),
            layoutText(context, under, 11 * k, 14 * k, 400, room, d.f.rtl, persian), tight, k,
        )
    }
    /** As near to [k] as the low blocks may be. */
    fun tightScales(k: Float) = listOf(k, k * 0.96f, k * 0.92f, k * 0.9f).filter { it >= 0.9f }
    fun plan(count: Int, pill: Boolean, tight: Boolean, k: Float, lines: Int): TodayPlan? {
        val blocks = d.up.take(count).map { block(it, k, tight) }
        val top = if (tight) 10f else 13 * small
        val bottom = if (tight) 7f else 10 * small
        val rest = d.up.drop(count)
        val more = if (!pill) null else (minOf(rest.size, 3) downTo 1).firstNotNullOfOrNull { n ->
            val room = inner - 2 * BLOCK_SIDE - (11 + 7 * (n - 1)) * k - 7 - 2 * INK
            More(layoutText(context, d.f.t.moreEvents(d.f.num(rest.size)), 12 * k, 14 * k, 600, room, d.f.rtl), rest.take(n), k, (if (tight) TIGHT_PILL else PILL) * k).takeIf { it.text.lineCount == 1 }
        } ?: return null
        val gap = if (tight) TIGHT_GAP else BLOCK_GAP
        val pillRoom = if (more != null) more.height + gap else 0f
        // Three small blocks, or a very long name, may take a little from the date, too.
        val page = if (tight && k < 1 || lines > 2) date * 0.9f else date
        val need = top + bottom + DATE_HEIGHT * page + blocks.sumOf { it.height + gap.toDouble() }.toFloat() + pillRoom
        return TodayPlan(page, inner, top, bottom, blocks, more)
            .takeIf { need <= height && blocks.all { it.whole && it.name.lineCount <= lines } }
    }
    val all = d.up.size
    if (all == 0) return TodayPlan(date, inner, 13 * small, 10 * small, emptyList(), null)
    for (lines in listOf(2, 9)) {
        for (k in scales) {
            if (all <= MOST) {
                plan(all, false, false, k, lines)?.let { return it }
                if (all > 2) tightScales(k).forEach { t -> plan(all, false, true, t, lines)?.let { return it } }
            }
            for (n in minOf(all - 1, MOST) downTo 1) {
                plan(n, true, false, k, lines)?.let { return it }
                if (n > 1) tightScales(k).forEach { t -> plan(n, true, true, t, lines)?.let { return it } }
            }
        }
    }
    return scales.firstNotNullOfOrNull { plan(1, false, false, it, 9) }
}

/** No more blocks than this, in a widget of any height. */
private const val MOST = 6
private const val PILL = 24f
private const val TIGHT_PILL = 19f

/** The date's height at its normal size: the weekday's line and the day's. */
private const val DATE_HEIGHT = 54f

@Composable
private fun TodayEvents(context: Context, d: Data, plan: TodayPlan) {
    val density = context.resources.displayMetrics.density
    val side = if (d.flip) Alignment.End else Alignment.Start
    Column(
        GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp)
            .padding(start = SIDE.dp, end = SIDE.dp, top = plan.top.dp, bottom = plan.bottom.dp)
            .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_TODAY))),
        horizontalAlignment = side,
    ) {
        val (weekday, date) = datePage(d, plan.date * density, (plan.width - 12 + 2 * INK) * density, INK * density)
        Box(
            GlanceModifier.fillMaxWidth().padding(horizontal = (6 - INK).dp).semantics { contentDescription = d.f.wday(d.today) + " " + d.f.persianLong(d.today) },
            contentAlignment = Alignment(side, Alignment.Top),
        ) {
            Picture(weekday, density, dim)
            Picture(date, density, GlanceTheme.colors.onSurface)
        }
        Spacer(GlanceModifier.defaultWeight())
        Column(GlanceModifier.fillMaxWidth()) {
            plan.more?.let { more ->
                val line = more.text
                Column(GlanceModifier.fillMaxWidth().semantics { contentDescription = line.text.toString() }) {
                    Line(
                        d, GlanceModifier.fillMaxWidth().height(more.height.dp).cornerRadius((more.height / 2).dp).background(GlanceTheme.colors.surfaceVariant).padding(horizontal = BLOCK_SIDE.dp),
                        { Picture(dots(more.dots, 11 * more.k * density), density, null) },
                        { Spacer(GlanceModifier.width((7 - INK).dp)) },
                        {
                            Picture(page(textWidth(line, INK * density), more.height * density) { drawText(it, line, 0f, more.height * density, INK * density, d.f.rtl) }, density, GlanceTheme.colors.onSurface)
                        },
                    )
                    Spacer(GlanceModifier.height((if (plan.blocks.any { it.tight }) TIGHT_GAP else BLOCK_GAP).dp))
                }
            }
            plan.blocks.forEachIndexed { n, b ->
                val gap = if (n == plan.blocks.lastIndex) 0f else if (b.tight) TIGHT_GAP else BLOCK_GAP
                Column(GlanceModifier.fillMaxWidth()) {
                    Box(
                        GlanceModifier.fillMaxWidth().height(b.height.dp).cornerRadius(if (b.tight) 8.dp else 9.dp)
                            .background(Color(if (b.item.kind == ItemKind.EVENT) EVENT_BLOCK else itemColor(b.item.kind))).padding(horizontal = (BLOCK_SIDE - INK).dp)
                            .clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, b.item.date)))
                            .semantics { contentDescription = b.name.text.toString() + d.f.sep + b.under.text },
                        contentAlignment = Alignment(side, Alignment.CenterVertically),
                    ) {
                        Picture(
                            page(maxOf(textWidth(b.name, INK * density), textWidth(b.under, INK * density)), b.height * density) {
                                drawText(it, b.name, (if (d.f.rtl) b.pad - 1 else b.pad) * density, b.nameLine * density, INK * density, d.f.rtl)
                                drawText(it, b.under, (b.pad + b.name.lineCount * b.nameLine) * density, b.underLine * density, INK * density, d.f.rtl)
                            },
                            density, ColorProvider(Color.White),
                        )
                    }
                    if (gap > 0) Spacer(GlanceModifier.height(gap.dp))
                }
            }
        }
    }
}

/** [b] at its own size on a screen of [density]. */
@Composable
private fun Picture(b: Bitmap, density: Float, tint: ColorProvider?) =
    Image(ImageProvider(b), null, GlanceModifier.width((b.width / density).dp).height((b.height / density).dp), ContentScale.Fit, tint?.let { ColorFilter.tint(it) })

/** A clear picture, [width] by [height] pixels, for [draw]. */
private fun page(width: Float, height: Float, draw: (Canvas) -> Unit): Bitmap =
    Bitmap.createBitmap(ceil(width).toInt(), height.toInt(), Bitmap.Config.ARGB_8888).also { draw(Canvas(it)) }

/** The colours of the events that are left out, side by side, each over the one before; [size] pixels each. */
private fun dots(items: List<Item>, size: Float): Bitmap {
    val step = size * 7 / 11
    val ring = size * 1.5f / 11
    val clear = Paint(Paint.ANTI_ALIAS_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR) }
    val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    return page(size + step * (items.size - 1) + 4, size + 4) { c ->
        items.forEachIndexed { n, it ->
            val x = 2 + size / 2 + n * step
            c.drawCircle(x, 2 + size / 2, size / 2 + if (n == 0) 0f else ring, clear)
            c.drawCircle(x, 2 + size / 2, size / 2, paint.apply { color = (if (it.kind == ItemKind.EVENT) EVENT_BLOCK else itemColor(it.kind)).toInt() })
        }
    }
}

/**
 * The weekday, and under it the day with the month over the year beside it: two pictures of one
 * size, each in its own colour. [k] is pixels to the dp, less when [room] pixels are too few.
 */
private fun datePage(d: Data, k: Float, room: Float, ink: Float): Pair<Bitmap, Bitmap> {
    val rtl = d.f.rtl
    val p = ymdOf(d.today, CalendarKind.PERSIAN)
    val day = d.f.num(p.day.toInt())
    val lines = listOf(d.f.monthName(CalendarKind.PERSIAN, p.month.toInt()), d.f.num(p.year))
    fun paint(size: Float, weight: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = android.graphics.Color.WHITE
        typeface = weighted(weight)
        textSize = size
    }
    fun height(paint: Paint, text: String) = Rect().also { paint.getTextBounds(text, 0, text.length, it) }.height()
    fun draw(k: Float): Pair<Bitmap, Bitmap>? {
        // Persian digits are drawn smaller than Latin ones at the same text size: as high as those.
        val big = paint(35 * k, 400).apply { if (rtl) textSize *= height(this, "28").toFloat() / height(this, "۲۸") }
        val rest = if (rtl) PERSIAN else 1f
        val small = paint(14 * k * rest, 600)
        val name = paint(12 * k * rest, 500)
        val beside = big.measureText(day) + 6 * k
        val width = maxOf(beside + lines.maxOf(small::measureText), name.measureText(d.f.wday(d.today))) + 2 * ink
        if (width > room) return null
        fun Canvas.put(text: String, paint: Paint, x: Float, baseline: Float) = drawText(text, if (rtl) width - ink - x - paint.measureText(text) else ink + x, baseline * k, paint)
        return page(width, DATE_HEIGHT * k) { it.put(d.f.wday(d.today), name, 0f, 12f) } to page(width, DATE_HEIGHT * k) {
            it.put(day, big, 0f, 47.5f)
            it.put(lines[0], small, beside, 32f)
            it.put(lines[1], small, beside, 48f)
        }
    }
    return generateSequence(k) { it * 0.97f }.firstNotNullOf(::draw)
}

/** Medium (4×2) "Coming up": the Persian date, the next events with their dates and days left, and "+" for a new event. */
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
private fun ComingUpUi(context: Context, options: Bundle? = null) {
    val d = data(context)
    GlanceTheme {
        val size = LocalSize.current
        val density = context.resources.displayMetrics.density
        val list = comingList(d, context, size.width.value, size.height.value)
        val dateSide: @Composable RowScope.() -> Unit = {
            val p = ymdOf(d.today, CalendarKind.PERSIAN)
            DatePicture(
                context, d, DateWords(d.f.num(p.day.toInt()), d.f.wday(d.today), listOf(d.f.monthName(CalendarKind.PERSIAN, p.month.toInt()), d.f.num(p.year))),
                list.date.toFloat(), size.height.value - 2 * LIST_TOP,
                GlanceModifier.width(list.date.dp).fillMaxHeight().semantics { contentDescription = d.f.wday(d.today) + " " + d.f.persianLong(d.today) },
            )
        }
        val items: @Composable RowScope.() -> Unit = {
            Column(GlanceModifier.defaultWeight(), horizontalAlignment = d.start) {
                if (list.head) {
                    Line(
                        d, GlanceModifier.fillMaxWidth(),
                        { Words(d, d.f.t.widgetComingUp, modifier = GlanceModifier.defaultWeight(), style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 14.sp, fontWeight = FontWeight.Medium)) },
                        {
                            CircleIconButton(
                                imageProvider = ImageProvider(R.drawable.ic_shortcut_add), contentDescription = d.f.t.editorNew,
                                onClick = open(context, MainActivity.ACTION_NEW_EVENT, options = options),
                                modifier = GlanceModifier.size(32.dp),
                            )
                        },
                    )
                    Spacer(GlanceModifier.height((LIST_HEAD - 32).dp))
                }
                if (d.up.isEmpty()) Words(d, d.f.t.nothingComingUp, style = TextStyle(color = dim, fontSize = 13.sp))
                list.rows.forEachIndexed { n, it ->
                    if (n > 0) Spacer(GlanceModifier.height(TIGHT_GAP.dp))
                    ListRow(d, it, context, density, options)
                }
            }
        }
        Row(
            GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(horizontal = LIST_SIDE.dp, vertical = LIST_TOP.dp)
                .clickable(open(context, MainActivity.ACTION_TODAY, options = options)),
        ) {
            val parts = if (list.date == 0) listOf(items) else if (d.flip) listOf(items, dateSide) else listOf(dateSide, items)
            parts.forEachIndexed { n, part ->
                if (n > 0) Spacer(GlanceModifier.width(LIST_GAP.dp))
                part()
            }
        }
    }
}

private const val LIST_SIDE = 16f
private const val LIST_TOP = 12f
private const val LIST_GAP = 12f
/** The heading with its "+" and the space under it. */
private const val LIST_HEAD = 36f
/** The room in a row beside its texts: the paddings, the dot and its space. */
private const val ROW_ROOM = 36f

/** An event in the list, in dp at text scale [k]: the name, its Persian date under it, and the days [left] at the end, or after the date when the name needs their room. */
private class ListItem(val item: Item, val name: StaticLayout, val under: StaticLayout, val left: StaticLayout?, val pad: Float, val k: Float) {
    val nameLine = 15 * k
    val underLine = 13 * k
    val height = 2 * pad + name.lineCount * nameLine + under.lineCount * underLine
    val whole = !breaksWord(name) && !breaksWord(under) && under.lineCount <= (if (left == null) 2 else 1)
}

/** What the Coming up widget shows: the width of the date's column (0 without one), the heading and the events. */
private class ComingList(val date: Int, val head: Boolean, val rows: List<ListItem>)

/** The event [it] in a row [room] dp wide, at text scale [k]: the days left in words in a list that is [tall], short beside a date's column. */
private fun listItem(d: Data, context: Context, it: Item, room: Float, k: Float, pad: Float, tall: Boolean, lines: Int = Int.MAX_VALUE): ListItem {
    val text = room - ROW_ROOM
    val date = d.f.dm(it.date, CalendarKind.PERSIAN)
    // No line begins with the "·".
    val sep = if (d.f.sep.startsWith(' ')) "\u00A0" + d.f.sep.drop(1) else d.f.sep
    val days = if (tall) d.f.countdown(d.today, it.date, true) else d.f.countdownShort(d.today, it.date)
    fun small(s: String, w: Float, weight: Int) = layoutText(context, s, 11 * k, 13 * k, weight, w, d.f.rtl, 1f)
    fun name(w: Float) = layoutText(context, d.title(it), 13 * k, 15 * k, 400, w, d.f.rtl, 1f, lines)
    val left = small(days, text, 500)
    val beside = text - textWidth(left, 0f) / context.resources.displayMetrics.density - 2 * INK - 8
    val one = if (beside < 50) null else ListItem(it, name(beside), small(date, beside, 400), left, pad, k)
    val two = ListItem(it, name(text), small(date + sep + days, text, 400), null, pad, k)
    return one?.takeIf { it.whole && (!two.whole || it.height <= two.height) } ?: two
}

/**
 * Three events, each with its date, or as many more as fit whole (a list drops events from its end);
 * fewer only when even a little smaller text does not let three in. A widget higher than wide is all
 * list. The date's column gets narrower, and then the heading goes, when the next event's whole name
 * needs their room.
 */
private fun comingList(d: Data, context: Context, width: Float, height: Float): ComingList {
    val tall = height > width
    val font = context.resources.configuration.fontScale
    val up = d.up.take(MOST)
    val dates = if (tall) listOf(0) else listOf(80, 72, 60, 48).filter { it <= width * 0.24f }
    if (up.isEmpty()) return ComingList(dates.first(), true, emptyList())
    fun item(it: Item, room: Float, k: Float, pad: Float, lines: Int = Int.MAX_VALUE) = listItem(d, context, it, room, k, pad, tall, lines)
    /** The height of the heading beside its "+", at the user's text size. */
    fun headHeight(room: Float) = maxOf(LIST_HEAD, measure(context, d.f.t.widgetComingUp, 14f, room - 32).height + LIST_HEAD - 32)
    /** The first events that fit whole, one after the other. */
    fun rows(date: Int, head: Boolean, margin: Float, k: Float, pad: Float): List<ListItem> {
        val room = width - 2 * LIST_SIDE - margin - if (date > 0) date + LIST_GAP else 0f
        var left = height - 2 * LIST_TOP - margin - (if (head) headHeight(room) else 0f) + TIGHT_GAP
        return up.map { item(it, room, k, pad) }.takeWhile { r -> left -= r.height + TIGHT_GAP; r.whole && left >= 0 }
    }
    val want = minOf(3, up.size)
    val pads = if (tall) listOf(9f, 5f, 2f) else listOf(5f, 2f)
    for (after in listOf(false, true)) for (k in listOfNotNull(1.15f.takeIf { tall }, 1f, 0.95f, 0.9f)) for (pad in pads) for (date in dates.take(2))
        // First with the days left at the end of every row, then also after the date.
        rows(date, true, MARGIN, k * font, pad).takeIf { l -> l.size >= want && (after || l.all { it.left != null }) }?.let { return ComingList(date, true, it) }
    val least = (11 / (13 * font)).coerceAtMost(0.9f)
    for (margin in listOf(MARGIN, 0f)) for (k in generateSequence(1f) { it * 0.92f }.takeWhile { it > least }.toList() + least) for (head in listOf(true, false)) for (date in dates)
        rows(date, head, margin, k * font, 2f).takeIf { it.isNotEmpty() }?.let { return ComingList(date, head, it) }
    // Longer than the whole widget: only then does a name end in "…".
    val room = width - 2 * LIST_SIDE - if (dates.last() > 0) dates.last() + LIST_GAP else 0f
    val k = 11 / 13f
    val lines = ((height - 2 * LIST_TOP - 4 - 2 * 13 * k) / (15 * k)).toInt().coerceAtLeast(1)
    return ComingList(dates.last(), false, listOf(item(up[0], room, k, 2f, lines)))
}

@Composable
private fun ListRow(d: Data, row: ListItem, context: Context, density: Float, options: Bundle? = null) {
    val it = row.item
    val side = if (d.flip) Alignment.End else Alignment.Start
    // The name and the date under it: two pictures of one size, each in its own colour, so that no letter is cut between them.
    val width = maxOf(textWidth(row.name, INK * density), textWidth(row.under, INK * density))
    fun words(text: StaticLayout, top: Float, line: Float, w: Float = width) =
        page(w, row.height * density) { c -> drawText(c, text, top * density, line * density, INK * density, d.f.rtl) }
    Line(
        d,
        GlanceModifier.fillMaxWidth().height(row.height.dp).background(GlanceTheme.colors.secondaryContainer).cornerRadius(10.dp).padding(horizontal = 10.dp)
            .clickable(open(context, MainActivity.ACTION_DAY, it.date, options))
            .semantics { contentDescription = listOfNotNull(row.name.text, row.under.text, row.left?.text).joinToString(d.f.sep) },
        { Dot(it) },
        { Spacer(GlanceModifier.width((8 - INK).dp)) },
        {
            Box(GlanceModifier.defaultWeight(), contentAlignment = Alignment(side, Alignment.CenterVertically)) {
                Picture(words(row.name, row.pad, row.nameLine), density, GlanceTheme.colors.onSecondaryContainer)
                Picture(words(row.under, row.pad + row.name.lineCount * row.nameLine, row.underLine), density, dim)
            }
        },
        {
            row.left?.let { left ->
                Picture(words(left, (row.height - row.underLine) / 2, row.underLine, textWidth(left, INK * density)), density, GlanceTheme.colors.primary)
            }
        },
    )
}

/**
 * "Coming up" on the outer screen of a Flip (rule android-cover-screen-widget): the weekday, the
 * Persian day in large numbers, the month and the year, "+" for a new yearly event, and under them
 * as many of the next events as fit whole, each with its Persian date and the days left. No
 * Gregorian date: the outer screen's clock has it. Where the screen gives about half the height, it
 * is the 4×2 Coming up widget. Every tap opens the app on the phone's main screen.
 */
class CoverWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent { CoverUi(context) }
    }

    override suspend fun providePreview(context: Context, widgetCategory: Int) {
        provideContent { CoverUi(context) }
    }
}

/** From this height (dp) the cover-screen widget has the date over the list; lower, it is the 4×2 layout. */
private const val COVER_HEIGHT = 300
/** The date on the cover screen, times its size in the Today widget. */
private const val COVER_DATE = 1.5f
private const val COVER_ADD = 40f
private const val COVER_GAP = 10f
/** A Glance column shows ten children and drops the rest. */
private const val COVER_MOST = 10

/** What the cover-screen widget shows: the date's two pictures and the events that fit whole under them. */
private class CoverPlan(val weekday: Bitmap, val date: Bitmap, val rows: List<ListItem>)

/**
 * As many of the next events as fit whole under the date, in their order, at the user's text size;
 * the rows get the room that is left. Smaller letters (down to 11 dp) only when not even the next
 * event fits; an event that does not fit even then is left out: no name ends in "…".
 */
private fun coverPlan(d: Data, context: Context, width: Float, height: Float): CoverPlan {
    val density = context.resources.displayMetrics.density
    val font = context.resources.configuration.fontScale
    val room = width - 2 * LIST_SIDE - MARGIN
    val (weekday, date) = datePage(d, COVER_DATE * density, (room - COVER_ADD - LIST_GAP) * density, INK * density)
    val under = height - 2 * LIST_TOP - MARGIN - maxOf(date.height / density, COVER_ADD) - COVER_GAP
    fun rows(k: Float, pad: Float): List<ListItem> {
        var left = under + TIGHT_GAP
        // A line that fills its row has clear room at both ends ([INK]), which the row must hold too.
        return d.up.take(COVER_MOST).map { listItem(d, context, it, room - INK, k, pad, tall = true) }.takeWhile { r -> left -= r.height + TIGHT_GAP; r.whole && left >= 0 }
    }
    val most = rows(font, 5f)
    if (most.isNotEmpty()) return CoverPlan(weekday, date, listOf(9f, 7f).firstNotNullOfOrNull { pad -> rows(font, pad).takeIf { it.size == most.size } } ?: most)
    val least = (11 / (13 * font)).coerceAtMost(0.9f)
    val small = (generateSequence(0.92f) { it * 0.92f }.takeWhile { it > least }.toList() + least).firstNotNullOfOrNull { k -> rows(k * font, 2f).takeIf { it.isNotEmpty() } }
    return CoverPlan(weekday, date, small.orEmpty())
}

@Composable
private fun CoverUi(context: Context) {
    val size = LocalSize.current
    val options = mainScreen()
    if (size.height < COVER_HEIGHT.dp) ComingUpUi(context, options) else CoverDate(context, options)
}

/** The date over the list. */
@Composable
private fun CoverDate(context: Context, options: Bundle) {
    val d = data(context)
    GlanceTheme {
        val size = LocalSize.current
        val density = context.resources.displayMetrics.density
        val plan = coverPlan(d, context, size.width.value, size.height.value)
        val side = if (d.flip) Alignment.End else Alignment.Start
        Column(
            GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(horizontal = LIST_SIDE.dp, vertical = LIST_TOP.dp)
                .clickable(open(context, MainActivity.ACTION_TODAY, options = options)),
            horizontalAlignment = side,
        ) {
            Line(
                d, GlanceModifier.fillMaxWidth(),
                {
                    Box(
                        GlanceModifier.defaultWeight().semantics { contentDescription = d.f.wday(d.today) + " " + d.f.persianLong(d.today) },
                        contentAlignment = Alignment(side, Alignment.CenterVertically),
                    ) {
                        Picture(plan.weekday, density, dim)
                        Picture(plan.date, density, GlanceTheme.colors.onSurface)
                    }
                },
                {
                    CircleIconButton(
                        imageProvider = ImageProvider(R.drawable.ic_shortcut_add), contentDescription = d.f.t.editorNew,
                        onClick = open(context, MainActivity.ACTION_NEW_EVENT, options = options),
                        modifier = GlanceModifier.size(COVER_ADD.dp),
                    )
                },
            )
            Spacer(GlanceModifier.height(COVER_GAP.dp))
            if (d.up.isEmpty()) Words(d, d.f.t.nothingComingUp, style = TextStyle(color = dim, fontSize = 13.sp))
            Column(GlanceModifier.fillMaxWidth()) {
                plan.rows.forEachIndexed { n, it ->
                    Column(GlanceModifier.fillMaxWidth()) {
                        if (n > 0) Spacer(GlanceModifier.height(TIGHT_GAP.dp))
                        ListRow(d, it, context, density, options)
                    }
                }
            }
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
 * for the 12 months as a 3×4 grid), previous and next month, Today; tap a day to see it in both calendars.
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
    return generateSequence(sp) { it * 0.93f }.takeWhile { it > least }.toList() + least
}

/** The Month widget's measures, in dp, at text scale [k]; the month and Today as Android's own buttons ([ready]) or ours. */
private class MonthSizes(
    val ready: Boolean, val k: Float, val switchUnder: Boolean, val seg: Float, val pill: Float, val pad: Int, val arrow: Int,
    val dateLines: Int, val otherLines: Int, val next: String?, val nextLines: Int, val width: Float, val weekday: Float, val rows: Int, val months: Boolean,
    /** What is left under the buttons, and whether everything is whole. */
    val room: Float, val whole: Boolean,
)

/**
 * The largest text with which the Month widget shows its two dates, the next event's whole name if
 * [next] is given, the calendar switch, the month, the arrows and Today, and leaves the grid readable. The switch is
 * beside the dates, or under them when that is too narrow. [ready]: the same with Glance's
 * FilledButton, whose text and paddings have one size only, or null when that is not whole.
 */
private fun monthSizes(context: Context, d: Data, width: Float, height: Float, date: String, other: String, next: String?, title: String, weekday: String, rows: Int, months: Boolean, ready: Boolean = false): MonthSizes? {
    val f = d.f
    val scale = context.resources.configuration.fontScale
    val cell = if (months) (1..12).maxOf { measure(context, f.monthName(CalendarKind.PERSIAN, it), letterSizes(context, 13f).last()).height } + 6
    // Persian digits are drawn smaller than Latin ones: they need 12 dp letters to be read as easily.
    else measure(context, f.num(30), letterSizes(context, 12f).last() * if (f.rtl) 12 / 9f else 1f, bold = true).height + 3
    fun at(k: Float, under: Boolean): MonthSizes {
        val q = (k * scale).coerceAtMost(1f) // buttons shrink only with text below its normal size
        val names = listOf(CalendarKind.PERSIAN, CalendarKind.GREGORIAN).map { measure(context, f.calName(it), 12 * k, bold = true) }
        val switchW = names.sumOf { it.width + 24.0 }.toFloat()
        val seg = maxOf(30 * q, names.maxOf { it.height })
        val headW = (if (under) width else width - switchW) - 6
        val dateBox = measure(context, date, 14 * k, headW, bold = true)
        val otherBox = measure(context, other, 12 * k, headW)
        val nextBox = next?.let { measure(context, it, 12 * k, headW) }
        val titleBox = measure(context, title, 14 * k, bold = true)
        val labels = titleBox.width + measure(context, f.t.today, 14 * k, bold = true).width
        val wide = labels + 4 * 12 + 2 * 40 + 8 <= width
        val pad = if (ready) 16 else if (wide) 12 else 7
        val arrow = if (wide) 40 else 30
        val pill = if (ready) maxOf(titleBox.height, 18f) + 20 else maxOf(36 * q, titleBox.height)
        val weekdayH = if (months) 0f else measure(context, weekday, 11 * k).height
        val left = height - pill - 10 - (if (under) seg + 6 else 0f)
        val head = (dateBox.height + otherBox.height + (nextBox?.height ?: 0f)).coerceAtLeast(if (under) 0f else seg)
        val nextLines = nextBox?.lines ?: 0
        val whole = left - head >= weekdayH + rows * cell && switchW <= width && labels + 4 * pad + 2 * arrow + 8 <= width &&
            (under || headW >= 110 && dateBox.lines == 1 && otherBox.lines == 1 && nextLines <= 3)
        return MonthSizes(ready, k, under, seg, pill, pad, arrow, dateBox.lines, otherBox.lines, next, nextLines, width, weekdayH, rows, months, left - head, whole)
    }
    if (ready) return at(1f, false).takeIf { it.whole } ?: at(1f, true).takeIf { it.whole }
    val scales = letterSizes(context, 12f).map { it / 12 }
    return scales.firstNotNullOfOrNull { k -> at(k, false).takeIf { it.whole } ?: at(k, true).takeIf { it.whole } } ?: at(scales.last(), true)
}

@Composable
private fun MonthContent(context: Context, saved: Preferences) {
    val d = data(context)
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
    val other = f.long(sel, CalendarKind.GREGORIAN)
    val up = d.store.book.comingUp(sel, d.prefs.occasions)
    val next = up.firstOrNull()?.let { d.title(it) + f.sep.replaceFirst(" ·", "\u00A0·") + f.countdown(sel, it.date, sel == d.today) }
    val shown = (if (months) f.num(month.year) else f.monthTitle(month)) + if (months) " ▴" else " ▾"
    // "Coming up" under the grid, up to four items, when they fit whole and the grid stays easy to tap.
    val large = if (f.rtl) context.resources.configuration.fontScale.coerceIn(1f, 1.4f) else 1f
    val listHead = 4 + measure(context, f.t.widgetComingUp, 13f, bold = true).height
    fun spare(z: MonthSizes) = z.room - z.weekday - z.rows * (if (z.months) 36f else 27 * large)
    // Persian digits are drawn smaller than Latin ones at the same text size.
    val digits = if (f.rtl) 18f else 14f
    val numberH = measure(context, f.num(30), digits, bold = true).height + 3
    fun list(z: MonthSizes): List<Chip> {
        // A third and a fourth item only when the numbers stay as large.
        fun room(n: Int) = spare(z) - listHead - if (n > 2 && !z.months) (z.rows * (numberH - 27 * large)).coerceAtLeast(0f) else 0f
        return (minOf(4, up.size) downTo 2).firstNotNullOfOrNull { n -> up.take(n).map { chip(d, it, context, z.width) }.takeIf { l -> l.sumOf { it.height + CHIP_GAP.toDouble() } <= room(n) } }
            ?: up.take(1).map { chip(d, it, context, z.width, room(1) - CHIP_GAP) }.filter { it.whole }
    }
    fun gridH(z: MonthSizes) = z.room - list(z).let { l -> if (l.isEmpty()) 0f else listHead + l.sumOf { it.height + CHIP_GAP.toDouble() }.toFloat() }
    fun cellH(z: MonthSizes) = ((gridH(z) - z.weekday) / z.rows).coerceIn(12f, 60f)
    fun daySp(z: MonthSizes) = letterSizes(context, digits * (minOf(cellH(z), z.width / 7 - 1) / 44).coerceAtLeast(1f)).let { l -> l.firstOrNull { sp -> measure(context, f.num(30), sp, bold = true).let { it.height + 3 <= cellH(z) && it.width <= z.width / 7 - 5 } } ?: l.last() }
    // Less the paddings, and 2 dp for rounding.
    fun at(margin: Float, ready: Boolean, next: String?, day: String = date, second: String = other, title: String = shown, rows: Int = if (months) 4 else weeks.size, names: Boolean = months) =
        monthSizes(context, d, size.width.value - 24 - margin, size.height.value - 26 - margin, day, second, next, title, weekdayName(grid.weekdays[0], f.lang, true).take(1), rows, names, ready)
    // Android's own buttons are higher and wider than ours: they are used where the numbers stay as large and as easy to tap with the
    // longest dates and title over six weeks, and the 12 months fit. No event is asked, so that the buttons stay the same whichever day or month shows.
    fun widest(texts: List<String>) = texts.maxBy { measure(context, it, 14f, bold = true).width }
    fun titles(kind: CalendarKind) = monthOf(kind, sel).year.let { y -> (1..12).map { f.monthTitle(makeMonth(kind, y, it.toUByte())) } }
    val longest = widest(CalendarKind.entries.flatMap(::titles)) + " ▾"
    val longestDay = widest(grid.weekdays.map { weekdayName(it, f.lang, false) }) + " " + f.num(30) + " " + widest(titles(CalendarKind.PERSIAN))
    val longestOther = widest((1..12).map { f.long("%04d-%02d-28".format(java.util.Locale.ROOT, monthOf(CalendarKind.GREGORIAN, sel).year, it), CalendarKind.GREGORIAN) })
    fun fits(names: Boolean) = at(MARGIN, true, null, longestDay, longestOther, longest, if (names) 4 else 6, names)?.let { spare(it) >= 0 && (names || it.room - it.weekday >= it.rows * numberH) } ?: false
    val ready = fits(false) && fits(true)
    // The next event is under the dates only when "Coming up" has no room, and only whole.
    val margins = if (ready) listOf(MARGIN) else listOf(MARGIN, 0f)
    val z = margins.firstNotNullOfOrNull { m -> at(m, ready, null)?.takeIf { it.whole && list(it).isNotEmpty() } }
        ?: listOf(next, null).firstNotNullOfOrNull { n -> margins.firstNotNullOfOrNull { m -> at(m, ready, n)?.takeIf { it.whole } } }
        ?: at(0f, false, null)!!
    val width = z.width
    val list = list(z)
    val gridH = gridH(z)

    Column(GlanceModifier.fillMaxSize().background(GlanceTheme.colors.widgetBackground).cornerRadius(24.dp).padding(12.dp), horizontalAlignment = d.start) {
        @Composable fun switch(kind: CalendarKind) = Seg(d, f.calName(kind), cal == kind, act(Nav.CAL, kind.name), z)
        val gap: @Composable RowScope.() -> Unit = { Spacer(GlanceModifier.width(4.dp)) }
        Line(
            d, GlanceModifier.fillMaxWidth(),
            {
                Column(GlanceModifier.defaultWeight().clickable(actionStartActivity(openIntent(context, MainActivity.ACTION_DAY, sel))), horizontalAlignment = d.start) {
                    Words(d, date, maxLines = z.dateLines, style = TextStyle(color = GlanceTheme.colors.onSurface, fontSize = (14 * z.k).sp, fontWeight = FontWeight.Medium))
                    Words(d, other, maxLines = z.otherLines, style = TextStyle(color = dim, fontSize = (12 * z.k).sp))
                    if (z.next != null) Words(d, z.next, maxLines = z.nextLines, style = TextStyle(color = dim, fontSize = (12 * z.k).sp))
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
                { Pill(d, shown, true, act(Nav.MODE, if (months) "days" else "months"), z) },
                { Spacer(GlanceModifier.defaultWeight()) },
                { Arrow(f.t.previousMonth, right = f.rtl, act(Nav.STEP, "-1"), z) }, gap,
                { Arrow(f.t.nextMonth, right = !f.rtl, act(Nav.STEP, "1"), z) }, gap,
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
            val cellH = cellH(z)
            // The number and its event dot fit the cell. The round mark is behind them, and only as large as the
            // number looks: a Persian line is two to three times as high as its digits.
            val cell = minOf(cellH, width / 7 - 1)
            val daySp = daySp(z)
            val dayH = measure(context, f.num(30), daySp, bold = true).height
            val dots = dayH + 3 <= cellH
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
                            ) {}
                            Box(contentAlignment = Alignment.Center) {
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
            // Its own column: a Glance column keeps at most 10 children.
            Column(GlanceModifier.fillMaxWidth(), horizontalAlignment = d.start) {
                Spacer(GlanceModifier.height(4.dp))
                Words(d, f.t.widgetComingUp, style = TextStyle(color = GlanceTheme.colors.primary, fontSize = 13.sp, fontWeight = FontWeight.Medium))
                list.forEach { ItemChip(d, it, context) }
            }
        }
    }
}

/** One half of the calendar switch: Glance has no segmented buttons. */
@Composable
private fun Seg(d: Data, label: String, on: Boolean, action: androidx.glance.action.Action, z: MonthSizes) {
    val back = if (on) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant
    val ink = if (on) GlanceTheme.colors.onSecondaryContainer else GlanceTheme.colors.onSurfaceVariant
    Capsule(d, label, TextStyle(fontSize = (12 * z.k).sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal, color = ink), back, action, z.seg, 10)
}

@Composable
private fun Pill(d: Data, label: String, strong: Boolean, action: androidx.glance.action.Action, z: MonthSizes) {
    val back = if (strong) GlanceTheme.colors.secondaryContainer else GlanceTheme.colors.surfaceVariant
    val ink = if (strong) GlanceTheme.colors.onSecondaryContainer else GlanceTheme.colors.primary
    if (z.ready) FilledButton(ordered(d, label), action, colors = ButtonDefaults.buttonColors(back, ink), maxLines = 1)
    else Capsule(d, label, TextStyle(fontSize = (14 * z.k).sp, fontWeight = FontWeight.Medium, color = ink), back, action, z.pill, z.pad)
}

/**
 * Our own shape, for the switch, small widgets and large text: FilledButton cannot shrink. Glance's plain Button
 * can, but takes its style from the phone, and stock Android writes that one in capitals.
 */
@Composable
private fun Capsule(d: Data, label: String, style: TextStyle, back: ColorProvider, action: androidx.glance.action.Action, height: Float, pad: Int) {
    Box(
        GlanceModifier.height(height.dp).cornerRadius((height / 2).dp).background(back).padding(horizontal = pad.dp).clickable(action),
        contentAlignment = Alignment.Center,
    ) { Words(d, label, maxLines = 1, style = style) }
}

@Composable
private fun Arrow(says: String, right: Boolean, action: androidx.glance.action.Action, z: MonthSizes) = CircleIconButton(
    imageProvider = ImageProvider(if (right) R.drawable.ic_chevron_right else R.drawable.ic_chevron_left), contentDescription = says, onClick = action,
    modifier = GlanceModifier.size(z.pill.coerceAtMost(z.arrow.toFloat()).dp),
    backgroundColor = GlanceTheme.colors.surfaceVariant, contentColor = GlanceTheme.colors.primary,
)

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
                // A step past either end of the core's range changes nothing (the core throws there).
                Nav.STEP -> runCatching {
                    if (p[K_MODE] == "months") monthWithYear(cur, cur.year + v.toInt()) else if (v == "1") nextMonth(cur) else prevMonth(cur)
                }.onSuccess { show(it) }
                Nav.TODAY -> { p.remove(K_SEL); p.remove(K_YEAR); p.remove(K_MONTH); p[K_MODE] = "days" }
                Nav.MONTH -> { runCatching { makeMonth(cal, cur.year, v.toUByte()) }.onSuccess { show(it) }; p[K_MODE] = "days" }
                Nav.SELECT -> { p[K_SEL] = v; if (daysBetween(cur.firstDay, v) !in 0 until cur.length.toInt()) show(monthOf(cal, v)) }
            }
        }
        MonthWidget().update(context, glanceId)
    }
}

class TodayWidgetReceiver : GlanceAppWidgetReceiver() { override val glanceAppWidget: GlanceAppWidget = TodayWidget() }
/** Offered to a Flip's outer screen only (res/xml/widget_cover.xml and samsung_cover.xml). */
class CoverWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = CoverWidget()
}

class ComingUpWidgetReceiver : GlanceAppWidgetReceiver() { override val glanceAppWidget: GlanceAppWidget = ComingUpWidget() }
class MonthWidgetReceiver : GlanceAppWidgetReceiver() { override val glanceAppWidget: GlanceAppWidget = MonthWidget() }
