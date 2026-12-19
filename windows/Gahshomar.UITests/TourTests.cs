using System.Drawing;
using FlaUI.Core.AutomationElements;

namespace Gahshomar.UITests;

/// <summary>The first-run tour: 12 steps, each pointing at exactly the control its text names
/// (the tip sits next to that control and does not cover it).</summary>
public class TourTests
{
    static readonly string[] Targets =
    [
        "CalendarSwitch", "TodayButton", "MonthButton", "Days", "DayTitle", "OtherCalendar",
        "ComingUp", "NewEvent", "Export", "PinButton", "PinnedTitle", "NavSettings",
    ];

    [Theory]
    [InlineData("en", 1240, 760)]
    [InlineData("fa", 1240, 760)]
    [InlineData("en", 1680, 900)]
    [InlineData("fa", 420, 860)]
    public void EachStepPointsAtItsControl(string lang, int width, int height)
    {
        using var app = new App(lang, width: width, height: height, tour: true, pins: ScreenTests.Pins,
            video: width == 1240 ? $"tour-{lang}" : null);
        var t = lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;
        var (next, done) = (t.TourNext, t.TourDone);
        var problems = new List<string>();
        for (var i = 0; i < Targets.Length; i++)
        {
            AutomationElement count;
            try { count = app.Find("TourCount"); }
            catch (TimeoutException) { app.Dump($"tour-{lang}-{width}-step{i + 1}"); throw; }
            var stepTitle = t.Tour[(Gahshomar.Kit.TourStep)i].Title;
            app.Step($"Tour {i + 1} of 12: {stepTitle}", $"راهنما {Digits(i + 1)} از ۱۲: {stepTitle}");
            var expected = lang == "fa" ? $"{Digits(i + 1)} از ۱۲" : $"{i + 1} of 12";
            Assert.Equal(expected, count.N());
            var target = app.Rect(Targets[i]);
            var button = app.ByName(i == Targets.Length - 1 ? done : next)!;
            // The tip: its title, the step count and its button.
            var title = t.Tour[(Gahshomar.Kit.TourStep)i].Title;
            var titleText = app.Window.FindFirstDescendant(cf => cf.ByControlType(FlaUI.Core.Definitions.ControlType.Text).And(cf.ByName(title)));
            var tip = Rectangle.Union(count.BoundingRectangle, button.BoundingRectangle);
            if (titleText is not null) tip = Rectangle.Union(tip, titleText.BoundingRectangle);
            var gap = Gap(tip, target);
            var cover = Rectangle.Intersect(tip, target);
            // Under 600 epx the tip sits at the window's edge and the spotlight marks the control.
            if (width >= 600 && gap > 90) problems.Add($"step {i + 1}: tip {tip} is {gap}px away from {Targets[i]} {target}");
            if (cover.Width * cover.Height > target.Width * target.Height / 3)
                problems.Add($"step {i + 1}: tip {tip} covers {Targets[i]} {target}");
            var win = app.Window.BoundingRectangle;
            if (!Rectangle.Inflate(win, 1, 1).Contains(tip))
                problems.Add($"step {i + 1}: tip {tip} leaves the window {win}");
            App.Settle(400);
            app.Shot($"tour-{i + 1:00}-{lang}-{width}");
            App.Settle(1200);
            button.Click();
            App.Settle(500);
        }
        Assert.Null(app.TryFind("TourCount") is { IsOffscreen: false } c && !string.IsNullOrEmpty(c.N()) ? c : null);
        Assert.Empty(problems);
    }

    static string Digits(int n) => string.Concat(n.ToString().Select(c => (char)('۰' + (c - '0'))));

    static int Gap(Rectangle a, Rectangle b)
    {
        var dx = Math.Max(0, Math.Max(a.Left - b.Right, b.Left - a.Right));
        var dy = Math.Max(0, Math.Max(a.Top - b.Bottom, b.Top - a.Bottom));
        return Math.Max(dx, dy);
    }
}
