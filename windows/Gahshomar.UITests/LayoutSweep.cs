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
        // A window's size has 14 to 16 epx of invisible borders: 736 is the first with two panes
        // (from 720 inside them), 1376 the first with three (from 1360).
        foreach (var w in new[] { 400, 480, 600, 720, 736, 800, 905, 1024, 1280, 1360, 1376, 1530, 1920 })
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
        var height = width < 736 ? 860 : 820;
        using var app = new App(lang, width: width, height: height, pins: ScreenTests.Pins, textScale: scale);
        var name = $"sweep/{width}-{lang}-{scale:0.0}";
        Directory.CreateDirectory(Path.Combine(App.Shots, "sweep"));
        var problems = Check(app);
        // The picture shows the top of the page: the quick controls must be there at every width.
        app.Shot(name);
        var win = app.Window.BoundingRectangle;
        foreach (var id in new[] { "PersianItem", "GregorianItem", "MonthButton", "YearBox", "PrevMonth", "NextMonth", "TodayButton" })
        {
            var e = app.TryFind(id);
            // Inside the page's margin, not merely the window: a button clipped by its row still
            // reports its whole width.
            if (e is null || e.IsOffscreen || !Rectangle.Inflate(win, -10, 0).Contains(e.BoundingRectangle))
                problems.Add($"quick control {id} is not visible");
        }
        // Large text really is large: the Today button grows with the text size.
        var todayHeight = app.Rect("TodayButton").Height;
        if (scale > 1 && todayHeight < 36) problems.Add($"text size {scale} not applied (Today button {todayHeight} px high)");
        var scrolled = false;
        foreach (var d in ScreenTests.Pins.Split(','))
        {
            var row = app.TryFind("pin-" + d);
            if (row is null) continue;
            // Narrow windows: the table is further down the page.
            if (row.IsOffscreen && row.Patterns.ScrollItem.IsSupported) { row.Patterns.ScrollItem.Pattern.ScrollIntoView(); App.Settle(); scrolled = true; }
            var text = string.Join(" ", row.FindAllDescendants().Select(e => e.N()));
            // Both calendars' years: the Gregorian one and the Persian one (621 or 622 less).
            var g = int.Parse(d[..4]);
            string Y(int y) => lang == "fa" ? string.Concat(y.ToString().Select(c => (char)('۰' + (c - '0')))) : y.ToString();
            if (!text.Contains(Y(g)) || !(text.Contains(Y(g - 621)) || text.Contains(Y(g - 622))))
                problems.Add($"pinned row {d} misses a calendar: {text}");
        }
        // Narrow windows: also a picture of the pinned dates, scrolled into view.
        if (scrolled)
        {
            app.Shot(name + "-pinned");
            problems.AddRange(Check(app).Except(problems));
        }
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
        foreach (var (e, _, label) in leaves)
        {
            // Its whole width, not the part a scroll viewer shows: those only scroll up and down.
            Rectangle r;
            try { r = e.BoundingRectangle; } catch (Exception) { continue; }
            if (r.Left < win.Left - 1 || r.Right > win.Right + 1)
                problems.Add($"{label} {r} is cut off by the window {win}");
        }
        // The day's column keeps the page's margin (it once ran out of the window by less than a
        // button, with its texts cut).
        var frame = App.Frame(app.Window);
        foreach (var id in new[] { "PinButton", "NewEvent", "Export" })
        {
            if (app.TryFind(id)?.BoundingRectangle is not { Width: > 0 } r) continue;
            if (r.Left < frame.Left + 15 || r.Right > frame.Right - 15)
                problems.Add($"{id} {r} is outside the page's margin in the window {frame}");
        }
        // Nothing under a pane divider (a Today button cut to "Too" by it once).
        foreach (var id in new[] { "Split0", "Split1" })
        {
            var split = app.TryFind(id);
            if (split is null || split.IsOffscreen) continue;
            if (split.N() is not ("Column width" or "پهنای ستون")) problems.Add($"a screen reader reads the divider {id} as \"{split.N()}\"");
            var sr = split.BoundingRectangle;
            foreach (var (e, r, label) in leaves)
            {
                var x = Rectangle.Intersect(sr, r);
                if (x.Width > 2 && x.Height > 2) problems.Add($"{label} {r} is under the divider {id} {sr}");
            }
        }
        // A button's own words fit inside it.
        foreach (var button in app.Window.FindAllDescendants(cf => cf.ByControlType(ControlType.Button)))
        {
            if (button.Properties.IsOffscreen.ValueOrDefault) continue;
            var br = button.BoundingRectangle;
            if (string.IsNullOrWhiteSpace(button.N())) problems.Add($"a screen reader has no name for button {button.Properties.AutomationId.ValueOrDefault} {br}");
            foreach (var text in button.FindAllDescendants(cf => cf.ByControlType(ControlType.Text)))
            {
                var tr = text.BoundingRectangle;
                if (tr.Width > 0 && (tr.Left < br.Left - 1 || tr.Right > br.Right + 1))
                    problems.Add($"the words of button {button.N()} {br} are cut: {text.N()} {tr}");
            }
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
