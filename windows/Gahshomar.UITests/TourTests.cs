using System.Drawing;

namespace Gahshomar.UITests;

/// <summary>The first-run tour: 12 steps, each pointing at exactly the control its text names
/// (the tip sits next to that control and does not cover it).</summary>
public class TourTests
{
    static readonly string[] Targets =
    [
        "CalendarSwitch", "TodayButton", "MonthButton", "MonthGrid", "DayTitle", "OtherCalendar",
        "ComingUp", "NewEvent", "Export", "PinButton", "PinnedPart", "NavSettings",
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
            var count = app.Find("TourCount");
            var expected = lang == "fa" ? $"{Digits(i + 1)} از ۱۲" : $"{i + 1} of 12";
            Assert.Equal(expected, count.Name);
            var target = app.Find(Targets[i]).BoundingRectangle;
            var button = app.ByName(i == Targets.Length - 1 ? done : next)!;
            var tip = Rectangle.Union(count.BoundingRectangle, button.BoundingRectangle);
            var gap = Gap(tip, target);
            var cover = Rectangle.Intersect(tip, target);
            if (gap > 90) problems.Add($"step {i + 1}: tip {tip} is {gap}px away from {Targets[i]} {target}");
            if (cover.Width * cover.Height > target.Width * target.Height / 3)
                problems.Add($"step {i + 1}: tip {tip} covers {Targets[i]} {target}");
            app.Shot($"tour-{i + 1:00}-{lang}-{width}");
            button.Click();
            App.Settle(500);
        }
        Assert.Null(app.TryFind("TourCount") is { IsOffscreen: false } c && !string.IsNullOrEmpty(c.Name) ? c : null);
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
