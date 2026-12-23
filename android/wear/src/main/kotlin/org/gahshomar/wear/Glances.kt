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
private const val SHORT_NAME_DP = 92f
private const val LONG_NAME_DP = 134f
private val ACCENT = 0xFFB0C6FF.toInt()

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

    /** Whether a name fits one line of the tile beside its countdown, also low on a small round screen. */
    private fun short(name: String): Boolean {
        val m = resources.displayMetrics
        val paint = android.text.TextPaint().apply { textSize = android.util.TypedValue.applyDimension(android.util.TypedValue.COMPLEX_UNIT_SP, 13f, m) }
        return paint.measureText(name) <= SHORT_NAME_DP * m.density
    }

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
        val col = LayoutElementBuilders.Column.Builder()
            .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
            .addContent(
                row(
                    f,
                    LayoutElementBuilders.Image.Builder()
                        .setResourceId(ICON_ID)
                        .setWidth(dp(20f)).setHeight(dp(20f))
                        .build(),
                    gap(4f),
                    text(f.t.appName, 12f, ACCENT),
                ),
            )
            .addContent(space(2f))
            .addContent(text(f.wday(g.day) + " " + f.dm(g.day, CalendarKind.PERSIAN), 18f, 0xFFFFFFFF.toInt(), bold = true))
            .addContent(text(f.num(g.ymd.year), 14f, 0xFFC4C6D0.toInt()))
            .addContent(space(if (f.rtl) 1f else 8f))
        // Two short names, or one long name on its own lines with the countdown under it.
        val chips = g.items.take(2).let { l -> if (l.any { !short(g.title(it)) }) l.take(1) else l }
        if (chips.isEmpty()) col.addContent(text(f.t.nothingComingUp, 13f, 0xFFC4C6D0.toInt()))
        chips.forEach { i ->
            val name = g.title(i)
            val left = text(f.countdownShort(g.day, i.date), 13f, 0xFFC4C6D0.toInt())
            val dot = LayoutElementBuilders.Box.Builder()
                .setWidth(dp(6f)).setHeight(dp(6f))
                .setModifiers(
                    ModifiersBuilders.Modifiers.Builder()
                        .setBackground(
                            ModifiersBuilders.Background.Builder()
                                .setColor(argb(itemColor(i.kind).toInt()))
                                .setCorner(ModifiersBuilders.Corner.Builder().setRadius(dp(3f)).build())
                                .build(),
                        )
                        .build(),
                )
                .build()
            val row = if (short(name)) {
                row(f, dot, gap(), text(name, 13f, 0xFFFFFFFF.toInt()), gap(), left)
            } else {
                row(
                    f, dot, gap(),
                    LayoutElementBuilders.Column.Builder().setWidth(dp(LONG_NAME_DP))
                        .addContent(text(name, 13f, 0xFFFFFFFF.toInt(), lines = 3))
                        .addContent(left)
                        .build(),
                )
            }
            col.addContent(
                LayoutElementBuilders.Box.Builder()
                    .setModifiers(
                        ModifiersBuilders.Modifiers.Builder()
                            .setPadding(ModifiersBuilders.Padding.Builder().setStart(dp(10f)).setEnd(dp(10f)).setTop(dp(pad)).setBottom(dp(pad)).build())
                            .setBackground(
                                ModifiersBuilders.Background.Builder()
                                    .setColor(argb(0xFF2B2D35.toInt()))
                                    .setCorner(ModifiersBuilders.Corner.Builder().setRadius(dp(14f)).build())
                                    .build(),
                            )
                            .build(),
                    )
                    .addContent(row)
                    .build(),
            )
            col.addContent(space(4f))
        }
        col.addContent(space(4f))
        col.addContent(
            LayoutElementBuilders.Box.Builder()
                .setModifiers(
                    ModifiersBuilders.Modifiers.Builder()
                        .setClickable(open)
                        .setPadding(ModifiersBuilders.Padding.Builder().setStart(dp(18f)).setEnd(dp(18f)).setTop(dp(pad + 1f)).setBottom(dp(pad + 1f)).build())
                        .setBackground(
                            ModifiersBuilders.Background.Builder()
                                .setColor(argb(0xFFB0C6FF.toInt()))
                                .setCorner(ModifiersBuilders.Corner.Builder().setRadius(dp(16f)).build())
                                .build(),
                        )
                        .build(),
                )
                .addContent(text(f.t.open, 14f, 0xFF002D6E.toInt(), bold = true))
                .build(),
        )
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
