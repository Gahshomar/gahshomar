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
        app.Step("Today: 27 Azar 1405, December 18, 2026", "امروز: ۲۷ آذر ۱۴۰۵، ۱۸ دسامبر ۲۰۲۶");
        App.Settle(1200);
        // The first run pins only today; a line under it says what a second date is for.
        Assert.NotNull(app.Find("pin-" + App.Today));
        var strings = lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;
        Assert.Equal(strings.OnePin, app.Text("OnePin"));
        app.Shot($"one-pin-{lang}");
        // Yalda: 30 Azar 1405 = 21 December 2026.
        app.Step("Pick a day: Yalda night, its other calendar's date", "روزی را برگزینید: شب یلدا و تاریخ میلادی‌اش");
        app.Mouse("day-2026-12-21");
        // Persian opens on the Persian calendar, English on the Gregorian one: the other is a link.
        Assert.Contains(lang == "fa" ? "۳۰ آذر" : "December 21", app.Text("DayTitle"));
        // Its calendar is named for a screen reader only.
        Assert.Equal(lang == "fa" ? "۲۱ دسامبر ۲۰۲۶، میلادی" : "30 Azar 1405 · Persian", app.Find("OtherCalendar").N());
        Assert.Equal(lang == "fa" ? "۲۱ دسامبر ۲۰۲۶" : "30 Azar 1405", app.Text("OtherText"));
        App.Settle(800);
        app.Step("Pick December 20 and pin it", "برگزیدن ۲۹ آذر و سنجاق کردنش");
        app.Mouse("day-2026-12-20");
        app.Mouse("PinButton");
        App.Settle(600);
        Assert.Null(app.TryFind("OnePin"));
        app.Step("Two months on with the arrows, pin another day", "دو ماه جلوتر با پیکان‌ها و سنجاق روزی دیگر");
        app.Mouse("NextMonth");
        app.Mouse("NextMonth");
        app.Mouse("day-2027-02-13");
        app.Mouse("PinButton");
        App.Settle(800);
        foreach (var d in new[] { "2026-12-20", "2027-02-13" })
        {
            var row = app.Find("pin-" + d);
            var text = string.Join(" ", row.FindAllDescendants().Select(e => e.N()));
            // Both calendars, always.
            Assert.Contains(lang == "fa" ? "۱۴۰۵" : "1405", text);
            Assert.Contains(lang == "fa" ? "۲۰۲" : "202", text);
        }
        // The month in the other calendar, then back through the other-calendar link.
        app.Step("Switch the month to Persian", "نمایش ماه میلادی");
        app.Mouse(lang == "fa" ? "GregorianItem" : "PersianItem");
        App.Settle(800);
        Assert.Contains(lang == "fa" ? "فوریه" : "Bahman", app.Text("MonthButton"));
        app.Step("Back to the Gregorian date by its link, then Today", "بازگشت به تاریخ شمسی با پیوندش، سپس امروز");
        app.Mouse("OtherCalendar");
        App.Settle(600);
        app.Mouse("TodayButton");
        App.Settle(600);
        app.Step("Unpin one date, then clear all", "برداشتن یک سنجاق، سپس پاک کردن همه");
        app.Mouse("unpin-2026-12-20");
        Assert.Null(app.TryFind("pin-2026-12-20"));
        app.Mouse("ClearAll");
        Assert.Null(app.TryFind("pin-2027-02-13"));
        App.Settle(800);
    }

    [Theory, InlineData("fa"), InlineData("en")]
    public void YearlyEventAndExport(string lang)
    {
        using var app = new App(lang, demo: false, video: $"event-{lang}");
        app.Step("First run: one example event, dated today", "اجرای نخست: یک رویداد نمونه، به تاریخ امروز");
        App.Settle(1200);
        app.Step("Pick 4 Dey 1405 and add a yearly event", "برگزیدن ۴ دی ۱۴۰۵ و افزودن رویداد سالانه");
        app.Mouse("day-2026-12-25");
        app.Mouse("NewEvent");
        var title = app.Find("EventTitle");
        app.Step("Name it and give the year it started", "نام و سال آغازش را بنویسید");
        title.Click();
        Keyboard.Type(lang == "fa" ? "سالگرد ازدواج" : "Wedding anniversary");
        app.Find("EventYear").Click();
        Keyboard.Type("1398");
        App.Settle();
        app.Shot($"event-filled-{lang}");
        app.Step("Save: it is in Coming up, every year on 4 Dey", "ذخیره: در «پیش رو»، هر سال ۴ دی");
        app.ByName(T(lang).Save)!.Click();
        App.Settle(700);
        var coming = string.Join(" ", app.Find("ComingUp").FindAllDescendants().Select(e => e.N()));
        Assert.Contains(lang == "fa" ? "سالگرد ازدواج" : "Wedding anniversary", coming);

        // The example event (dated today) goes with one click; from 25 Dec it is a year away,
        // past Coming up's 60 days, so go back to today first.
        app.Mouse("TodayButton");
        App.Settle(800);
        app.Step("Remove the example event", "برداشتن رویداد نمونه");
        app.Mouse("RemoveSample");
        Assert.Null(app.TryFind("SampleInfo") is { IsOffscreen: false } s ? s : null);

        App.Settle(600);
        app.Step("Add to my calendar: an .ics file for 20 years", "افزودن به تقویم خودم: پرونده‌ی ‎.ics‎ برای ۲۰ سال");
        app.Mouse("Export");
        app.Find("ExportDialog");
        App.Settle(1200);
        app.Shot($"export-filled-{lang}");
        app.Step("Save the file", "ذخیره‌ی پرونده");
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
        app.Step("Saved: import it into Google, Apple or Outlook", "ذخیره شد: آن را در گوگل، اپل یا اوتلوک وارد کنید");
        ScreenTests.Escape(app);
        App.Settle(1000);
    }

    [Fact]
    public void EverySetting()
    {
        using var app = new App("en", pins: ScreenTests.Pins, video: "settings");
        app.Step("Settings", "تنظیمات");
        app.OpenSettings();
        App.Settle(800);

        // Week start: the second choice, Sunday, puts Sunday in the first column.
        app.Step("Week starts on Sunday", "آغاز هفته: یکشنبه");
        app.Choose("WeekBox", 1);
        // Afghan month names.
        app.Step("Afghan month names", "نام ماه‌های افغانستان");
        app.Choose("NamesBox", 1);
        // Cultural occasions off.
        app.Step("Cultural occasions off", "مناسبت‌های فرهنگی خاموش");
        app.Click("OccasionsSwitch");
        App.Settle(600);
        app.Shot("settings-changed-en");
        app.Step("The calendar: Sunday first, Qaws, no occasions", "تقویم: یکشنبه نخست، قوس، بی‌مناسبت");
        app.Mouse("NavCalendar");
        app.Mouse("PersianItem");
        Assert.Contains("Qaws", app.Text("MonthButton"));
        var coming = string.Join(" ", app.Find("ComingUp").FindAllDescendants().Select(e => e.N()));
        Assert.DoesNotContain("Yalda", coming);
        app.Shot("settings-effect-en");
        App.Settle(1200);

        // Language: Persian, right to left.
        app.Step("Language: Persian, right to left", "زبان: فارسی، راست به چپ");
        app.OpenSettings();
        app.Choose("LanguageBox", 0);
        App.Settle(800);
        Assert.Equal("تنظیمات", app.Find("PageTitle").N());
        var lang = app.Rect("LanguageBox");
        Assert.True(lang.Left < app.Window.BoundingRectangle.Left + app.Window.BoundingRectangle.Width / 2, "right to left: the box is on the left");
        app.Shot("settings-fa-after-switch");

        // Back to the defaults and the tour again.
        app.Step("Occasions on, Iranian names again", "مناسبت‌ها روشن، نام‌های ایرانی");
        app.Click("OccasionsSwitch");
        app.Choose("NamesBox", 0);
        app.Step("Show the tour again", "نمایش دوباره‌ی راهنما");
        app.Mouse("TourAgain");
        app.Find("TourCount");
        App.Settle(1200);
        app.Shot("tour-again-fa");
    }

    static Gahshomar.Kit.Strings T(string lang) => lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;

    /// <summary>The system's Save As dialog: a top-level window with the file name box (1001).</summary>
    internal static AutomationElement? SaveAsDialog(App app)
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
