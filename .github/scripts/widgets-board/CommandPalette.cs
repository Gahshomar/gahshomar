using System.Diagnostics;
using System.Drawing;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.WindowsAPI;
using Application = FlaUI.Core.Application;

/// <summary>Uses Gahshomar in the PowerToys Command Palette as a person would: a name typed on the
/// palette's first page, then Gahshomar's own page (today, a search, a typed date, nothing found) and
/// a result opened in the app, in both languages, light and dark, and with the app closed. The app is
/// told it is 18 December 2026, the day of the mockups; the use in each language is filmed.</summary>
sealed class CommandPalette(string output) : Driver(output)
{
    const string Palette = "Microsoft.CmdPal.UI", Day = "--today=2026-12-18";

    sealed record Words(string Lang, string App, string Today, string TodayDate, string[] Upcoming,
        string Yalda, string YaldaName, string YaldaDate, string YaldaTag, string[] YaldaDetails,
        string Typed, string TypedName, string Nothing, string NothingFound, string Opened, string OpenIn,
        string CaptionFirst, string CaptionApp, string CaptionSearch, string CaptionDate, string CaptionOpen);

    static readonly Words En = new("en", "Gahshomar", "Today", "Friday 27 Azar 1405", ["Sara’s birthday", "Tomorrow", "Yalda night", "in 3 days"],
        "yalda", "Yalda night", "Monday 30 Azar 1405", "in 3 days", ["Date", "Kind", "Occasion"],
        "1406/1/1", "Sunday March 21, 2027", "zzzz", "Nothing found", "December 21, 2026", "Open in Gahshomar",
        "Type Gahshomar in the Command Palette", "Gahshomar’s page: today, and what is coming up", "Search events and occasions", "Type a date to see it in the other calendar", "Enter opens the day in Gahshomar");
    static readonly Words Fa = new("fa", "گاه‌شمار", "امروز", "جمعه ۲۷ آذر ۱۴۰۵", ["تولد سارا", "فردا", "شب یلدا", "۳ روز دیگر"],
        "یلدا", "شب یلدا", "دوشنبه ۳۰ آذر ۱۴۰۵", "۳ روز دیگر", ["تاریخ", "نوع", "مناسبت"],
        "2027/3/21", "یکشنبه ۱ فروردین ۱۴۰۶", "zzzz", "چیزی پیدا نشد", "۳۰ آذر ۱۴۰۵", "باز کردن در گاه‌شمار",
        "«گاه‌شمار» را در پالت فرمان بنویسید", "صفحهٔ گاه‌شمار: امروز و آنچه در پیش است", "جست‌وجوی رویدادها و مناسبت‌ها", "تاریخی بنویسید تا در تقویم دیگر ببینید", "با Enter همان روز در گاه‌شمار باز می‌شود");

    public bool Run()
    {
        using var prompts = Ready();
        Theme.Set(dark: false);
        StartApp(En.Lang, Day);
        Open();
        Stage("palette");
        if (!InFront()) { Check(false, "the Command Palette opens"); return Passed(); }
        foreach (var w in new[] { En, Fa })
            Try($"{w.Lang} light", () =>
            {
                Fresh(w);
                // Without the taskbar's clock, which has the real day.
                using var film = new Film(Path.Combine(Output, $"palette-{w.Lang}.mp4"), "1680:1080:0:0");
                Use(w, "light", film);
                Settle(2000);
            });
        foreach (var w in new[] { Fa, En })
            Try($"{w.Lang} dark", () => { Theme.Set(dark: true); Fresh(w); Use(w, "dark", null); });
        foreach (var w in new[] { En, Fa })
            Try($"{w.Lang} app closed", () =>
            {
                // The palette starts the app itself, without a window, on the real day.
                Close(Palette);
                Close("Gahshomar");
                ChooseLanguage(w.Lang);
                Open();
                Check(Wait(() => Process.GetProcessesByName("Gahshomar").Length > 0, 40), $"{w.Lang}: the palette starts the closed app");
                Check(Desktop.FindFirstChild(cf => cf.ByClassName("WinUIDesktopWin32WindowClass").And(cf.ByName(w.App))) is null, $"{w.Lang}: without a window");
                Type(w.Yalda);
                Check(Wait(() => OnFirstPage(w.YaldaName), 30), $"{w.Lang}, app closed: finds {w.YaldaName}");
                Picture($"closed-{w.Lang}");
            });
        // Last: it sets the computer's clock.
        NewDay(() =>
        {
            Try("over midnight", () => OverMidnight(En, closed: false));
            Try("over midnight, app closed", () => OverMidnight(Fa, closed: true));
        });
        return Passed();
    }

    /// <summary>The palette stays as it is, on Gahshomar's entry, while the day changes; or it and the app are ended
    /// just before, and the palette is opened again after midnight, which starts the app.</summary>
    void OverMidnight(Words w, bool closed)
    {
        string Says(DateTime d) => $"{DayWords.Weekday(w.Lang, d)} {DayWords.Persian(w.Lang, d)}";
        bool Entry(DateTime d) => Rows().Any(r => Has(r, Says(d)));
        var what = closed ? "app closed" : "app running";
        // The midnight after next, so that the clock only goes ahead, also late in the evening.
        var midnight = DateTime.UtcNow.Date.AddDays(2);
        RunnerClock.Set(midnight.AddHours(-1));
        Close(Palette);
        StartApp(w.Lang);
        if (closed) ChooseLanguage(w.Lang);
        Open();
        Type(w.App);
        Check(Wait(() => Entry(midnight.AddDays(-1))), $"before midnight, {what}: the entry says {Says(midnight.AddDays(-1))}");
        RunnerClock.Set(midnight.AddSeconds(-30));
        if (closed) { Close(Palette); Close("Gahshomar"); }
        RunnerClock.WaitUntil(midnight.AddSeconds(closed ? 5 : 0));
        if (closed) { Open(); Type(w.App); }
        var turned = Wait(() => Entry(midnight), 45);
        Console.WriteLine($"NEW DAY {what}: {(turned ? "the new day" : "STALE, not the new day")} {(DateTime.UtcNow - midnight).TotalSeconds:0} s after midnight");
        Check(turned, $"after midnight, {what}: the entry says {Says(midnight)}");
        RunnerClock.MustGoOn();
        Picture($"midnight-{(closed ? "closed" : "running")}");
    }

    void Use(Words w, string theme, Film? film)
    {
        void Then(bool ok, string what) => Check(ok, $"{w.Lang} {theme}: {what}");
        if (film is null)
        {
            Type(w.Yalda);
            Then(Wait(() => OnFirstPage(w.YaldaName)), $"“{w.Yalda}” on the first page finds {w.YaldaName}");
            Settle(1500);
            Picture($"first-{w.Lang}-{theme}");
        }

        film?.Step(w.CaptionFirst);
        Settle(film is null ? 0 : 2000);
        Type(w.App);
        // Windows' own entry for the app has the same name; ours says today's date.
        var ours = Wait(() => Rows().FirstOrDefault(r => Has(r, w.TodayDate)));
        Then(ours is not null, $"the entry {w.App} with {w.TodayDate}");
        Settle(1000);
        Picture($"entry-{w.Lang}-{theme}");
        if (ours is null) return;
        film?.Step(w.CaptionApp);
        Activate(ours);
        Then(Wait(() => Row(w.Today) is not null && w.Upcoming.All(t => Has(Window(), t))), "the page: today, and what is coming up");
        Settle(2500);
        Picture($"today-{w.Lang}-{theme}");

        film?.Step(w.CaptionSearch);
        Type(w.Yalda);
        Then(Wait(() => Rows().Count == 1 && Row(w.YaldaName) is { } r && Has(r, w.YaldaDate) && Has(r, w.YaldaTag)), $"“{w.Yalda}” finds {w.YaldaName}, {w.YaldaDate}, {w.YaldaTag}");
        Then(Wait(() => w.YaldaDetails.All(t => Has(Window(), t))), "its details beside it");
        Then(Has(Window(), w.OpenIn), $"the button {w.OpenIn}");
        Settle(2500);
        Picture($"search-{w.Lang}-{theme}");

        film?.Step(w.CaptionDate);
        Type(w.Typed);
        Then(Wait(() => Row(w.TypedName) is not null), $"{w.Typed} is {w.TypedName}");
        Settle(2500);
        Picture($"date-{w.Lang}-{theme}");
        if (film is null)
        {
            Type(w.Nothing);
            Then(Wait(() => Has(Window(), w.NothingFound)), w.NothingFound);
            Picture($"nothing-{w.Lang}-{theme}");
        }

        film?.Step(w.CaptionOpen);
        Type(w.Yalda);
        Wait(() => Row(w.YaldaName) is not null);
        Settle(1500);
        Then(InFront(), "the palette is still in front");
        Keyboard.Type(VirtualKeyShort.ENTER);
        Then(Wait(() => AppWindow() is { } a && Has(a, w.Opened)), $"Enter opens the app on {w.Opened}");
        Settle(2000);
        Then(AppWindow()?.Properties.NativeWindowHandle.ValueOrDefault == GetForegroundWindow(), "the app is in front");
        Stage($"opened-{w.Lang}-{theme}");
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);

    /// <summary>The app on the mockups' day and a palette that knows only it.</summary>
    void Fresh(Words w)
    {
        Close(Palette);
        StartApp(w.Lang, Day);
        Open();
        Settle(3000);
    }

    void Open()
    {
        for (var i = 0; i < 5 && !InFront(); i++)
        {
            // Windows opens its Start menu by itself on a new machine; it stays above the palette and takes the typing.
            var front = FrontProcess();
            Console.WriteLine($"in front: {front}");
            if (front is "StartMenuExperienceHost" or "SearchHost" or "ShellExperienceHost") { Keyboard.Type(VirtualKeyShort.ESCAPE); Settle(1500); }
            Application.LaunchStoreApp("Microsoft.CommandPalette_8wekyb3d8bbwe!App");
            Wait(InFront, 25);
        }
        Settle(4000);
    }

    /// <summary>What is typed now goes to the palette.</summary>
    bool InFront() => Box() is not null && FrontProcess() == Palette;

    static string FrontProcess()
    {
        GetWindowThreadProcessId(GetForegroundWindow(), out var id);
        try { return Process.GetProcessById((int)id).ProcessName; } catch (Exception e) when (e is ArgumentException or InvalidOperationException) { return ""; }
    }

    /// <summary>Puts this in the search box in place of what is there.</summary>
    void Type(string text)
    {
        if (!InFront()) Open();
        if (!InFront() || Box() is not { } box) { Check(false, $"the palette is in front to type “{text}”, not {FrontProcess()}"); return; }
        box.Focus();
        Keyboard.TypeSimultaneously(VirtualKeyShort.CONTROL, VirtualKeyShort.KEY_A);
        Settle(300);
        foreach (var c in text) { Keyboard.Type(c); Settle(90); }
        Settle(1200);
    }

    void Activate(AutomationElement row)
    {
        var r = row.BoundingRectangle;
        Mouse.MoveTo(new Point(r.X + r.Width / 2, r.Y + r.Height / 2));
        Settle(400);
        Mouse.DoubleClick();
        Settle(1500);
    }

    /// <summary>The palette's window; closed, it stays there without its search box on the screen.</summary>
    AutomationElement? Window()
    {
        var ids = Process.GetProcessesByName(Palette).Select(p => p.Id).ToHashSet();
        return Desktop.FindAllChildren().Where(w => ids.Contains(w.Properties.ProcessId.ValueOrDefault))
            .FirstOrDefault(w => w.FindFirstDescendant(cf => cf.ByAutomationId("MainSearchBox")) is not null);
    }

    AutomationElement? Box() => Window()?.FindFirstDescendant(cf => cf.ByAutomationId("MainSearchBox")) is { } b
        && b.Properties.IsOffscreen.ValueOrDefault == false && b.BoundingRectangle.Width > 0 ? b : null;

    List<AutomationElement> Rows() => Window()?.FindAllDescendants(cf => cf.ByControlType(ControlType.ListItem))
        .Where(r => r.BoundingRectangle.Height > 0 && r.FindAllDescendants().Length > 1).ToList() ?? [];

    /// <summary>The palette puts other apps' results below its own, often past the visible part of the list.</summary>
    bool OnFirstPage(string title)
    {
        if (Row(title) is { } seen && !seen.Properties.IsOffscreen.ValueOrDefault) return true;
        var row = Window()?.FindAllDescendants(cf => cf.ByControlType(ControlType.ListItem)).FirstOrDefault(r => Has(r, title) || Plain(r.Properties.Name.ValueOrDefault) == title);
        try { row?.Patterns.ScrollItem.PatternOrDefault?.ScrollIntoView(); }
        catch (System.Runtime.InteropServices.COMException e) { Console.WriteLine(e.Message); }
        return false;
    }

    AutomationElement? Row(string title) => Rows().FirstOrDefault(r => Has(r, title));

    AutomationElement? AppWindow()
    {
        var ids = Process.GetProcessesByName("Gahshomar").Select(p => p.Id).ToHashSet();
        return Desktop.FindAllChildren(cf => cf.ByClassName("WinUIDesktopWin32WindowClass")).FirstOrDefault(x => ids.Contains(x.Properties.ProcessId.ValueOrDefault) && x.BoundingRectangle.Width > 200);
    }

    void Picture(string name)
    {
        if (Window() is not { } window) { Check(false, $"no palette for the picture {name}"); return; }
        Capture.Rectangle(window.BoundingRectangle).ToFile(Path.Combine(Output, $"palette-{name}.png"));
        try
        {
            Console.WriteLine($"{name}: {string.Join(" | ", Rows().Select(r => Plain(r.Properties.Name.ValueOrDefault)))}");
        }
        catch (System.Runtime.InteropServices.COMException e) { Console.WriteLine($"{name}: {e.Message}"); } // drawn anew meanwhile
    }
}
