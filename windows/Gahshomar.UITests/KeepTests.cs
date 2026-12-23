using FlaUI.Core.Input;

namespace Gahshomar.UITests;

/// <summary>What the user entered and chose is there again after the app was killed, and after the
/// package was updated.</summary>
public class KeepTests
{
    /// <summary>Adds an event, pins two dates, removes the ones pinned at first, changes every
    /// setting, the calendar shown and the width of the side column.</summary>
    /// <returns>The side column's width.</returns>
    static int Change(App app)
    {
        app.Step("A new yearly event", "یک رویداد سالانهٔ تازه");
        app.Mouse("day-2026-12-20");
        app.Mouse("NewEvent");
        app.Find("EventTitle").Click();
        Keyboard.Type(Wedding(app));
        App.Settle();
        app.ByName((app.Lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En).Save)!.Click();
        App.Settle(700);

        app.Step("Clear the pinned dates, then pin December 20 and December 9", "پاک کردن سنجاق‌ها و سنجاق دو روز");
        app.Mouse("ClearAll");
        app.Mouse("day-2026-12-20");
        app.Mouse("PinButton");
        app.Mouse("day-2026-12-09");
        app.Mouse("PinButton");

        app.Step("A wider side column", "ستون کناری پهن‌تر");
        var split = app.Find("Split0").BoundingRectangle;
        var at = new System.Drawing.Point(split.Left + split.Width / 2, split.Top + split.Height / 2);
        Mouse.Drag(at, new System.Drawing.Point(at.X + (app.Lang == "fa" ? 60 : -60), at.Y));
        App.Settle(600);

        app.Step("Settings: week from Sunday, Afghan month names, no occasions", "تنظیمات: هفته از یکشنبه، نام ماه‌های افغانستان، بی‌مناسبت");
        app.OpenSettings();
        app.Choose("WeekBox", 1);
        app.Choose("NamesBox", 1);
        app.Click("OccasionsSwitch");
        App.Settle(600);
        // The calendar the language does not open on.
        app.Step("The month in the Persian calendar", "ماه در تقویم میلادی");
        app.Mouse("NavCalendar");
        app.Mouse(app.Lang == "fa" ? "GregorianItem" : "PersianItem");
        App.Settle(1000);
        return Side(app);
    }

    /// <summary>The width beside the splitter: on the right in English, on the left in Persian.</summary>
    static int Side(App app)
    {
        var (window, split) = (app.Window.BoundingRectangle, app.Find("Split0").BoundingRectangle);
        return app.Lang == "fa" ? split.Left - window.Left : window.Right - split.Right;
    }

    static string Wedding(App app) => app.Lang == "fa" ? "سالگرد ازدواج" : "Wedding anniversary";

    static void AssertKept(App app, int side)
    {
        // Only these two, in the order they were pinned.
        var pins = app.Find("PinnedList").FindAllDescendants()
            .Select(e => e.Properties.AutomationId.ValueOrDefault ?? "").Where(id => id.StartsWith("pin-")).Distinct().ToArray();
        Assert.Equal(["pin-2026-12-20", "pin-2026-12-09"], pins);
        // The other calendar than the language opens on; in English that shows the Afghan names too.
        Assert.Contains(app.Lang == "fa" ? "دسامبر" : "Qaws", app.Text("MonthButton"));
        var coming = string.Join(" ", app.Find("ComingUp").FindAllDescendants().Select(e => e.N()));
        Assert.Contains(Wedding(app), coming);
        Assert.Contains(app.Lang == "fa" ? "سارا" : "Sara", coming);
        Assert.DoesNotContain(app.Lang == "fa" ? "یلدا" : "Yalda", coming);
        Assert.InRange(Side(app), side - 3, side + 3);
        app.Step("The settings too", "تنظیمات هم");
        app.OpenSettings();
        Assert.Equal(1, Selected(app, "WeekBox"));
        Assert.Equal(1, Selected(app, "NamesBox"));
        Assert.Equal(FlaUI.Core.Definitions.ToggleState.Off, app.Find("OccasionsSwitch").Patterns.Toggle.Pattern.ToggleState.Value);
    }

    static int Selected(App app, string box)
    {
        var b = FlaUI.Core.AutomationElements.AutomationElementExtensions.AsComboBox(app.Find(box));
        b.Expand();
        App.Settle();
        var i = Array.FindIndex(b.Items, x => x.IsSelected);
        if (b.ExpandCollapseState == FlaUI.Core.Definitions.ExpandCollapseState.Expanded) b.Collapse();
        App.Settle();
        return i;
    }

    [Theory, InlineData("fa"), InlineData("en")]
    public void KilledAndOpenedAgain(string lang)
    {
        string data;
        int side;
        using (var app = new App(lang, video: $"keep-1-{lang}"))
        {
            side = Change(app);
            app.Shot($"keep-before-{lang}");
            app.KeepData = true;
            data = app.DataDir;
            // Dispose kills the process: nothing is saved on the way out.
        }
        using var again = new App(lang, reopen: true, data: data, video: $"keep-2-{lang}");
        again.Step("The app was killed and opened again: all of it is still there", "برنامه بسته و دوباره باز شد: همه چیز سر جایش است");
        App.Settle(1500);
        again.Shot($"keep-after-{lang}");
        AssertKept(again, side);
        App.Settle(1500);
        again.Shot($"keep-after-settings-{lang}");
    }

    /// <summary>Two halves of one test: windows.yml installs an older version, runs the first half,
    /// installs this version over it and runs the second (GAHSHOMAR_UPDATE = before, after).</summary>
    [Fact]
    public void KeptByAnUpdate()
    {
        var note = Path.Combine(Path.GetTempPath(), "gahshomar-update-side.txt");
        switch (Environment.GetEnvironmentVariable("GAHSHOMAR_UPDATE"))
        {
            case "before":
                using (var app = new App("en", ownData: true)) File.WriteAllText(note, Change(app).ToString());
                break;
            case "after":
                using (var app = new App("en", ownData: true, reopen: true))
                {
                    app.Shot("update-after-en");
                    AssertKept(app, int.Parse(File.ReadAllText(note)));
                }
                break;
            default:
                Assert.Skip("run by windows.yml around the package update");
                break;
        }
    }
}
