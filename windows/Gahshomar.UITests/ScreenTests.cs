using FlaUI.Core.AutomationElements;
using FlaUI.Core.Tools;

namespace Gahshomar.UITests;

/// <summary>Every screen of the app in Persian and English, light and dark, for the visual review
/// against the Windows boards of the design canvas.</summary>
public class ScreenTests
{
    // Today, Yalda, Nowruz 1406 and Sara's birthday (28 Azar 1371): as on the canvas.
    public const string Pins = "2026-12-18,2026-12-21,2027-03-21,1992-12-19";

    /// <summary>For the website's and the Store's pictures: dates of one's own, 6 and 8 days apart
    /// (rule pinned-dates-own-dates).</summary>
    public const string OwnDates = "2026-12-28,2027-01-03,2027-01-11";

    public static TheoryData<string, string> Looks => new() { { "fa", "light" }, { "en", "light" }, { "fa", "dark" }, { "en", "dark" } };

    [Theory, MemberData(nameof(Looks))]
    public void Main(string lang, string theme)
    {
        using var app = new App(lang, theme, pins: Pins);
        Assert.NotEmpty(app.Text("DayTitle"));
        Assert.NotNull(app.Find("pin-2027-03-21"));
        app.Shot($"main-{lang}-{theme}");

        var month = app.Text("MonthButton");
        app.Click("MonthButton");
        Assert.NotNull(app.Find("Month12"));
        app.Shot($"month-picker-{lang}-{theme}");
        app.Click("Month10");
        Assert.NotEqual(month, app.Text("MonthButton"));
        app.Click("TodayButton");

        app.Click("NewEvent");
        app.Find("EventDialog");
        app.Shot($"event-editor-{lang}-{theme}");
        var eventMonth = app.Text("EventMonth");
        app.Mouse("EventMonth");
        var choices = Enumerable.Range(1, 12).Select(n => app.Rect($"EventMonth{n}")).ToArray();
        Assert.Equal(3, choices.Select(r => r.Left).Distinct().Count());
        Assert.Equal(4, choices.Select(r => r.Top).Distinct().Count());
        app.Shot($"event-months-{lang}-{theme}");
        app.Mouse("EventMonth1");
        Assert.NotEqual(eventMonth, app.Text("EventMonth"));
        Escape(app);

        app.Click("Export");
        app.Find("ExportDialog");
        app.Shot($"export-{lang}-{theme}");
        Escape(app);

        app.OpenSettings();
        app.Shot($"settings-{lang}-{theme}");
        Assert.Empty(LayoutSweep.Check(app));
        // The week-start list open: Saturday, Sunday, Monday, in the order of the week.
        var week = app.Find("WeekBox").AsComboBox();
        week.Expand();
        App.Settle(600);
        var days = lang == "fa" ? new[] { "شنبه", "یکشنبه", "دوشنبه" } : new[] { "Saturday", "Sunday", "Monday" };
        Assert.Equal(days, week.Items.Select(i => i.Name).ToArray());
        app.Shot($"settings-week-open-{lang}-{theme}");
        week.Collapse();
        App.Settle(300);
        // The end of the page.
        if (app.Find("SettingsScroll").Patterns.Scroll.PatternOrDefault is { } scroll && scroll.VerticallyScrollable)
            scroll.SetScrollPercent(-1, 100);
        App.Settle(600);
        app.Shot($"settings-end-{lang}-{theme}");
    }

    [Theory, MemberData(nameof(Looks))]
    public void Sizes(string lang, string theme)
    {
        using (var app = new App(lang, theme, 1680, 900, pins: Pins))
        {
            AssertSideBySide(app, "Days", "PinnedList");
            AssertSideBySide(app, "PinnedList", "DayTitle");
            app.Shot($"wide-{lang}-{theme}");
        }
        using (var app = new App(lang, theme, 420, 860, pins: Pins))
        {
            var cal = app.Rect("CalendarSwitch");
            var day = app.Rect("DayTitle");
            Assert.True(day.Top > cal.Bottom, "one pane: the day comes under the calendar");
            app.Shot($"narrow-{lang}-{theme}");
        }
    }

    /// <summary>One column under 720 epx, two panes from there, three from 1360 (inside the window's
    /// borders); in two and three panes the widest date, 31 Ordibehesht 1405, is on one line in the pinned
    /// table, and so is the Gregorian one.</summary>
    [Theory]
    [InlineData(720, 1, "en")]
    [InlineData(736, 2, "en")]
    [InlineData(736, 2, "fa")]
    [InlineData(1240, 2, "en")]
    [InlineData(1360, 2, "en")]
    [InlineData(1376, 3, "en")]
    [InlineData(1376, 3, "fa")]
    public void Panes(int width, int panes, string lang)
    {
        using var app = new App(lang, "light", width, 860, pins: "2026-05-21,2026-12-28", extra: "--select=2026-05-15", today: "2026-05-21");
        app.Shot($"panes-{width}-{lang}");
        if (panes == 1) Assert.True(app.Rect("DayTitle").Top > app.Rect("CalendarSwitch").Bottom, "the day comes under the calendar");
        else AssertSideBySide(app, "Days", "DayTitle");
        if (panes == 1) return;
        if (panes == 3) AssertSideBySide(app, "Days", "PinnedList");
        else Assert.True(app.Rect("PinnedList").Top > app.Rect("Days").Bottom, "the pinned dates come under the month");
        foreach (var (pin, dates) in new[]
        {
            ("2026-05-21", lang == "fa" ? new[] { "۳۱ اردیبهشت ۱۴۰۵", "۲۱ مه ۲۰۲۶" } : ["31 Ordibehesht 1405", "May 21, 2026"]),
            ("2026-12-28", lang == "fa" ? new[] { "۷ دی ۱۴۰۵", "۲۸ دسامبر ۲۰۲۶" } : ["7 Dey 1405", "December 28, 2026"]),
        })
            foreach (var date in dates)
            {
                var cell = app.Find("pin-" + pin).FindAllDescendants(cf => cf.ByControlType(FlaUI.Core.Definitions.ControlType.Text)).First(e => e.N().StartsWith(date));
                // Where the dates share a column, the small second one stands with the weekday, which may wrap.
                Assert.True(cell.BoundingRectangle.Height < 26 || cell.N() != date, $"{cell.N()} takes more than one line: {cell.BoundingRectangle}");
            }
    }

    /// <summary>A day before 1304 has the core's sentence under its two dates, that a document of the
    /// time may differ by a day, in a wide and in a narrow window; today has none.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void OldDateNote(string lang)
    {
        var words = lang == "fa" ? "یک روز فرق کند" : "may differ by a day";
        foreach (var (name, w, h) in new[] { ("main", 1240, 760), ("narrow", 420, 860) })
        {
            // The coup of 3 Esfand 1299, Monday 21 February 1921.
            using var app = new App(lang, width: w, height: h, extra: "--select=1921-02-21");
            Assert.Contains(lang == "fa" ? "۱۲۹۹" : "1921", app.Text("DayTitle"));
            Assert.Contains(words, app.Text("DateNote"));
            Assert.Contains(lang == "fa" ? "۱۲۹۰ تا ۱۳۰۳" : "1290 to 1303", app.Text("DateNote"));
            var (note, other) = (app.Rect("DateNote"), app.Rect("OtherCalendar"));
            Assert.True(note.Top >= other.Bottom - 1, "the note comes under the other calendar's date");
            Assert.Empty(LayoutSweep.Check(app));
            app.Shot($"old-date-{name}-{lang}");
            app.Click("TodayButton");
            App.Settle(600);
            Assert.Null(app.TryFind("DateNote"));
        }
    }

    [Theory, MemberData(nameof(Looks))]
    public void Tray(string lang, string theme)
    {
        using var app = new App(lang, theme, pins: Pins, extra: "--tray");
        // The flyout is the only window open.
        var flyout = app.Window;
        // The day in both calendars, without their names; a click on another day changes both.
        Assert.Equal(lang == "fa" ? "۲۷ آذر ۱۴۰۵" : "27 Azar 1405", app.Text("TrayDate"));
        Assert.Equal(lang == "fa" ? "۱۸ دسامبر ۲۰۲۶" : "December 18, 2026", app.Text("TrayOther"));
        // What a screen reader says for each button, in the app's language.
        var t = lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;
        foreach (var (id, name) in new[] { ("TrayToday", t.Today), ("TrayPrev", t.PreviousMonth), ("TrayNext", t.NextMonth), ("TrayOpen", t.OpenApp), ("TrayNewEvent", t.NewEvent) })
            Assert.Equal(name, app.Find(id).N());
        App.ShotOf(flyout, $"tray-flyout-{lang}-{theme}");
        var site = theme == "light" ? Environment.GetEnvironmentVariable("GAHSHOMAR_WEBSITE") : null;
        if (site is not null) Directory.CreateDirectory(site);
        if (site is not null) TrayCorner(flyout, Path.Combine(site, $"tray-{lang}.png"));
        app.Click("day-2026-12-10");
        Assert.Equal(lang == "fa" ? "۱۹ آذر ۱۴۰۵" : "19 Azar 1405", app.Text("TrayDate"));
        Assert.Equal(lang == "fa" ? "۱۰ دسامبر ۲۰۲۶" : "December 10, 2026", app.Text("TrayOther"));
        App.ShotOf(flyout, $"tray-day-{lang}-{theme}");
        app.Click("TrayToday");
        app.Click("TrayMonthButton");
        App.ShotOf(flyout, $"tray-months-{lang}-{theme}");
        if (site is not null) TrayCorner(flyout, Path.Combine(site, $"tray-months-{lang}.png"));
    }

    /// <summary>27 Azar is 18 December: the switch stays at today, not at the first of the month shown.</summary>
    [Fact]
    public void TraySwitchKeepsToday()
    {
        using var app = new App("en", extra: "--tray");
        app.Click("TrayGregorian");
        Retry.WhileFalse(() => app.Text("TrayMonthButton") == "December", TimeSpan.FromSeconds(5));
        Assert.Equal("December", app.Text("TrayMonthButton"));
        app.Click("TrayPersian");
        Retry.WhileFalse(() => app.Text("TrayMonthButton") == "Azar", TimeSpan.FromSeconds(5));
        Assert.Equal("Azar", app.Text("TrayMonthButton"));
    }

    /// <summary>A long name in the flyout's Coming up, in Persian and in English, and one that is a single
    /// long word: the whole name is there, on more than one line, and every event shown is whole, without
    /// scrolling (rule windows-tray-coming-up). Yalda, two days later, is there only where it has room: Azar
    /// 1405 has six weeks from Monday and five from Saturday.</summary>
    [Theory, InlineData("fa", "long"), InlineData("en", "long"), InlineData("en", "word")]
    public void TrayLongName(string lang, string kind)
    {
        var name = kind == "word" ? "Grandmotherandgrandfathersgoldenweddinganniversarypartyinisfahan"
            : lang == "fa" ? "جشن پنجاهمین سالگرد ازدواج مادربزرگ و پدربزرگ در باغ خانوادگی اصفهان"
            : "Grandmother and Grandfather’s golden wedding anniversary party in Isfahan";
        // The app's data file as it saves it, with one yearly event on 28 Azar, tomorrow: the demo
        // events have short names, and the pictures of the website and the Store use those.
        var data = Path.Combine(Path.GetTempPath(), "gahshomar-ui", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(data);
        var events = System.Text.Json.JsonSerializer.Serialize(new[]
        {
            new Dictionary<string, object?>
            {
                ["id"] = "long-name", ["title"] = name, ["cal"] = "persian", ["m"] = 9, ["d"] = 28, ["y"] = 1380, ["alarm"] = 1, ["note"] = "",
            },
        });
        File.WriteAllText(Path.Combine(data, "gahshomar.json"),
            System.Text.Json.JsonSerializer.Serialize(new Dictionary<string, string> { [Gahshomar.Kit.AppModel.Keys.Events] = events }));
        // Opened on that file: nothing is reset, so the language and the theme are passed here.
        using var app = new App(lang, reopen: true, data: data, extra: $"--tray --lang={lang} --theme=light --no-tour");
        App.ShotOf(app.Window, $"tray-{kind}-{lang}");
        var list = app.Find("TrayComing");
        var texts = list.FindAllDescendants(cf => cf.ByControlType(FlaUI.Core.Definitions.ControlType.Text));
        // The whole name, as it was typed.
        var title = texts.FirstOrDefault(e => e.N() == name);
        Assert.True(title is not null, $"the name is not in the list: {string.Join(" | ", texts.Select(e => e.N()))}");
        // On more lines than one: twice the height of the date under it, which has one line.
        var when = texts.FirstOrDefault(e => e.N() == (lang == "fa" ? "۲۸ آذر" : "28 Azar"));
        Assert.True(when is not null, $"the date is not in the list: {string.Join(" | ", texts.Select(e => e.N()))}");
        Assert.True(title!.BoundingRectangle.Height >= 2 * when!.BoundingRectangle.Height,
            $"the name does not wrap: {title.BoundingRectangle}, its date {when.BoundingRectangle}");
        // Nothing of the list is under its lower edge, to scroll to. An event that is left out has no place.
        var room = list.BoundingRectangle;
        foreach (var e in texts)
        {
            if (e.BoundingRectangle.IsEmpty) continue;
            Assert.True(!e.IsOffscreen && e.BoundingRectangle.Top >= room.Top - 1 && e.BoundingRectangle.Bottom <= room.Bottom + 1,
                $"{e.N()} {e.BoundingRectangle} is not whole in the list {room}");
        }
        Assert.True(list.Patterns.Scroll.PatternOrDefault is not { } scroll || !scroll.VerticallyScrollable, "the list scrolls: an event is not whole");
    }

    /// <summary>The flyout alone (the runner's desktop shows a build watermark), for the website's
    /// tray picture: windows/scripts/compose-tray.py puts it beside the widgets.</summary>
    static void TrayCorner(FlaUI.Core.AutomationElements.AutomationElement flyout, string file)
    {
        App.Settle(400);
        FlaUI.Core.Capturing.Capture.Rectangle(flyout.BoundingRectangle).ToFile(file);
    }

    /// <summary>The website's Windows pictures (site/tools/sources.json, group windows): the
    /// canvas's main board, Yalda selected, at the board's size.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void Website(string lang)
    {
        var dir = Environment.GetEnvironmentVariable("GAHSHOMAR_WEBSITE");
        if (dir is null) return;
        Directory.CreateDirectory(dir);
        // As wide as two panes go: the third comes from 1360.
        using var app = new App(lang, "light", 1350, 723, pins: OwnDates, extra: "--select=2026-12-21");
        // Persian opens on the Persian calendar, English on the Gregorian one.
        Assert.Contains(lang == "fa" ? "۳۰ آذر" : "December 21", app.Text("DayTitle"));
        App.Settle(600);
        FlaUI.Core.Capturing.Capture.Rectangle(App.Frame(app.Window)).ToFile(Path.Combine(dir, $"win-{lang}.png"));
    }

    /// <summary>Plain captures for the Store listing (which is not on GitHub). The Store
    /// wants at least 1366x768.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void Store(string lang)
    {
        var root = Environment.GetEnvironmentVariable("GAHSHOMAR_STORE");
        if (root is null) return;
        var dir = Path.Combine(root, lang == "fa" ? "fa-IR" : "en-US");
        Directory.CreateDirectory(dir);
        void Shot(App app, string name)
        {
            App.Settle(600);
            using var picture = FlaUI.Core.Capturing.Capture.Rectangle(App.Frame(app.Window));
            Assert.True(picture.Bitmap.Width >= 1366 && picture.Bitmap.Height >= 768, $"{name}: too small for the Store");
            picture.ToFile(Path.Combine(dir, name + ".png"));
        }
        using (var app = new App(lang, "light", 1600, 900, pins: OwnDates, extra: "--select=2026-12-21"))
        {
            Shot(app, "1-calendar");
            Assert.Empty(LayoutSweep.Check(app));
            app.Click("MonthButton");
            app.Find("Month12");
            Shot(app, "2-month");
            app.Click("Month10");
            app.Click("TodayButton");
            app.Click("Export");
            app.Find("ExportDialog");
            Shot(app, "3-export");
        }
        using (var app = new App(lang, "dark", 1600, 900, pins: OwnDates)) Shot(app, "4-dark");
    }

    [Fact]
    public void FirstRun()
    {
        // No demo events: the one sample event dated today, and the tour.
        using var app = new App("en", demo: false, tour: true);
        Assert.NotNull(app.Find("SampleInfo"));
        app.Find("Tour");
        app.Shot("first-run-en");
    }

    static void AssertSideBySide(App app, string first, string second)
    {
        var a = app.Rect(first);
        var b = app.Rect(second);
        Assert.True(a.Right <= b.Left + 2 || b.Right <= a.Left + 2, $"{first} {a} and {second} {b} should be side by side");
    }

    internal static void Escape(App app)
    {
        FlaUI.Core.Input.Keyboard.Type(FlaUI.Core.WindowsAPI.VirtualKeyShort.ESCAPE);
        App.Settle(500);
    }
}
