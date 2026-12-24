package org.gahshomar.wear

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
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
import org.gahshomar.shared.dateGlyph
import org.gahshomar.shared.persianDayNumber
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.measure
import org.gahshomar.shared.today
import java.io.ByteArrayOutputStream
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

private fun millisToMidnight(): Long {
    val zone = ZoneId.systemDefault()
    val next = LocalDate.now(zone).plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
    return next - System.currentTimeMillis() + 5_000
}

/** The tile: app name, "Friday 27 Azar", the year, the next two items and Open. Persian date only. */
private const val ICON_ID = "today_icon"
private const val ICON_PX = 48
private val ACCENT = 0xFFB0C6FF.toInt()
private val CHIP = 0xFF2B2D35.toInt()

class TodayTileService : TileService() {
    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> =
        CallbackToFutureAdapter.getFuture { c ->
            c.set(
                TileBuilders.Tile.Builder()
                    .setResourcesVersion(resVersion(Glance(this)))
                    .setFreshnessIntervalMillis(millisToMidnight())
                    .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(layout(Glance(this))))
                    .build(),
            )
            "tile"
        }

    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> =
        CallbackToFutureAdapter.getFuture { c ->
            // Draw the day the tile layout asked for, so text and icon agree across midnight.
            val asked = requestParams.version.split('|').takeIf { it.size == 2 && it[0].startsWith("day-") }?.get(0)?.removePrefix("day-")
            val g = Glance(this, asked ?: today())
            val png = ByteArrayOutputStream().also {
                dateGlyph(ICON_PX, persianDayNumber(g.fmt, g.day), ACCENT).compress(Bitmap.CompressFormat.PNG, 100, it)
            }.toByteArray()
            c.set(
                ResourceBuilders.Resources.Builder()
                    .setVersion(resVersion(g))
                    .addIdToImageMapping(
                        ICON_ID,
                        ResourceBuilders.ImageResource.Builder()
                            .setInlineResource(
                                ResourceBuilders.InlineImageResource.Builder()
                                    .setData(png)
                                    .setWidthPx(ICON_PX).setHeightPx(ICON_PX)
                                    .setFormat(ResourceBuilders.IMAGE_FORMAT_UNDEFINED)
                                    .build(),
                            )
                            .build(),
                    )
                    .build(),
            )
            "res"
        }

    private fun text(s: String, size: Float, color: Int, bold: Boolean = false, lines: Int = 1) =
        LayoutElementBuilders.Text.Builder()
            .setText(s)
            .setMaxLines(lines)
            .setFontStyle(
                LayoutElementBuilders.FontStyle.Builder()
                    .setSize(sp(size))
                    .setColor(argb(color))
                    .setWeight(if (bold) LayoutElementBuilders.FONT_WEIGHT_BOLD else LayoutElementBuilders.FONT_WEIGHT_NORMAL)
                    .build(),
            )
            .build()

    /** The day icon changes with the day and the digits, so both name its resources version. */
    private fun resVersion(g: Glance) = "day-" + g.day + "|" + persianDayNumber(g.fmt, g.day)

    private fun gap(w: Float = 6f) = LayoutElementBuilders.Spacer.Builder().setWidth(dp(w)).build()

    /** A row in the app's reading direction; the system lays rows out in the watch's. */
    private fun row(f: Fmt, vararg parts: LayoutElementBuilders.LayoutElement): LayoutElementBuilders.Row {
        val watchRtl = resources.configuration.layoutDirection == android.view.View.LAYOUT_DIRECTION_RTL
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

        val header = line(f.t.appName, 12f, ACCENT).let { name ->
            val icon = LayoutElementBuilders.Image.Builder().setResourceId(ICON_ID).setWidth(dp(20f)).setHeight(dp(20f)).build()
            Part(row(f, icon, gap(4f), name.element), name.width + 24, maxOf(20f, name.height))
        }
        /** The date on one line, or a long one ("Wednesday 30 Ordibehesht") with the weekday above it. */
        fun date(split: Boolean, k: Float = 1f) =
            if (split) listOf(line(f.wday(g.day), 14 * k, white), line(f.dm(g.day, CalendarKind.PERSIAN), 18 * k, white, bold = true))
            else listOf(line(f.wday(g.day) + " " + f.dm(g.day, CalendarKind.PERSIAN), 18 * k, white, bold = true))
        val year = line(f.num(g.ymd.year), 14f, grey)
        val button = line(f.t.open, 14f, 0xFF002D6E.toInt(), bold = true).let {
            Part(boxed(it.element, 18f, pad + 1, 16f, 0xFFB0C6FF.toInt(), open), it.width + 36, it.height + 2 * pad + 2)
        }

        fun dot(i: org.gahshomar.core.Item) = boxed(LayoutElementBuilders.Spacer.Builder().setWidth(dp(6f)).setHeight(dp(6f)).build(), 0f, 0f, 3f, itemColor(i.kind).toInt())
        /** An item on one line, its countdown beside the name. */
        fun oneLine(i: org.gahshomar.core.Item): Part {
            val name = line(g.title(i), 13f, white)
            val left = line(f.countdownShort(g.day, i.date), 13f, grey)
            return Part(boxed(row(f, dot(i), gap(), name.element, gap(), left.element), 10f, pad, 14f, CHIP), name.width + left.width + 38, name.height + 2 * pad)
        }
        /** A long name on its own lines, the countdown under it. */
        fun wrapped(i: org.gahshomar.core.Item, k: Float = 1f): Part {
            val w = screen * 0.7f
            // Measured a little narrower: the watch's own font may be a touch wider.
            val name = measure(this, g.title(i), 13 * k, w - 4)
            val left = line(f.countdownShort(g.day, i.date), 13 * k, grey)
            val both = LayoutElementBuilders.Column.Builder().setWidth(dp(w))
                .addContent(text(g.title(i), 13 * k, white, lines = name.lines)).addContent(left.element).build()
            return Part(boxed(row(f, dot(i), gap(), both), 10f, pad, 14f, CHIP), w + 32, name.height + left.height + 2 * pad)
        }

        fun tile(items: List<Part>, dateParts: List<Part>, head: Boolean = true, withYear: Boolean = true, withOpen: Boolean = true): List<Part> = buildList {
            if (head) { add(header); add(gapOf(2f)) }
            addAll(dateParts)
            if (withYear) add(year)
            add(gapOf(if (f.rtl) 1f else 8f))
            items.forEach { add(it); add(gapOf(4f)) }
            if (withOpen) { add(gapOf(4f)); add(button) }
        }
        // The richest tile that fits the round screen at the user's text size. Whole names come first; the
        // app's name, the year and Open (the whole tile opens the app) give way to them.
        val sets = if (g.items.isEmpty()) listOf(listOf(line(f.t.nothingComingUp, 13f, grey)))
        else listOfNotNull(g.items.take(2).takeIf { it.size == 2 }?.map(::oneLine), listOf(oneLine(g.items[0])), listOf(wrapped(g.items[0])))
        val dates = listOf(date(split = false), date(split = true))
        val parts = sets.flatMap { s -> dates.flatMap { listOf(tile(s, it), tile(s, it, head = false), tile(s, it, head = false, withYear = false)) } }.firstOrNull { fits(it, screen) }
            // The largest text on the smallest watch: the date and the name alone, a little smaller if they must be.
            ?: (listOf(1f to sets) + listOf(0.92f, 0.85f, 0.78f, 0.7f).map { k -> k to listOfNotNull(g.items.firstOrNull()?.let { listOf(wrapped(it, k)) } ?: sets[0]) })
                .flatMap { (k, l) -> listOf(true, false).flatMap { o -> l.flatMap { s -> listOf(false, true).map { tile(s, date(it, k), head = false, withYear = false, withOpen = o) } } } }
                .let { l -> l.firstOrNull { fits(it, screen) } ?: l.last() }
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

/** SHORT_TEXT: "27" over "Azar"; LONG_TEXT: "27 Azar 1405". Persian date only. */
class DateComplicationService : SuspendingComplicationDataSourceService() {
    override suspend fun onComplicationRequest(request: ComplicationRequest) = data(request.complicationType, Glance(this))
    override fun getPreviewData(type: ComplicationType) = data(type, Glance(this))

    private fun data(type: ComplicationType, g: Glance): ComplicationData? {
        val f = g.fmt
        val long = f.persianLong(g.day)
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(plain(f.num(g.ymd.day.toInt())), plain(long))
                .setTitle(plain(f.monthName(CalendarKind.PERSIAN, g.ymd.month.toInt())))
                .setTapAction(openApp(this)).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(plain(long), plain(long))
                .setTitle(plain(f.wday(g.day)))
                .setTapAction(openApp(this)).build()
            else -> null
        }
    }
}
