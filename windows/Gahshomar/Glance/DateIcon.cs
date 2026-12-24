using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using Gahshomar.Kit;

namespace Gahshomar.Glance;

/// <summary>Draws the icon-sized surfaces' picture: a calendar page with today's Persian day of the
/// month, and the month's name on the page's top strip when there is room (32 px and larger).
/// Never a plain calendar glyph. Drawn again at midnight, after sleep and on a theme change.</summary>
public static class DateIcon
{
    /// <param name="light">True for a light taskbar (dark strokes).</param>
    public static Bitmap Draw(DayGlyph g, int size, bool light, bool withMonth) =>
        Draw(g, size, light ? Color.FromArgb(255, 26, 26, 26) : Color.White, withMonth, light ? Color.White : Color.FromArgb(255, 26, 26, 26));

    /// <param name="onStrip">The month's name, on the strip of the colour <paramref name="fg"/>.</param>
    public static Bitmap Draw(DayGlyph g, int size, Color fg, bool withMonth, Color onStrip = default)
    {
        var bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using var gr = Graphics.FromImage(bmp);
        gr.SmoothingMode = SmoothingMode.AntiAlias;
        gr.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        gr.Clear(Color.Transparent);
        var stroke = Math.Max(1f, size / 16f);
        var inset = stroke / 2 + size * 0.04f;
        var rect = new RectangleF(inset, inset + size * 0.02f, size - 2 * inset, size - 2 * inset - size * 0.02f);
        var radius = size * 0.16f;
        using var path = Rounded(rect, radius);
        using var pen = new Pen(fg, stroke);
        var month = withMonth && size >= 32;
        // At notification-area size (16-20 px) the page's top strip would leave the day too small
        // to read: the day gets the whole page.
        var small = size < 24;
        var strip = month ? rect.Height * 0.34f : small ? 0 : rect.Height * 0.18f;
        // the page's top strip
        if (strip > 0)
        using (var top = Rounded(new RectangleF(rect.X, rect.Y, rect.Width, strip + radius), radius))
        using (var clip = new Region(new RectangleF(rect.X - 1, rect.Y - 1, rect.Width + 2, strip + 1)))
        using (var brush = new SolidBrush(fg))
        {
            gr.SetClip(clip, CombineMode.Replace);
            gr.FillPath(brush, top);
            gr.ResetClip();
        }
        gr.DrawPath(pen, path);
        using var sf = Centered();
        if (month)
        {
            using var mf = Fit(gr, g.Month, rect.Width * 0.9f, strip * 0.78f, FontStyle.Bold);
            using var mb = new SolidBrush(onStrip);
            gr.DrawString(g.Month, mf, mb, new RectangleF(rect.X, rect.Y, rect.Width, strip), sf);
        }
        var body = new RectangleF(rect.X, rect.Y + strip, rect.Width, rect.Height - strip);
        FillDay(gr, g.Day, body, body.Width * (small ? 0.72f : 0.7f), body.Height * (small ? 0.68f : 0.64f), fg);
        return bmp;
    }

    /// <summary>Centred text measured the way Fit measures it (typographic, no padding): with the
    /// default format a fitted "27" lost a digit to trimming at 16 px.</summary>
    static StringFormat Centered()
    {
        var sf = (StringFormat)StringFormat.GenericTypographic.Clone();
        sf.Alignment = StringAlignment.Center;
        sf.LineAlignment = StringAlignment.Center;
        // Without LineLimit: a line taller than its box is still drawn (it hid the whole day).
        sf.FormatFlags = (sf.FormatFlags & ~StringFormatFlags.LineLimit) | StringFormatFlags.NoWrap | StringFormatFlags.NoClip;
        sf.Trimming = StringTrimming.None;
        return sf;
    }

    /// <summary>The taskbar button's overlay: today's Persian day in white on a dark rounded
    /// square, which reads on top of the app's icon in light and dark taskbars alike.</summary>
    public static Bitmap Badge(DayGlyph g, int size)
    {
        var bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using var gr = Graphics.FromImage(bmp);
        gr.SmoothingMode = SmoothingMode.AntiAlias;
        gr.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        gr.Clear(Color.Transparent);
        using (var path = Rounded(new RectangleF(0.5f, 0.5f, size - 1, size - 1), size * 0.28f))
        using (var fill = new SolidBrush(Color.FromArgb(255, 32, 32, 32)))
        using (var edge = new Pen(Color.FromArgb(255, 250, 250, 250), Math.Max(1f, size / 16f)))
        {
            gr.FillPath(fill, path);
            gr.DrawPath(edge, path);
        }
        FillDay(gr, g.Day, new RectangleF(0, 0, size, size), size * 0.7f, size * 0.62f, Color.White);
        return bmp;
    }

    /// <summary>The day's digits as large as the box allows, in the middle of it. Drawn from their
    /// outlines: at 16 px a font's hinting moves the strokes of ۲ until it reads as a Y.</summary>
    static void FillDay(Graphics gr, string day, RectangleF body, float width, float height, Color color)
    {
        using var path = new GraphicsPath();
        using (var family = new FontFamily(DigitFont(day)))
            path.AddString(day, family, (int)FontStyle.Bold, 100, PointF.Empty, StringFormat.GenericTypographic);
        var b = path.GetBounds();
        var k = Math.Min(width / b.Width, height / b.Height);
        using var m = new Matrix();
        m.Translate(body.X + body.Width / 2, body.Y + body.Height / 2);
        m.Scale(k, k);
        m.Translate(-(b.X + b.Width / 2), -(b.Y + b.Height / 2));
        path.Transform(m);
        using var brush = new SolidBrush(color);
        gr.FillPath(brush, path);
    }

    /// <summary>Persian digits keep their shape at icon sizes in Tahoma.</summary>
    static string DigitFont(string s) => s.Any(c => c is >= '\u06F0' and <= '\u06F9') ? "Tahoma" : "Segoe UI";

    static Font Fit(Graphics gr, string s, float w, float h, FontStyle style)
    {
        const string family = "Segoe UI";
        var px = h;
        while (px > 4)
        {
            var f = new Font(family, px, style, GraphicsUnit.Pixel);
            var m = gr.MeasureString(s, f, PointF.Empty, StringFormat.GenericTypographic);
            if (m.Width <= w && m.Height <= h * 1.25f) return f;
            f.Dispose();
            px -= 0.5f;
        }
        return new Font(family, 4, style, GraphicsUnit.Pixel);
    }

    static GraphicsPath Rounded(RectangleF r, float rad)
    {
        var p = new GraphicsPath();
        var d = rad * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    public static Icon ToIcon(Bitmap b) => Icon.FromHandle(b.GetHicon());

    public static void SavePng(Bitmap b, string path)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        b.Save(path, ImageFormat.Png);
    }

    /// <summary>Whether the taskbar is light (Settings, Personalization, Colors, "Choose your mode").</summary>
    public static bool TaskbarIsLight()
    {
        using var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
        return k?.GetValue("SystemUsesLightTheme") is int v && v == 1;
    }

    /// <summary>The notification area's icon size in pixels for the main display.</summary>
    public static int TraySize()
    {
        var dpi = GetDpiForSystem();
        return Math.Max(16, (int)Math.Round(16 * dpi / 96.0));
    }

    [DllImport("user32.dll")] static extern uint GetDpiForSystem();
}
