package org.gahshomar.wear

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import com.google.common.util.concurrent.ListenableFuture
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.measure
import org.gahshomar.shared.today
import java.time.LocalDate
import java.time.ZoneId

/** What every glance needs: today's Persian date and what is coming, in the user's language. */
class Glance(context: Context, val day: String = today()) {
    private val store = Store.get(context)
    val fmt = Fmt(store.prefs.lang, store.prefs.names)
    val ymd = ymdOf(day, CalendarKind.PERSIAN)
    val items = store.book.comingUp(day, store.prefs.occasions)
    fun title(i: org.gahshomar.core.Item) = fmt.itemTitle(i, store.book)
}

fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
    context, 0,
    Intent(context, WearActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
    PendingIntent.FLAG_IMMUTABLE,
)

internal fun millisToMidnight(): Long {
    val zone = ZoneId.systemDefault()
    val next = LocalDate.now(zone).plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
    return next - System.currentTimeMillis() + 5_000
}

private val ACCENT = 0xFFB0C6FF.toInt()
private val CHIP = 0xFF2B2D35.toInt()
private const val RESOURCES = "1"

/** The tile: weekday, "27 Azar", the year, the next event with its date, and Open. Persian date only, without the app's name. */
class TodayTileService : TileService() {
    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> =
        CallbackToFutureAdapter.getFuture { c ->
            c.set(
                TileBuilders.Tile.Builder()
                    .setResourcesVersion(RESOURCES)
                    .setFreshnessIntervalMillis(millisToMidnight())
                    .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(layout(Glance(this))))
                    .build(),
            )
            "tile"
        }

    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> =
        CallbackToFutureAdapter.getFuture { c ->
            // The tile has no pictures, only texts.
            c.set(ResourceBuilders.Resources.Builder().setVersion(RESOURCES).build())
            "res"
        }

    private fun text(s: String, size: Float, color: Int, bold: Boolean = false, lines: Int = 1, align: Int = LayoutElementBuilders.TEXT_ALIGN_CENTER) =
        LayoutElementBuilders.Text.Builder()
            .setText(s)
            .setMaxLines(lines)
            .setMultilineAlignment(align)
            .setFontStyle(
                LayoutElementBuilders.FontStyle.Builder()
                    .setSize(sp(size))
                    .setColor(argb(color))
                    .setWeight(if (bold) LayoutElementBuilders.FONT_WEIGHT_BOLD else LayoutElementBuilders.FONT_WEIGHT_NORMAL)
                    .build(),
            )
            .build()

    private fun gap(w: Float = 6f) = LayoutElementBuilders.Spacer.Builder().setWidth(dp(w)).build()

    private val watchRtl get() = resources.configuration.layoutDirection == android.view.View.LAYOUT_DIRECTION_RTL

    /** A row in the app's reading direction; the system lays rows out in the watch's. */
    private fun row(f: Fmt, vararg parts: LayoutElementBuilders.LayoutElement): LayoutElementBuilders.Row {
        return LayoutElementBuilders.Row.Builder()
            .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
            .apply { (if (f.rtl == watchRtl) parts.toList() else parts.reversed()).forEach { addContent(it) } }
            .build()
    }

    private fun space(h: Float) = LayoutElementBuilders.Spacer.Builder().setHeight(dp(h)).build()

    /** A piece of the tile with its size in dp. */
    private class Part(val element: LayoutElementBuilders.LayoutElement, val width: Float, val height: Float)

    /** Whether [parts], one under the other in the middle of a round screen [screen] dp wide, stay inside its edge. */
    private fun fits(parts: List<Part>, screen: Float): Boolean {
        val r = screen / 2 - 2
        var y = -parts.sumOf { it.height.toDouble() }.toFloat() / 2
        return parts.all { p ->
            // Letters and rounded corners leave a little room at a part's own corners.
            val inset = minOf(p.height * 0.2f, 5f)
            val far = maxOf(-(y + inset), y + p.height - inset)
            y += p.height
            p.width == 0f || Math.hypot(p.width / 2.0, far.toDouble()) <= r
        }
    }

    private fun boxed(content: LayoutElementBuilders.LayoutElement, side: Float, top: Float, radius: Float, color: Int, click: ModifiersBuilders.Clickable? = null) =
        LayoutElementBuilders.Box.Builder()
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .apply { click?.let { setClickable(it) } }
                    .setPadding(ModifiersBuilders.Padding.Builder().setStart(dp(side)).setEnd(dp(side)).setTop(dp(top)).setBottom(dp(top)).build())
                    .setBackground(
                        ModifiersBuilders.Background.Builder()
                            .setColor(argb(color))
                            .setCorner(ModifiersBuilders.Corner.Builder().setRadius(dp(radius)).build())
                            .build(),
                    )
                    .build(),
            )
            .addContent(content)
            .build()

    private fun layout(g: Glance): LayoutElementBuilders.LayoutElement {
        val f = g.fmt
        // Persian lines are taller and carry their own space; with less padding the tile fits a 192 dp watch.
        val pad = if (f.rtl) 1f else 5f
        val open = ModifiersBuilders.Clickable.Builder()
            .setId("open")
            .setOnClick(
                ActionBuilders.LaunchAction.Builder()
                    .setAndroidActivity(
                        ActionBuilders.AndroidActivity.Builder()
                            .setPackageName(packageName)
                            .setClassName(WearActivity::class.java.name)
                            .build(),
                    )
                    .build(),
            )
            .build()
        val white = 0xFFFFFFFF.toInt()
        val grey = 0xFFC4C6D0.toInt()
        val screen = resources.configuration.run { minOf(screenWidthDp, screenHeightDp) }.toFloat()

        fun line(s: String, size: Float, color: Int, bold: Boolean = false) =
            measure(this, s, size, bold = bold).let { Part(text(s, size, color, bold), it.width, it.height) }
        fun gapOf(h: Float) = Part(space(h), 0f, h)

        /** The weekday and the day with its month, as large as the watch has room for. */
        fun date(size: Float, k: Float = 1f) = listOf(line(f.wday(g.day), 14 * k, ACCENT), line(f.dm(g.day, CalendarKind.PERSIAN), size * k, white, bold = true))
        val year = line(f.num(g.ymd.year), 14f, grey)
        val button = line(f.t.open, 14f, 0xFF002D6E.toInt(), bold = true).let {
            Part(boxed(it.element, 18f, pad + 1, 16f, 0xFFB0C6FF.toInt(), open), it.width + 36, it.height + 2 * pad + 2)
        }

        fun dot(i: org.gahshomar.core.Item) = boxed(LayoutElementBuilders.Spacer.Builder().setWidth(dp(6f)).setHeight(dp(6f)).build(), 0f, 0f, 3f, itemColor(i.kind).toInt())
        /** The next event: its name, a long one on more lines, and under it its Persian date and the days left. */
        fun chip(i: org.gahshomar.core.Item, k: Float = 1f, wide: Float = 0.7f): Part {
            val most = screen * wide
            // Measured a little narrower: the watch's own font may be a touch wider.
            val name = measure(this, g.title(i), 13 * k, most - 4)
            val date = f.dm(i.date, CalendarKind.PERSIAN) + f.sep + f.countdown(g.day, i.date, true)
            // "31 Ordibehesht · Tomorrow" is a little smaller on a small watch before it takes two lines.
            val (size, under) = listOf(12f, 11f, 10.5f, 12f).map { it * k to measure(this, date, it * k, most - 4) }.let { l -> l.firstOrNull { it.second.lines == 1 } ?: l.last() }
            // The start of the text itself: the right for Persian, on a watch in either language.
            val start = LayoutElementBuilders.TEXT_ALIGN_START
            val both = LayoutElementBuilders.Column.Builder().setWidth(dp(most)).setHorizontalAlignment(if (f.rtl == watchRtl) LayoutElementBuilders.HORIZONTAL_ALIGN_START else LayoutElementBuilders.HORIZONTAL_ALIGN_END)
                .addContent(text(g.title(i), 13 * k, white, lines = name.lines, align = start)).addContent(text(date, size, grey, lines = under.lines, align = start)).build()
            return Part(boxed(row(f, dot(i), gap(), both), 10f, pad, 16f, CHIP), most + 32, name.height + under.height + 2 * pad)
        }

        fun tile(item: Part, dateParts: List<Part>, withYear: Boolean = true, withOpen: Boolean = true): List<Part> = buildList {
            addAll(dateParts)
            if (withYear) add(year)
            add(gapOf(if (f.rtl) 2f else 8f))
            add(item)
            if (withOpen) { add(gapOf(if (f.rtl) 4f else 8f)); add(button) }
        }
        // The richest tile that fits the round screen at the user's text size. The date and the event come whole;
        // Open (the whole tile opens the app) and then the year give way to them.
        val next = g.items.firstOrNull()
        fun item(k: Float, wide: Float = 0.7f) = next?.let { chip(it, k, wide) } ?: line(f.t.nothingComingUp, 13 * k, grey)
        val sizes = listOf(26f, 24f, 22f, 20f, 18f)
        val wides = listOf(0.7f, 0.64f, 0.58f)
        val large = resources.configuration.fontScale
        val parts = sequence {
            // Larger text gets a little smaller, though never below the normal size, before something goes.
            for (open in listOf(true, false)) for (k in listOf(1f, 0.94f, 0.88f, 0.82f).filter { it == 1f || it * large >= 0.99f }) for (wide in if (open && k == 1f) wides.take(1) else wides) for (size in sizes)
                yield(tile(item(k, wide), date(size, k), withOpen = open))
            for (k in (50 downTo 40).map { it / 50f }) for (wide in wides) for (size in sizes) yield(tile(item(k, wide), date(size, k), withYear = false, withOpen = false))
            for (k in listOf(0.78f, 0.7f)) yield(tile(item(k), date(18f, k), withYear = false, withOpen = false))
        }.toList().let { l -> l.firstOrNull { fits(it, screen) } ?: l.last() }
        val col = LayoutElementBuilders.Column.Builder().setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        parts.forEach { col.addContent(it.element) }
        return LayoutElementBuilders.Box.Builder()
            .setWidth(expand()).setHeight(expand())
            .setModifiers(ModifiersBuilders.Modifiers.Builder().setClickable(open).build())
            .addContent(col.build())
            .build()
    }
}

private fun plain(s: String) = PlainComplicationText.Builder(s).build()

/** SHORT_TEXT: "27" alone, which the watch face then draws large; LONG_TEXT: "27 Azar 1405". Persian date only. */
class DateComplicationService : SuspendingComplicationDataSourceService() {
    override suspend fun onComplicationRequest(request: ComplicationRequest) = data(request.complicationType, Glance(this))
    override fun getPreviewData(type: ComplicationType) = data(type, Glance(this))

    private fun data(type: ComplicationType, g: Glance): ComplicationData? {
        val f = g.fmt
        val long = f.persianLong(g.day)
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(plain(f.num(g.ymd.day.toInt())), plain(long))
                .setTapAction(openApp(this)).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(plain(long), plain(long))
                .setTitle(plain(f.wday(g.day)))
                .setTapAction(openApp(this)).build()
            else -> null
        }
    }
}
