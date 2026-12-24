package org.gahshomar.shared

import android.content.Context
import android.graphics.Typeface
import android.text.StaticLayout
import android.text.TextPaint
import android.util.TypedValue
import kotlin.math.ceil

/** The size a text takes on screen, in dp, at the user's text size. */
data class TextBox(val width: Float, val height: Float, val lines: Int)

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
    return TextBox(ceil(w / m.density), ceil(l.height / m.density), l.lineCount)
}
