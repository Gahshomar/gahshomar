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
    public static Bitmap Draw(DayGlyph g, int size, bool light, bool withMonth)
    {
        var bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using var gr = Graphics.FromImage(bmp);
        gr.SmoothingMode = SmoothingMode.AntiAlias;
        gr.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        gr.Clear(Color.Transparent);
        var fg = light ? Color.FromArgb(255, 26, 26, 26) : Color.White;
        var stroke = Math.Max(1f, size / 16f);
        var inset = stroke / 2 + size * 0.04f;
        var rect = new RectangleF(inset, inset + size * 0.02f, size - 2 * inset, size - 2 * inset - size * 0.02f);
        var radius = size * 0.16f;
        using var path = Rounded(rect, radius);
        using var pen = new Pen(fg, stroke);
        var month = withMonth && size >= 32;
        var strip = month ? rect.Height * 0.34f : rect.Height * 0.18f;
        // the page's top strip
        using (var top = Rounded(new RectangleF(rect.X, rect.Y, rect.Width, strip + radius), radius))
        using (var clip = new Region(new RectangleF(rect.X - 1, rect.Y - 1, rect.Width + 2, strip + 1)))
        using (var brush = new SolidBrush(fg))
        {
            gr.SetClip(clip, CombineMode.Replace);
            gr.FillPath(brush, top);
            gr.ResetClip();
        }
        gr.DrawPath(pen, path);
        var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center, FormatFlags = StringFormatFlags.NoWrap };
        if (month)
        {
            using var mf = Fit(gr, g.Month, rect.Width * 0.9f, strip * 0.78f, FontStyle.Bold);
            using var mb = new SolidBrush(light ? Color.White : Color.FromArgb(255, 26, 26, 26));
            gr.DrawString(g.Month, mf, mb, new RectangleF(rect.X, rect.Y, rect.Width, strip), sf);
        }
        var body = new RectangleF(rect.X, rect.Y + strip, rect.Width, rect.Height - strip);
        using var df = Fit(gr, g.Day, body.Width * 0.92f, body.Height * 0.92f, FontStyle.Bold);
        using var db = new SolidBrush(fg);
        gr.DrawString(g.Day, df, db, new RectangleF(body.X, body.Y + size * 0.02f, body.Width, body.Height), sf);
        return bmp;
    }

    static Font Fit(Graphics gr, string s, float w, float h, FontStyle style)
    {
        var px = h;
        while (px > 4)
        {
            var f = new Font("Segoe UI", px, style, GraphicsUnit.Pixel);
            var m = gr.MeasureString(s, f, PointF.Empty, StringFormat.GenericTypographic);
            if (m.Width <= w && m.Height <= h * 1.25f) return f;
            f.Dispose();
            px -= 0.5f;
        }
        return new Font("Segoe UI", 4, style, GraphicsUnit.Pixel);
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
