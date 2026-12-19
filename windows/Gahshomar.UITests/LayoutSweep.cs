using System.Drawing;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Definitions;

namespace Gahshomar.UITests;

/// <summary>Width and text-size sweep: the window from phone-narrow to wide desktop, Persian and
/// English, normal and large text. Fails when two controls overlap, a control is cut off by the
/// window, or a pinned row is missing either calendar. Pictures go to screenshots/sweep.</summary>
public class LayoutSweep
{
    public static TheoryData<int, string, double> Cases()
    {
        var d = new TheoryData<int, string, double>();
        foreach (var w in new[] { 360, 480, 600, 720, 839, 840, 1024, 1280, 1499, 1500, 1920 })
            foreach (var lang in new[] { "fa", "en" })
                foreach (var scale in new[] { 1.0, 1.3 })
                    d.Add(w, lang, scale);
        return d;
    }

    static readonly ControlType[] Leaves =
    [
        ControlType.Text, ControlType.Button, ControlType.ComboBox, ControlType.Hyperlink, ControlType.Edit,
        ControlType.CheckBox, ControlType.RadioButton, ControlType.SplitButton,
    ];

    [Theory, MemberData(nameof(Cases))]
    public void NoOverlapOrClipping(int width, string lang, double scale)
    {
        var height = width < 840 ? 860 : 820;
        using var app = new App(lang, width: width, height: height, pins: ScreenTests.Pins, textScale: scale);
        var name = $"sweep/{width}-{lang}-{scale:0.0}";
        Directory.CreateDirectory(Path.Combine(App.Shots, "sweep"));
        var problems = Check(app);
        foreach (var d in ScreenTests.Pins.Split(','))
        {
            var row = app.TryFind("pin-" + d);
            if (row is null) continue;
            // Narrow windows: the table is further down the page.
            if (row.IsOffscreen && row.Patterns.ScrollItem.IsSupported) { row.Patterns.ScrollItem.Pattern.ScrollIntoView(); App.Settle(); }
            var text = string.Join(" ", row.FindAllDescendants().Select(e => e.N()));
            // Both calendars' years: the Gregorian one and the Persian one (621 or 622 less).
            var g = int.Parse(d[..4]);
            string Y(int y) => lang == "fa" ? string.Concat(y.ToString().Select(c => (char)('۰' + (c - '0')))) : y.ToString();
            if (!text.Contains(Y(g)) || !(text.Contains(Y(g - 621)) || text.Contains(Y(g - 622))))
                problems.Add($"pinned row {d} misses a calendar: {text}");
        }
        app.Shot(name);
        if (problems.Count > 0)
            File.AppendAllLines(Path.Combine(App.Shots, "sweep", "problems.txt"), problems.Select(p => $"{name}: {p}"));
        Assert.Empty(problems);
    }

    /// <summary>Overlapping and clipped controls among the visible leaves of the window.</summary>
    public static List<string> Check(App app)
    {
        var win = app.Window.BoundingRectangle;
        var leaves = new List<(AutomationElement E, Rectangle R, string Label)>();
        Collect(app.Window, leaves, depth: 0);
        var problems = new List<string>();
        foreach (var (e, r, label) in leaves)
        {
            if (r.Left < win.Left - 1 || r.Right > win.Right + 1)
                problems.Add($"{label} {r} is cut off by the window {win}");
        }
        for (var i = 0; i < leaves.Count; i++)
            for (var j = i + 1; j < leaves.Count; j++)
            {
                var a = leaves[i];
                var b = leaves[j];
                var x = Rectangle.Intersect(a.R, b.R);
                if (x.Width <= 3 || x.Height <= 3) continue;
                // A text inside its own button (when the button exposes it) is not an overlap.
                if (a.R.Contains(b.R) || b.R.Contains(a.R)) continue;
                problems.Add($"{a.Label} {a.R} overlaps {b.Label} {b.R}");
            }
        return problems;
    }

    static void Collect(AutomationElement e, List<(AutomationElement, Rectangle, string)> into, int depth)
    {
        if (depth > 40) return;
        AutomationElement[] children;
        try { children = e.FindAllChildren(); } catch (Exception) { return; }
        foreach (var c in children)
        {
            Rectangle r;
            bool off;
            ControlType type;
            try { r = c.BoundingRectangle; off = c.IsOffscreen; type = c.ControlType; } catch (Exception) { continue; }
            if (off || r.Width <= 1 || r.Height <= 1) continue;
            // Scrolled lists clip their rows themselves; the title bar's caption buttons are the system's.
            if (type == ControlType.TitleBar) continue;
            if (Leaves.Contains(type) && (type != ControlType.Text || !string.IsNullOrWhiteSpace(c.N())))
            {
                var id = c.Properties.AutomationId.ValueOrDefault;
                into.Add((c, Clip(r, e), $"{type} '{(string.IsNullOrEmpty(id) ? c.N() : id)}'"));
                if (type == ControlType.Button || type == ControlType.ComboBox) continue;
            }
            Collect(c, into, depth + 1);
        }
    }

    // Parts of a control scrolled out of its scroll viewer are hidden, not overlapping.
    static Rectangle Clip(Rectangle r, AutomationElement parent)
    {
        for (var p = parent; p is not null; p = p.Parent)
        {
            try
            {
                if (p.ControlType is ControlType.Pane or ControlType.List && p.Patterns.Scroll.IsSupported)
                {
                    var v = p.BoundingRectangle;
                    var x = Rectangle.Intersect(r, v);
                    return x.IsEmpty ? r : x;
                }
            }
            catch (Exception) { return r; }
            if (p.ControlType == ControlType.Window) break;
        }
        return r;
    }
}
