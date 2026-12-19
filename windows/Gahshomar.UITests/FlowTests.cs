using FlaUI.Core.AutomationElements;
using FlaUI.Core.Input;
using FlaUI.Core.WindowsAPI;

namespace Gahshomar.UITests;

/// <summary>The main flows, each recorded on video (GAHSHOMAR_VIDEOS): converting by picking a
/// day, pinning dates, a yearly event, Add to my calendar (with the Save As dialog), and every
/// setting with its effect.</summary>
public class FlowTests
{
    [Theory, InlineData("fa"), InlineData("en")]
    public void PickConvertAndPin(string lang)
    {
        using var app = new App(lang, video: $"pin-{lang}");
        // Yalda: 30 Azar 1405 = 21 December 2026.
        app.Mouse("day-2026-12-21");
        // Persian opens on the Persian calendar, English on the Gregorian one: the other is a link.
        Assert.Contains(lang == "fa" ? "۳۰ آذر" : "December 21", app.Text("DayTitle"));
        Assert.Contains(lang == "fa" ? "۲۱ دسامبر" : "30 Azar", app.Find("OtherCalendar").N());
        app.Mouse("PinButton");
        app.Mouse("NextMonth");
        app.Mouse("NextMonth");
        app.Mouse("day-2027-02-13");
        app.Mouse("PinButton");
        foreach (var d in new[] { "2026-12-21", "2027-02-13" })
        {
            var row = app.Find("pin-" + d);
            var text = string.Join(" ", row.FindAllDescendants().Select(e => e.N()));
            // Both calendars, always.
            Assert.Contains(lang == "fa" ? "۱۴۰۵" : "1405", text);
            Assert.Contains(lang == "fa" ? "۲۰۲" : "202", text);
        }
        // Gregorian month view, then back through the other-calendar link.
        app.Mouse("GregorianItem");
        Assert.Contains(lang == "fa" ? "فوریه" : "February", app.Text("MonthButton"));
        app.Mouse("OtherCalendar");
        app.Mouse("TodayButton");
        app.Mouse("unpin-2026-12-21");
        Assert.Null(app.TryFind("pin-2026-12-21"));
        app.Mouse("ClearAll");
        Assert.Null(app.TryFind("pin-2027-02-13"));
    }

    [Theory, InlineData("fa"), InlineData("en")]
    public void YearlyEventAndExport(string lang)
    {
        using var app = new App(lang, demo: false, video: $"event-{lang}");
        app.Mouse("day-2026-12-25");
        app.Mouse("NewEvent");
        var title = app.Find("EventTitle");
        title.Click();
        Keyboard.Type(lang == "fa" ? "سالگرد ازدواج" : "Wedding anniversary");
        app.Find("EventYear").Click();
        Keyboard.Type("1398");
        App.Settle();
        app.Shot($"event-filled-{lang}");
        app.ByName(T(lang).Save)!.Click();
        App.Settle(700);
        var coming = string.Join(" ", app.Find("ComingUp").FindAllDescendants().Select(e => e.N()));
        Assert.Contains(lang == "fa" ? "سالگرد ازدواج" : "Wedding anniversary", coming);

        // The example event goes with one click.
        app.Mouse("RemoveSample");
        Assert.Null(app.TryFind("SampleInfo") is { IsOffscreen: false } s ? s : null);

        app.Mouse("Export");
        app.Find("ExportDialog");
        app.Shot($"export-filled-{lang}");
        app.ByName(T(lang).SaveIcs)!.Click();
        var save = SaveAsDialog(app);
        Assert.NotNull(save);
        {
            var file = Path.Combine(app.DataDir, "gahshomar.ics");
            var name = save!.FindFirstDescendant(cf => cf.ByAutomationId("1001").And(cf.ByControlType(FlaUI.Core.Definitions.ControlType.Edit)))?.AsTextBox();
            Assert.NotNull(name);
            // Typed, not set through the value pattern: the dialog ignored a set value and saved
            // under its proposed name in Downloads.
            name!.Focus();
            Keyboard.TypeSimultaneously(VirtualKeyShort.CONTROL, VirtualKeyShort.KEY_A);
            Keyboard.Type(file);
            App.Settle();
            Keyboard.Type(VirtualKeyShort.ENTER);
            App.Settle(1500);
            Assert.True(File.Exists(file), "the .ics file was written");
            Assert.Contains("BEGIN:VCALENDAR", File.ReadAllText(file));
        }
        ScreenTests.Escape(app);
    }

    [Fact]
    public void EverySetting()
    {
        using var app = new App("en", pins: ScreenTests.Pins, video: "settings");
        app.OpenSettings();

        // Week start: the choices open in the order of the week. Then the second one, Sunday,
        // puts Sunday in the first column.
        var week = app.Find("WeekBox").AsComboBox();
        week.Expand();
        App.Settle(600);
        Assert.Equal(new[] { "Saturday", "Sunday", "Monday" }, week.Items.Select(i => i.Name).ToArray());
        app.Shot("settings-week-open-en");
        week.Collapse();
        App.Settle(300);
        app.Choose("WeekBox", 1);
        // Afghan month names.
        app.Choose("NamesBox", 1);
        // Cultural occasions off.
        app.Click("OccasionsSwitch");
        app.Shot("settings-changed-en");
        app.Mouse("NavCalendar");
        app.Mouse("PersianItem");
        Assert.Contains("Qaws", app.Text("MonthButton"));
        var coming = string.Join(" ", app.Find("ComingUp").FindAllDescendants().Select(e => e.N()));
        Assert.DoesNotContain("Yalda", coming);
        app.Shot("settings-effect-en");

        // Language: Persian, right to left.
        app.OpenSettings();
        app.Choose("LanguageBox", 0);
        Assert.Equal("تنظیمات", app.Find("PageTitle").N());
        var lang = app.Rect("LanguageBox");
        Assert.True(lang.Left < app.Window.BoundingRectangle.Left + app.Window.BoundingRectangle.Width / 2, "right to left: the box is on the left");
        app.Shot("settings-fa-after-switch");

        // Back to the defaults and the tour again.
        app.Click("OccasionsSwitch");
        app.Choose("NamesBox", 0);
        app.Mouse("TourAgain");
        app.Find("TourCount");
        app.Shot("tour-again-fa");
    }

    static Gahshomar.Kit.Strings T(string lang) => lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;

    /// <summary>The system's Save As dialog: a top-level window with the file name box (1001).</summary>
    static AutomationElement? SaveAsDialog(App app)
    {
        for (var i = 0; i < 60; i++)
        {
            // It is owned by the app's window, so it may sit under it in the tree.
            var candidates = app.Automation.GetDesktop().FindAllChildren(cf => cf.ByClassName("#32770"))
                .Concat(app.Process.GetAllTopLevelWindows(app.Automation).SelectMany(w => w.FindAllChildren(cf => cf.ByClassName("#32770"))));
            foreach (var w in candidates)
                if (w.FindFirstDescendant(cf => cf.ByAutomationId("1001").And(cf.ByControlType(FlaUI.Core.Definitions.ControlType.Edit))) is not null) return w;
            Thread.Sleep(250);
        }
        app.Dump("save-as");
        return null;
    }
}
