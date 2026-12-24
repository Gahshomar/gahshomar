using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Conditions;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.Tools;
using FlaUI.Core.WindowsAPI;
using FlaUI.UIA3;
using Application = FlaUI.Core.Application;

/// <summary>Pins Gahshomar's widgets to the Widgets board and uses them as a person would: every size,
/// button and language, light and dark, and the calendar's buttons with the app closed. Each stage is kept as
/// a picture and the UI Automation tree of the screen; the use in each language is filmed.</summary>
sealed class Board(string output) : IDisposable
{
    // As in the app's manifest; the board names each widget so.
    const string Provider = "Gahshomar", DateName = "Persian date", CalendarName = "Persian calendar";
    readonly UIA3Automation automation = new();
    readonly List<string> problems = [];
    AutomationElement Desktop => automation.GetDesktop();
    int stage;

    /// <summary>What the widgets say today, in each language, from .NET's own calendars.</summary>
    sealed record Words(string Lang, string Persian, string Gregorian, string Today, string Previous, string Next, string New,
        string[] PersianMonths, string[] GregorianMonths, string[] Weekdays,
        string CaptionBoard, string CaptionMedium, string CaptionGregorian, string CaptionNext, string CaptionPrevious, string CaptionToday, string CaptionPersian, string CaptionMonths, string CaptionPick, string CaptionDay, string CaptionNew)
    {
        static readonly System.Globalization.PersianCalendar Calendar = new();
        static readonly DateTime Now = DateTime.Today;
        static readonly int Y = Calendar.GetYear(Now), M = Calendar.GetMonth(Now), D = Calendar.GetDayOfMonth(Now);

        string Num(int n) => Lang == "fa" ? string.Concat(n.ToString().Select(c => (char)('۰' + c - '0'))) : n.ToString();
        string GregorianTitle(DateTime d) => $"{GregorianMonths[d.Month - 1]} {Num(d.Year)} ⌄";
        /// <summary>The Gregorian month in which the open Persian month starts: what the switch opens.</summary>
        static DateTime Opened => Calendar.ToDateTime(Y, M, 1, 0, 0, 0, 0);

        public string Weekday => Weekdays[(int)Now.DayOfWeek];
        public string Day => Num(D);
        public string MonthYear => $"{PersianMonths[M - 1]} {Num(Y)}";
        public string Date => $"{Num(D)} {PersianMonths[M - 1]} {Num(Y)}";
        // The month's name ends in the ⌄ that opens the twelve months; the date above it has none.
        public string Title => $"{PersianMonths[M - 1]} {Num(Y)} ⌄";
        public string GregorianOpened => GregorianTitle(Opened);
        public string GregorianBefore => GregorianTitle(Opened.AddMonths(-1));
        public string GregorianNext => GregorianTitle(Opened.AddMonths(1));
        public string GregorianToday => GregorianTitle(Now);
        /// <summary>The Persian month in which this Gregorian month starts: where the switch leads back to.</summary>
        public string Returned
        {
            get
            {
                var first = new DateTime(Now.Year, Now.Month, 1);
                return $"{PersianMonths[Calendar.GetMonth(first) - 1]} {Num(Calendar.GetYear(first))} ⌄";
            }
        }
        public string Picked => PersianMonths[M == 1 ? 1 : 0];
        public string PickedTitle => $"{Picked} {Num(Y)} ⌄";
        public string Other => Num(D == 10 ? 11 : 10);
        public string OtherDate => $"{Other} {PersianMonths[M - 1]} {Num(Y)}";
    }

    static readonly Words En = new("en", "Persian", "Gregorian", "Today", "‹", "›", "New yearly event",
        ["Farvardin", "Ordibehesht", "Khordad", "Tir", "Mordad", "Shahrivar", "Mehr", "Aban", "Azar", "Dey", "Bahman", "Esfand"],
        ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"],
        ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"],
        "Gahshomar on the Widgets board", "The date widget in its medium size", "The other calendar", "The next month", "The month before", "Back to today", "The Persian calendar again",
        "The month’s name opens the twelve months", "Pick a month", "Click a day: its Persian date is at the top", "New yearly event opens the app");
    static readonly Words Fa = new("fa", "شمسی", "میلادی", "امروز", "›", "‹", "رویداد سالانهٔ تازه",
        ["فروردین", "اردیبهشت", "خرداد", "تیر", "مرداد", "شهریور", "مهر", "آبان", "آذر", "دی", "بهمن", "اسفند"],
        ["ژانویه", "فوریه", "مارس", "آوریل", "مه", "ژوئن", "ژوئیه", "اوت", "سپتامبر", "اکتبر", "نوامبر", "دسامبر"],
        ["یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه", "شنبه"],
        "گاه‌شمار روی تختهٔ ابزارک‌های ویندوز", "ابزارک تاریخ در اندازهٔ متوسط", "تقویم دیگر", "ماه بعد", "ماه قبل", "بازگشت به امروز", "دوباره تقویم شمسی",
        "نام ماه، دوازده ماه را باز می‌کند", "برگزیدن ماه", "با کلیک روی یک روز، تاریخ شمسی آن بالا می‌آید", "رویداد سالانهٔ تازه برنامه را باز می‌کند");

    public bool Run()
    {
        Console.WriteLine($"screen {Screen.Largest()}");
        PastSignInPage();
        // The machine opens a prompt of its own (a Linux update) at any moment; taking the focus closes the board.
        using var prompts = new Timer(_ =>
        {
            foreach (var name in new[] { "wsl", "WindowsTerminal" })
                foreach (var p in Process.GetProcessesByName(name))
                    try { p.Kill(); Console.WriteLine($"closed {name}"); } catch (Exception) { }
        }, null, 0, 500);
        Theme.Set(dark: false);
        App(En);
        Open();
        Stage("board");
        if (Plus is null || Button("Install") is not null) { Console.WriteLine("the board, or its own parts, are missing"); return false; }
        RemoveOthers();
        Stage("empty");
        Pin();
        Stage("pinned");
        Check(Date is not null, "the date widget is on the board");
        Check(Calendar is not null, "the calendar widget is on the board");
        if (Date is null && Calendar is null) return false;
        Try("en light, small", () => { Resize(DateName, "Small"); Small(En, "light"); });
        Try("en light", () => Use(En));
        Try("fa light", () => Use(Fa));

        foreach (var w in new[] { Fa, En })
        {
            Try($"{w.Lang} dark", () =>
            {
                // Every button again.
                Theme.Set(dark: true);
                App(w);
                Open();
                Pictures(w, "dark");
                Buttons(w, null, "dark");
                NewEvent(w, "dark");
            });
            Try($"{w.Lang} app closed", () =>
            {
                // The board starts the app itself when it is closed.
                foreach (var p in Process.GetProcessesByName("Gahshomar")) { p.Kill(); p.WaitForExit(5000); }
                ChooseLanguage(w);
                Open();
                Buttons(w, null, "app closed");
                Check(Process.GetProcessesByName("Gahshomar").Length > 0, $"{w.Lang}: the board starts the closed app");
                Stage($"{w.Lang}-app-closed");
            });
            Try($"{w.Lang} small", () =>
            {
                Resize(DateName, "Small");
                Small(w, "dark");
                Theme.Set(dark: false);
                Open();
                Small(w, "light");
                Resize(DateName, "Medium");
            });
        }

        Try("previews, dark", () =>
        {
            Theme.Set(dark: true);
            Open();
            foreach (var name in new[] { DateName, CalendarName }) { Preview(name, "dark"); ClosePicker(); }
        });

        foreach (var p in problems) Console.WriteLine("PROBLEM " + p);
        return problems.Count == 0;
    }

    /// <summary>One part of the test; what stops it is a problem, and the next parts still run.</summary>
    void Try(string part, Action run)
    {
        Console.WriteLine($"-- {part}");
        try { run(); }
        catch (Exception e) { Console.WriteLine(e); Check(false, $"{part}: {e.Message}"); }
    }

    /// <summary>Every button of both widgets, on video.</summary>
    void Use(Words w)
    {
        App(w);
        Open();
        using var film = new Film(Path.Combine(output, $"widgets-{w.Lang}.mp4"));
        film.Step(w.CaptionBoard);
        Settle(3000);
        film.Step(w.CaptionMedium);
        Resize(DateName, "Medium");
        Pictures(w, "light");
        Buttons(w, film, "light");
        film.Step(w.CaptionNew);
        NewEvent(w, "light");
        Settle(1500);
    }

    /// <summary>Every button of the calendar widget, each checked by the month's name or the date at the top.</summary>
    void Buttons(Words w, Film? film, string when)
    {
        void Then(string text, string what) => Expect(text, $"{w.Lang}, {when}: {what}");
        Then(w.Title, "this month");
        film?.Step(w.CaptionGregorian);
        ClickText(Calendar, w.Gregorian, ControlType.Button);
        Then(w.GregorianOpened, "the other calendar");
        if (film is not null) Picture($"calendar-gregorian-{w.Lang}", Calendar);
        film?.Step(w.CaptionNext);
        ClickText(Calendar, w.Next);
        Then(w.GregorianNext, "next month");
        film?.Step(w.CaptionPrevious);
        ClickText(Calendar, w.Previous);
        Then(w.GregorianOpened, "previous month");
        ClickText(Calendar, w.Previous);
        Then(w.GregorianBefore, "a month before");
        film?.Step(w.CaptionToday);
        ClickText(Calendar, w.Today, ControlType.Button);
        Then(w.GregorianToday, "today");
        film?.Step(w.CaptionPersian);
        ClickText(Calendar, w.Persian, ControlType.Button);
        Then(w.Returned, "back to the Persian calendar");
        film?.Step(w.CaptionNext);
        ClickText(Calendar, w.Next);
        ClickText(Calendar, w.Next);
        Expect(w.Title, $"{w.Lang}, {when}: two months on", gone: true);
        film?.Step(w.CaptionToday);
        ClickText(Calendar, w.Today, ControlType.Button);
        Then(w.Title, "today in the Persian calendar");
        film?.Step(w.CaptionMonths);
        ClickText(Calendar, w.Title);
        Then(w.Picked, "the twelve months");
        if (film is not null) Picture($"calendar-months-{w.Lang}", Calendar);
        film?.Step(w.CaptionPick);
        ClickText(Calendar, w.Picked);
        Then(w.PickedTitle, "a picked month");
        film?.Step(w.CaptionToday);
        ClickText(Calendar, w.Today, ControlType.Button);
        Then(w.Title, "today after a picked month");
        film?.Step(w.CaptionDay);
        ClickText(Calendar, w.Other);
        Then(w.OtherDate, "a clicked day");
        if (film is not null) Picture($"calendar-day-{w.Lang}", Calendar);
        film?.Step(w.CaptionToday);
        ClickText(Calendar, w.Today, ControlType.Button);
        Then(w.Date, "today after a clicked day");
    }

    void NewEvent(Words w, string when)
    {
        ClickText(Date, "+ " + w.New);
        Settle(5000);
        Stage($"{w.Lang}-new-event-{when}");
        Check(Desktop.FindAllChildren(cf => cf.ByClassName("WinUIDesktopWin32WindowClass")).Any(x => x.FindFirstDescendant(cf => cf.ByControlType(ControlType.Edit)) is not null),
            $"{w.Lang}, {when}: New yearly event opens the app's form");
    }

    void Small(Words w, string theme)
    {
        Check(Wait(() => Has(Date, w.Day) && Has(Date, w.Weekday) && Has(Date, w.MonthYear) && !Has(Date, "+ " + w.New)), $"{w.Lang} {theme}: the small date widget");
        Stage($"{w.Lang}-small-{theme}");
        Picture($"date-small-{w.Lang}-{theme}", Date);
    }

    void Pictures(Words w, string theme)
    {
        Check(Wait(() => Has(Date, w.Date) && Has(Date, w.Weekday) && Has(Date, "+ " + w.New) && Has(Calendar, w.Date)), $"{w.Lang} {theme}: both widgets say {w.Date}");
        Stage($"{w.Lang}-{theme}");
        Picture($"date-medium-{w.Lang}-{theme}", Date);
        Picture($"calendar-{w.Lang}-{theme}", Calendar);
    }

    /// <summary>The app with its example events, out of the way.</summary>
    void App(Words w)
    {
        foreach (var p in Process.GetProcessesByName("Gahshomar")) { p.Kill(); p.WaitForExit(5000); }
        Application.LaunchStoreApp(Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")!, $"--reset --lang={w.Lang} --no-tour --demo");
        Settle(8000);
        // The app's window, and the console the machine's own agent runs in.
        foreach (var window in Desktop.FindAllChildren(cf => cf.ByClassName("WinUIDesktopWin32WindowClass").Or(cf.ByClassName("ConsoleWindowClass"))))
            try { window.Patterns.Window.PatternOrDefault?.SetWindowVisualState(WindowVisualState.Minimized); }
            catch (Exception e) { Console.WriteLine(e.Message); }
        Settle(1500);
    }

    /// <summary>What choosing the language in the app's settings saves; --lang lasts for one start.</summary>
    static void ChooseLanguage(Words w)
    {
        var package = Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")!.Split('!')[0];
        var file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages", package, "LocalState", "gahshomar.json");
        var data = System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(file))!;
        data["prefs.v1"] = $$"""{"lang":"{{w.Lang}}","week":{{(w == Fa ? 6 : 1)}}}""";
        File.WriteAllText(file, System.Text.Json.JsonSerializer.Serialize(data));
    }

    void Open()
    {
        if (DashboardWindow() is not null) { Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_W); Settle(2500); }
        for (var i = 0; i < 5; i++)
        {
            if (DashboardWindow() is null) Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_W);
            Retry.WhileNull(DashboardWindow, TimeSpan.FromSeconds(12));
            // On a fresh machine it shows a turning ring first, for a while.
            var clock = Stopwatch.StartNew();
            while (DashboardWindow() is not null && Plus is null && clock.Elapsed < TimeSpan.FromSeconds(100)) Settle(500);
            Settle(5000);
            if (Plus is not null) { Wait(() => Cards().Any(Drawn)); return; }
            Console.WriteLine(DashboardWindow() is null ? "the board is not open" : $"the board is still loading after {clock.Elapsed.TotalSeconds:0} s");
            Stage("not-loaded");
            if (DashboardWindow() is not null) { Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_W); Settle(2500); }
        }
    }

    /// <summary>Takes Windows' own widgets off, so that the pictures show ours.</summary>
    void RemoveOthers()
    {
        Wait(() => Cards().Count > 0, 30);
        Settle(3000);
        // How Windows' own widget takes a new size, to tell the board's ways from ours; it is no check.
        foreach (var size in new[] { "Medium", "Small", "Large" })
            if (Card("Weather") is { } weather)
            {
                var before = weather.BoundingRectangle.Height;
                var chosen = Menu(weather, size);
                Settle(2000);
                Console.WriteLine($"Weather {size}: menu {chosen}, height {before} to {Card("Weather")?.BoundingRectangle.Height}");
            }
        for (var i = 0; i < 12; i++)
        {
            var other = Cards().FirstOrDefault(c => c.Properties.Name.ValueOrDefault is not (DateName or CalendarName));
            if (other is null) return;
            if (!Menu(other, "Remove")) { Check(false, $"cannot take {other.Properties.Name.ValueOrDefault} off"); return; }
            Settle(1500);
        }
    }

    void Pin()
    {
        foreach (var name in new[] { DateName, CalendarName })
            for (var i = 0; i < 3 && Card(name) is null; i++)
            {
                if (!Preview(name, "light")) return;
                if (Dialog()?.FindFirstDescendant(cf => cf.ByName("Add widget").And(cf.ByControlType(ControlType.Button))) is { } add) Press(add, "Add widget");
                Wait(() => Card(name) is { } card && Drawn(card), 30);
                ClosePicker();
                Console.WriteLine($"on the board: {string.Join(", ", Cards().Select(c => c.Properties.Name.ValueOrDefault))}");
            }
    }

    /// <summary>Opens Windows' Add widget dialog at one of our widgets, and pictures it with the preview.</summary>
    bool Preview(string name, string theme)
    {
        if (Plus is not { } plus) { Check(false, "no Add Widgets button"); return false; }
        Press(plus, "Add Widgets");
        if (Wait(() => Dialog()?.FindFirstDescendant(cf => cf.ByName(Provider).And(cf.ByControlType(ControlType.ListItem))), 30) is not { } mine) { Check(false, "Gahshomar is not in the Add widget dialog"); return false; }
        // While the dialog still loads, a click can be lost.
        for (var i = 0; i < 4 && mine.Patterns.SelectionItem.PatternOrDefault?.IsSelected.ValueOrDefault != true; i++)
        {
            Settle(1500);
            Press(mine, Provider);
            Settle(1500);
        }
        if (mine.Patterns.SelectionItem.PatternOrDefault?.IsSelected.ValueOrDefault != true) { Check(false, "Gahshomar cannot be selected in the Add widget dialog"); return false; }
        Settle(3000);
        // Our widgets are pages in the dialog, in the order of the app's manifest.
        if (name == CalendarName)
        {
            if (Dialog()?.FindFirstDescendant(cf => cf.ByAutomationId("NextPageButton")) is not { } next) { Check(false, "no second page in the Add widget dialog"); return false; }
            Press(next, "Next Page");
            Settle(2500);
        }
        Picture($"add-{(name == DateName ? "date" : "calendar")}-{theme}", Dialog());
        return true;
    }

    void ClosePicker()
    {
        if (Dialog()?.FindFirstDescendant(cf => cf.ByAutomationId("Close")) is { } close) { Press(close, "Close"); Settle(1500); }
    }

    // The board's sizes: a small widget is 146 high, a medium one 304, a large one 462.
    static readonly Dictionary<string, int> Heights = new() { ["Small"] = 146, ["Medium"] = 304, ["Large"] = 462 };

    void Resize(string widget, string size)
    {
        bool Is() => Card(widget) is { } c && Math.Abs(c.BoundingRectangle.Height - Heights[size]) < 40;
        if (Is()) return;
        var pressed = Menu(Card(widget), size);
        Check(pressed && Wait(Is, 10), $"{widget} changes to {size}");
        Settle(2000);
    }

    /// <summary>What the open "More options" menu offers.</summary>
    List<AutomationElement> Entries() => Desktop.FindAllChildren().Where(w => w.Properties.ClassName.ValueOrDefault is not ("Progman" or "Shell_TrayWnd"))
        .SelectMany(w => { try { return w.FindAllDescendants(cf => cf.ByControlType(ControlType.MenuItem)); } catch (Exception) { return []; } }).ToList();
    AutomationElement? Entry(string name) => Entries().FirstOrDefault(m => m.Properties.Name.ValueOrDefault == name);

    /// <summary>Chooses an entry of a widget's "More options" menu, with the mouse; if the menu stays open, by other ways a person has.</summary>
    bool Menu(AutomationElement? card, string name)
    {
        if (card?.FindFirstDescendant(cf => cf.ByAutomationId("WidgetFrame_MoreButton")) is not { } more) return false;
        Press(more, "More options");
        if (Wait(() => Entry(name)) is not { } entry)
        {
            Console.WriteLine($"menu: {string.Join(" | ", Entries().Select(m => m.Properties.Name.ValueOrDefault))}");
            Stage("menu");
            Keyboard.Type(VirtualKeyShort.ESCAPE);
            return false;
        }
        Settle(1000);
        var r = entry.BoundingRectangle;
        void Click(int x)
        {
            var at = new Point(r.X + x, r.Y + r.Height / 2);
            Mouse.MoveTo(at);
            Settle(500);
            var under = automation.FromPoint(at);
            Console.WriteLine($"under the mouse: {under?.Properties.ControlType.ValueOrDefault} {under?.Properties.Name.ValueOrDefault}");
            Mouse.Down(MouseButton.Left);
            Settle(80);
            Mouse.Up(MouseButton.Left);
        }
        var ways = new (string Way, Action Do)[]
        {
            ("mouse", () => Click(60)),
            ("a second click", () => { Mouse.MoveTo(new Point(1500, 900)); Settle(1000); Click(100); }),
            ("keyboard", () => { entry.Focus(); Settle(300); Keyboard.Type(VirtualKeyShort.ENTER); }),
            ("toggle", () => entry.Patterns.Toggle.PatternOrDefault?.Toggle()),
        };
        foreach (var (way, choose) in ways)
        {
            try { choose(); } catch (Exception e) { Console.WriteLine(e.Message); }
            if (Wait(() => Entry(name) is null, 4)) { Console.WriteLine($"{name}: chosen by {way}"); return true; }
            Console.WriteLine($"{name}: the menu stays open after {way}");
        }
        Stage("menu-stays");
        Keyboard.Type(VirtualKeyShort.ESCAPE);
        Settle(1000);
        return false;
    }

    /// <summary>The board's Add Widgets button, there once the board has loaded.</summary>
    AutomationElement? Plus => DashboardWindow()?.FindFirstDescendant(cf => cf.ByAutomationId("WidgetPickerButton"));

    static T? Wait<T>(Func<T?> get, int seconds = 15) where T : class => Retry.WhileNull(get, TimeSpan.FromSeconds(seconds), TimeSpan.FromMilliseconds(400)).Result;
    static bool Wait(Func<bool> done, int seconds = 15) => Retry.WhileFalse(done, TimeSpan.FromSeconds(seconds), TimeSpan.FromMilliseconds(400)).Success;

    AutomationElement? DashboardWindow() => Desktop.FindFirstChild(cf => cf.ByClassName("WindowsDashboard"));
    AutomationElement? Dialog() => DashboardWindow()?.FindFirstDescendant(cf => cf.ByName("Add widget").And(cf.ByControlType(ControlType.Window)));
    AutomationElement? Button(string name) => DashboardWindow()?.FindFirstDescendant(cf => cf.ByControlType(ControlType.Button).And(cf.ByName(name)));

    /// <summary>The widgets on the board.</summary>
    List<AutomationElement> Cards() => DashboardWindow()?.FindAllDescendants(cf => cf.ByAutomationId("RootGrid").And(cf.ByControlType(ControlType.Group))).ToList() ?? [];
    /// <summary>Whether a widget shows more than its own name yet.</summary>
    static bool Drawn(AutomationElement c)
    {
        try { return c.FindAllDescendants(cf => cf.ByControlType(ControlType.Text)).Length > 2; }
        catch (System.Runtime.InteropServices.COMException) { return false; }
    }

    AutomationElement? Card(string name) => Cards().FirstOrDefault(c => c.Properties.Name.ValueOrDefault == name);
    AutomationElement? Calendar => Card(CalendarName);
    AutomationElement? Date => Card(DateName);

    /// <summary>Whether the widget holds this text, whole (writing-direction marks aside).</summary>
    static bool Has(AutomationElement? card, string text)
    {
        try { return card?.FindAllDescendants().Any(e => Plain(e.Properties.Name.ValueOrDefault) == text) == true; }
        catch (System.Runtime.InteropServices.COMException) { return false; } // it was drawn anew meanwhile
    }

    static string Plain(string? name) => string.Concat((name ?? "").Where(c => c is not ('\u200e' or '\u200f' or (>= '\u202a' and <= '\u202e') or (>= '\u2066' and <= '\u2069')))).Trim();

    void Expect(string text, string what, bool gone = false)
    {
        var ok = Retry.WhileFalse(() => Calendar is { } c && (gone ? Has(c, "‹") && !Has(c, text) : Has(c, text)), TimeSpan.FromSeconds(12), TimeSpan.FromMilliseconds(400)).Success;
        Check(ok, what);
        Settle(1200);
    }

    void Check(bool ok, string what)
    {
        Console.WriteLine($"{(ok ? "ok  " : "FAIL")} {what}");
        if (ok) return;
        problems.Add(what);
        Stage("failed");
    }

    /// <summary>A mouse click on a text or button of a widget (a day, a month, an arrow).</summary>
    void ClickText(AutomationElement? card, string text, ControlType? type = null)
    {
        var e = card?.FindAllDescendants(cf => type is { } t ? cf.ByName(text).And(cf.ByControlType(t)) : cf.ByName(text))
            .LastOrDefault(x => x.BoundingRectangle.Width > 0)
            ?? card?.FindFirstDescendant(cf => cf.ByName(text, PropertyConditionFlags.MatchSubstring));
        if (e is null) { Check(false, $"no {text} to press"); return; }
        var r = e.BoundingRectangle;
        Console.WriteLine($"press {text} {r}");
        Mouse.MoveTo(new Point(r.X + r.Width / 2, r.Y + r.Height / 2));
        Settle(500);
        Mouse.Click();
        Settle(700);
    }

    void Picture(string name, AutomationElement? card)
    {
        if (card is null) { Check(false, $"no widget for the picture {name}"); return; }
        Mouse.MoveTo(new Point(1500, 900));
        Settle(700);
        Capture.Rectangle(card.BoundingRectangle).ToFile(Path.Combine(output, $"widget-{name}.png"));
    }

    static void Press(AutomationElement e, string what)
    {
        Console.WriteLine($"press {what}: {e.Properties.Name.ValueOrDefault} {e.Properties.BoundingRectangle.ValueOrDefault}");
        try { e.Click(moveMouse: true); }
        catch (Exception x)
        {
            Console.WriteLine(x.Message);
            if (e.Patterns.Invoke.IsSupported) e.Patterns.Invoke.Pattern.Invoke();
        }
    }

    /// <summary>"Choose privacy settings for your device", on a machine nobody has signed in to.</summary>
    void PastSignInPage()
    {
        var end = DateTime.Now.AddMinutes(3);
        var tries = 0;
        for (var quiet = 0; quiet < 3 && DateTime.Now < end;)
        {
            var page = Desktop.FindFirstChild(cf => cf.ByClassName("UserOOBEWindowClass"));
            var button = Desktop.FindAllChildren(cf => cf.ByClassName("Windows.UI.Core.CoreWindow"))
                .Select(w => w.FindFirstDescendant(cf => cf.ByAutomationId("OobeSettingsAcceptButton"))).FirstOrDefault(b => b is not null);
            try { if (button is not null) { if (tries++ % 2 == 0) button.AsButton().Invoke(); else button.Click(moveMouse: true); } }
            catch (Exception) { }
            quiet = page is null && button is null && Desktop.FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd")) is not null ? quiet + 1 : 0;
            Settle(1500);
        }
    }

    void Stage(string name)
    {
        var file = Path.Combine(output, $"{++stage:00}-{name}");
        Console.WriteLine($"== {Path.GetFileName(file)}");
        try { Capture.Screen().ToFile(file + ".png"); } catch (Exception e) { Console.WriteLine(e.Message); }
        var lines = new List<string>();
        void Walk(AutomationElement e, int depth)
        {
            if (depth > 40 || lines.Count > 4000) return;
            try { lines.Add($"{new string(' ', depth * 2)}{e.Properties.ControlType.ValueOrDefault} id='{e.Properties.AutomationId.ValueOrDefault}' name='{e.Properties.Name.ValueOrDefault}' class='{e.Properties.ClassName.ValueOrDefault}' {e.Properties.BoundingRectangle.ValueOrDefault}"); }
            catch (Exception x) { lines.Add(x.Message); return; }
            var walker = automation.TreeWalkerFactory.GetRawViewWalker();
            for (var c = walker.GetFirstChild(e); c is not null; c = walker.GetNextSibling(c)) Walk(c, depth + 1);
        }
        try { Walk(Desktop, 0); } catch (Exception e) { lines.Add(e.Message); }
        File.WriteAllLines(file + ".txt", lines);
    }

    static void Settle(int ms) => Thread.Sleep(ms);

    public void Dispose() => automation.Dispose();
}

/// <summary>Films the screen with ffmpeg; the captions' times are kept beside it for qa/caption_video.py.</summary>
sealed class Film : IDisposable
{
    readonly Process ffmpeg;
    readonly Stopwatch clock = Stopwatch.StartNew();
    readonly string path;
    readonly List<object> steps = [];

    public Film(string path)
    {
        this.path = path;
        ffmpeg = Process.Start(new ProcessStartInfo("ffmpeg",
            $"-hide_banner -loglevel error -y -f gdigrab -framerate 15 -draw_mouse 1 -i desktop -vf crop=1400:1080:0:0 -c:v libx264 -preset veryfast -pix_fmt yuv420p -crf 25 \"{path}\"")
        { RedirectStandardInput = true, UseShellExecute = false })!;
    }

    public void Step(string text) => steps.Add(new { t = Math.Round(clock.Elapsed.TotalSeconds, 2), text });

    public void Dispose()
    {
        ffmpeg.StandardInput.Write('q');
        ffmpeg.StandardInput.Flush();
        if (!ffmpeg.WaitForExit(20000)) ffmpeg.Kill();
        File.WriteAllText(Path.ChangeExtension(path, ".steps.json"), System.Text.Json.JsonSerializer.Serialize(steps));
    }
}

/// <summary>Windows' light or dark mode, told to every window as Settings does.</summary>
static class Theme
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr SendMessageTimeoutW(IntPtr window, uint message, IntPtr w, string l, uint flags, uint timeout, out IntPtr result);

    public static void Set(bool dark)
    {
        using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
            foreach (var name in new[] { "AppsUseLightTheme", "SystemUsesLightTheme" }) k.SetValue(name, dark ? 0 : 1, Microsoft.Win32.RegistryValueKind.DWord);
        SendMessageTimeoutW(0xFFFF, 0x1A /* WM_SETTINGCHANGE */, 0, "ImmersiveColorSet", 2, 3000, out _);
        Thread.Sleep(3000);
    }
}

/// <summary>The runner's screen is 1024×768, too low for a large widget: the largest mode up to 1920×1200.</summary>
static class Screen
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Mode
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
        public short Spec, Driver, Size, Extra;
        public int Fields, X, Y, Orientation, Output;
        public short Color, Duplex, YRes, TT, Collate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Form;
        public short LogPixels;
        public int Bits, Width, Height, Flags, Frequency, Icm, IcmIntent, Media, Dither, R1, R2, PanX, PanY;
    }

    [DllImport("user32.dll", EntryPoint = "EnumDisplaySettingsW", CharSet = CharSet.Unicode)] static extern bool Enum(string? device, int n, ref Mode mode);
    [DllImport("user32.dll", EntryPoint = "ChangeDisplaySettingsW", CharSet = CharSet.Unicode)] static extern int Change(ref Mode mode, int flags);

    public static string Largest()
    {
        var best = new Mode();
        for (var i = 0; ; i++)
        {
            var m = new Mode { Size = (short)Marshal.SizeOf<Mode>() };
            if (!Enum(null, i, ref m)) break;
            if (m.Width <= 1920 && m.Height <= 1200 && m.Bits == 32 && m.Width * m.Height > best.Width * best.Height) best = m;
        }
        return best.Width == 0 ? "has no modes" : $"{best.Width}x{best.Height}: {Change(ref best, 0)}";
    }
}
