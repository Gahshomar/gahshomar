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
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import com.google.common.util.concurrent.ListenableFuture
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.ItemKind
import org.gahshomar.core.daysBetween
import org.gahshomar.core.ymdOf
import org.gahshomar.shared.Fmt
import org.gahshomar.shared.Store
import org.gahshomar.shared.comingUp
import org.gahshomar.shared.itemColor
import org.gahshomar.shared.today
import java.time.LocalDate
import java.time.ZoneId

/** What every glance needs: today's Persian date and what is coming, in the user's language. */
class Glance(context: Context, val day: String = today()) {
    private val store = Store.get(context)
    val fmt = Fmt(store.prefs.lang, store.prefs.names)
    val ymd = ymdOf(day, CalendarKind.PERSIAN)
    val items = store.book.comingUp(day, store.prefs.occasions)
    val nextOccasion = store.book.comingUp(day, true).firstOrNull { it.kind == ItemKind.OCCASION }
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
class TodayTileService : TileService() {
    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> =
        CallbackToFutureAdapter.getFuture { c ->
            c.set(
                TileBuilders.Tile.Builder()
                    .setResourcesVersion("1")
                    .setFreshnessIntervalMillis(millisToMidnight())
                    .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(layout(Glance(this))))
                    .build(),
            )
            "tile"
        }

    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> =
        CallbackToFutureAdapter.getFuture { c ->
            c.set(ResourceBuilders.Resources.Builder().setVersion("1").build())
            "res"
        }

    private fun text(s: String, size: Float, color: Int, bold: Boolean = false) =
        LayoutElementBuilders.Text.Builder()
            .setText(s)
            .setMaxLines(1)
            .setFontStyle(
                LayoutElementBuilders.FontStyle.Builder()
                    .setSize(sp(size))
                    .setColor(argb(color))
                    .setWeight(if (bold) LayoutElementBuilders.FONT_WEIGHT_BOLD else LayoutElementBuilders.FONT_WEIGHT_NORMAL)
                    .build(),
            )
            .build()

    private fun space(h: Float) = LayoutElementBuilders.Spacer.Builder().setHeight(dp(h)).build()

    private fun layout(g: Glance): LayoutElementBuilders.LayoutElement {
        val f = g.fmt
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
            .addContent(text(f.t.appName, 12f, 0xFFB0C6FF.toInt()))
            .addContent(space(2f))
            .addContent(text(f.wday(g.day) + " " + f.dm(g.day, CalendarKind.PERSIAN), 18f, 0xFFFFFFFF.toInt(), bold = true))
            .addContent(text(f.num(g.ymd.year), 14f, 0xFFC4C6D0.toInt()))
            .addContent(space(8f))
        val chips = g.items.take(2)
        if (chips.isEmpty()) col.addContent(text(f.t.nothingComingUp, 13f, 0xFFC4C6D0.toInt()))
        chips.forEach { i ->
            val row = LayoutElementBuilders.Row.Builder()
                .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
                .addContent(
                    LayoutElementBuilders.Box.Builder()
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
                        .build(),
                )
                .addContent(LayoutElementBuilders.Spacer.Builder().setWidth(dp(6f)).build())
                .addContent(text(g.title(i).take(18), 13f, 0xFFFFFFFF.toInt()))
                .addContent(LayoutElementBuilders.Spacer.Builder().setWidth(dp(6f)).build())
                .addContent(text(f.countdownShort(g.day, i.date), 13f, 0xFFC4C6D0.toInt()))
            col.addContent(
                LayoutElementBuilders.Box.Builder()
                    .setModifiers(
                        ModifiersBuilders.Modifiers.Builder()
                            .setPadding(ModifiersBuilders.Padding.Builder().setStart(dp(10f)).setEnd(dp(10f)).setTop(dp(5f)).setBottom(dp(5f)).build())
                            .setBackground(
                                ModifiersBuilders.Background.Builder()
                                    .setColor(argb(0xFF2B2D35.toInt()))
                                    .setCorner(ModifiersBuilders.Corner.Builder().setRadius(dp(14f)).build())
                                    .build(),
                            )
                            .build(),
                    )
                    .addContent(row.build())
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
                        .setPadding(ModifiersBuilders.Padding.Builder().setStart(dp(18f)).setEnd(dp(18f)).setTop(dp(6f)).setBottom(dp(6f)).build())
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

/** LONG_TEXT: the next event or occasion with its countdown; SHORT_TEXT: the countdown alone. */
class NextEventComplicationService : SuspendingComplicationDataSourceService() {
    override suspend fun onComplicationRequest(request: ComplicationRequest) = data(request.complicationType, Glance(this))
    override fun getPreviewData(type: ComplicationType) = data(type, Glance(this))

    private fun data(type: ComplicationType, g: Glance): ComplicationData? {
        val f = g.fmt
        val i = g.items.firstOrNull()
        val title = i?.let { g.title(it) } ?: f.t.nothingComingUp
        val count = i?.let { f.countdownShort(g.day, it.date) } ?: "–"
        return when (type) {
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(plain(title), plain("$title, $count"))
                .setTitle(plain(count)).setTapAction(openApp(this)).build()
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(plain(count), plain("$title, $count"))
                .setTitle(plain(title.take(7))).setTapAction(openApp(this)).build()
            else -> null
        }
    }
}

/** RANGED_VALUE: days to the next cultural occasion; the ring fills as it comes closer. */
class OccasionComplicationService : SuspendingComplicationDataSourceService() {
    override suspend fun onComplicationRequest(request: ComplicationRequest) = data(request.complicationType, Glance(this))
    override fun getPreviewData(type: ComplicationType) = data(type, Glance(this))

    private fun data(type: ComplicationType, g: Glance): ComplicationData? {
        val f = g.fmt
        val o = g.nextOccasion ?: return null
        val n = daysBetween(g.day, o.date)
        val name = g.title(o)
        val desc = plain("$name, ${f.countdown(g.day, o.date, true)}")
        return when (type) {
            ComplicationType.RANGED_VALUE -> RangedValueComplicationData.Builder((365 - n).coerceAtLeast(0).toFloat(), 0f, 365f, desc)
                .setText(plain(f.num(n))).setTitle(plain(name.take(7))).setTapAction(openApp(this)).build()
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(plain(f.num(n)), desc)
                .setTitle(plain(name.take(7))).setTapAction(openApp(this)).build()
            else -> null
        }
    }
}
