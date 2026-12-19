package org.gahshomar.shared

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.ymdOf

/**
 * A calendar page with a day number on it, `size` pixels square, drawn in `color` on
 * transparent: the system tints it where it is used as a mask (Quick Settings).
 */
fun dateGlyph(size: Int, number: String, color: Int = Color.WHITE): Bitmap {
    val b = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val c = Canvas(b)
    val s = size.toFloat()
    val stroke = s * 0.08f
    val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
    // Page: outline, a filled band at the top and two rings.
    val page = RectF(s * 0.08f + stroke / 2, s * 0.16f + stroke / 2, s * 0.92f - stroke / 2, s * 0.94f - stroke / 2)
    p.style = Paint.Style.STROKE
    p.strokeWidth = stroke
    c.drawRoundRect(page, s * 0.1f, s * 0.1f, p)
    p.style = Paint.Style.FILL
    c.drawRect(page.left, page.top, page.right, s * 0.32f, p)
    c.drawRoundRect(RectF(s * 0.26f, s * 0.06f, s * 0.34f, s * 0.24f), s * 0.04f, s * 0.04f, p)
    c.drawRoundRect(RectF(s * 0.66f, s * 0.06f, s * 0.74f, s * 0.24f), s * 0.04f, s * 0.04f, p)
    // The number, as large as the page body allows.
    p.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    p.textAlign = Paint.Align.CENTER
    val bodyTop = s * 0.32f
    val bodyH = page.bottom - bodyTop
    val maxW = (page.width() - stroke * 2) * 0.9f
    p.textSize = bodyH * 0.78f
    val w = p.measureText(number)
    if (w > maxW) p.textSize *= maxW / w
    val fm = p.fontMetrics
    c.drawText(number, page.centerX(), bodyTop + bodyH / 2 - (fm.ascent + fm.descent) / 2, p)
    return b
}

/** Today's Persian day of the month, in the user's digits ("۲۸" or "28"). */
fun persianDayNumber(fmt: Fmt, day: String = today()): String = fmt.num(ymdOf(day, CalendarKind.PERSIAN).day.toInt())
