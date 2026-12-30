package org.gahshomar.shared

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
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

/**
 * [text] alone, as large as [width] by [height] pixels allow, cut to its ink and white, for the
 * system to tint. Widgets of icon size draw their date so: a font's own line height is about
 * twice the height of Persian digits, and there is no room to give away. [like] is the text that
 * sets the height, so that a "1" is not drawn larger than a "28".
 */
fun textGlyph(text: String, width: Int, height: Int, bold: Boolean, like: String = text): Bitmap {
    val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        typeface = Typeface.create(Typeface.DEFAULT, if (bold) Typeface.BOLD else Typeface.NORMAL)
        textSize = 100f
    }
    val ink = Rect()
    val line = Rect()
    fun box() {
        p.getTextBounds(text, 0, text.length, ink)
        p.getTextBounds(like, 0, like.length, line)
        line.top = minOf(line.top, ink.top)
        line.bottom = maxOf(line.bottom, ink.bottom)
    }
    box()
    p.textSize = 100f * minOf((width - 4f) / ink.width(), (height - 4f) / line.height())
    box()
    // The bounds are whole pixels, so they can come out larger than asked: smaller until it fits, with a clear pixel or two all round.
    while (p.textSize > 1 && (ink.width() + 4 > width || line.height() + 4 > height)) {
        p.textSize *= 0.98f
        box()
    }
    val b = Bitmap.createBitmap(ink.width() + 4, line.height() + 4, Bitmap.Config.ARGB_8888)
    Canvas(b).drawText(text, 2f - ink.left, 2f - line.top, p)
    return b
}

/** A day number alone, as large as two digits fit a clear square of [size] pixels, white for the system to tint. */
fun dayGlyph(size: Int, number: String): Bitmap {
    val usual = if (number.any { it in '۰'..'۹' }) "۲۸" else "28"
    val ink = textGlyph(number, size, textGlyph(usual, size, size, true).height, true, usual)
    return Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also {
        Canvas(it).drawBitmap(ink, (size - ink.width) / 2f, (size - ink.height) / 2f, null)
    }
}

/** Today's Persian day of the month, in the user's digits ("۲۸" or "28"). */
fun persianDayNumber(fmt: Fmt, day: String = today()): String = fmt.num(ymdOf(day, CalendarKind.PERSIAN).day.toInt())
