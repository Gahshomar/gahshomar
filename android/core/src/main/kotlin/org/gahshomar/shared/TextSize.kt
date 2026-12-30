package org.gahshomar.shared

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.util.TypedValue
import kotlin.math.ceil

/** The size a text takes on screen, in dp, at the user's text size; [broken] when a line ends inside a word. */
data class TextBox(val width: Float, val height: Float, val lines: Int, val broken: Boolean = false)

/** Whether a line of [layout] ends inside a word, as when the word is wider than the line. */
fun breaksWord(layout: Layout): Boolean =
    (0 until layout.lineCount - 1).map { layout.getLineEnd(it) }.any { layout.text[it - 1].isLetterOrDigit() && layout.text[it].isLetterOrDigit() }

/**
 * Measures [text] wrapped at [maxWidth] dp. Widgets and the watch tile can't measure their own
 * text, so they ask here before choosing a layout that shows it whole.
 */
fun measure(context: Context, text: String, sp: Float, maxWidth: Float = 2000f, bold: Boolean = false): TextBox {
    val m = context.resources.displayMetrics
    val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
        textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, m)
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }
    val b = StaticLayout.Builder.obtain(text, 0, text.length, paint, (maxWidth * m.density).toInt().coerceAtLeast(1))
    if (android.os.Build.VERSION.SDK_INT >= 28) b.setUseLineSpacingFromFallbacks(true)
    val l = b.build()
    val w = (0 until l.lineCount).maxOf { l.getLineWidth(it) }
    return TextBox(ceil(w / m.density), ceil(l.height / m.density), l.lineCount, breaksWord(l))
}

/** The system's font in [weight], or the nearest there is. */
fun weighted(weight: Int): Typeface =
    if (android.os.Build.VERSION.SDK_INT >= 28) Typeface.create(Typeface.DEFAULT, weight, false)
    else Typeface.create(Typeface.DEFAULT, if (weight >= 600) Typeface.BOLD else Typeface.NORMAL)

/** Clear room (dp) at both ends of a drawn text: letters may reach past their own width. */
const val INK = 2f

/** Persian letters and numbers are drawn smaller than Latin ones of the same size: this much larger, they are as easy to read. */
const val PERSIAN = 1.12f

/** Lays out a white text of [dp] high letters in lines of [line] dp, wrapped at [width] dp, for [drawText]; Persian [persian] times as large; after [lines] lines it ends in "…". */
fun layoutText(context: Context, text: String, dp: Float, line: Float, weight: Int, width: Float, rtl: Boolean, persian: Float = PERSIAN, lines: Int = Int.MAX_VALUE): StaticLayout {
    val density = context.resources.displayMetrics.density
    val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply { textSize = dp * density * if (rtl) persian else 1f; color = Color.WHITE; typeface = weighted(weight) }
    val own = paint.fontMetricsInt.run { descent - ascent }
    return StaticLayout.Builder.obtain(text, 0, text.length, paint, (width * density).toInt().coerceAtLeast(1))
        .setMaxLines(lines).setEllipsize(android.text.TextUtils.TruncateAt.END.takeIf { lines < Int.MAX_VALUE })
        .setLineSpacing(line * density - own, 1f).setIncludePad(false)
        .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR).build()
}

/** The pixels [layout] needs, with [ink] clear ones at both ends. */
fun textWidth(layout: Layout, ink: Float) = (0 until layout.lineCount).maxOf { ceil(layout.getLineWidth(it)) }.coerceAtMost(layout.width.toFloat()) + 2 * ink

/**
 * Draws [layout] from [top] on, its first line in the middle of [line] pixels (Persian a
 * little higher: most of its letters reach below the line). A TextView gives
 * Persian lines up to twice the height of Latin ones, how much depends on the phone: widgets with
 * no room for that draw their text.
 */
fun drawText(canvas: Canvas, layout: Layout, top: Float, line: Float, ink: Float, rtl: Boolean) {
    val latin = layout.paint.fontMetrics
    canvas.save()
    canvas.translate(if (rtl) canvas.width - ink - layout.width else ink, top + (line - latin.ascent - latin.descent) / 2 - (if (rtl) line * 0.06f else 0f) - layout.getLineBaseline(0))
    layout.draw(canvas)
    canvas.restore()
}
