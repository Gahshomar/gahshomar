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
sealed class Board(string output) : Driver(output)
{
    // As in the app's manifest; the board names each widget so.
    const string Provider = "Gahshomar", DateName = "Persian date", CalendarName = "Persian calendar";

    /// <summary>What the widgets say today, in each language, from .NET's own calendars.</summary>
    sealed record Words(string Lang, string Persian, string Gregorian, string Today, string Previous, string Next, string New,
        string[] PersianMonths, string[] GregorianMonths, string[] Weekdays,
        string CaptionBoard, string CaptionMedium, string CaptionGregorian, string CaptionNext, string CaptionPrevious, string CaptionToday, string CaptionPersian, string CaptionMonths, string CaptionPick, string CaptionDay, string CaptionNew)
    {
        static readonly System.Globalization.PersianCalendar Calendar = new();
        // Read anew each time: the test goes over midnight at its end.
        static DateTime Now => DateTime.Today;
        static int Y => Calendar.GetYear(Now);
        static int M => Calendar.GetMonth(Now);
        static int D => Calendar.GetDayOfMonth(Now);

        string Num(int n) => Lang == "fa" ? string.Concat(n.ToString().Select(c => (char)('۰' + c - '0'))) : n.ToString();
        string GregorianTitle(DateTime d) => $"{GregorianMonths[d.Month - 1]} {Num(d.Year)} ⌄";
        public string Weekday => Weekdays[(int)Now.DayOfWeek];
        public string Day => Num(D);
        public string Month => PersianMonths[M - 1];
        public string Year => Num(Y);
        public string Date => $"{Num(D)} {PersianMonths[M - 1]} {Num(Y)}";
        /// <summary>The calendar widget's day, with its weekday, and the same day in the other calendar.</summary>
        public string Chosen => $"{Weekday} {Date}";
        public string ChosenGregorian => GregorianDate(Now);
        string GregorianDate(DateTime d) => Lang == "fa" ? $"{Num(d.Day)} {GregorianMonths[d.Month - 1]} {Num(d.Year)}" : $"{GregorianMonths[d.Month - 1]} {d.Day}, {d.Year}";
        // The month's name ends in the ⌄ that opens the twelve months; the date above it has none.
        public string Title => $"{PersianMonths[M - 1]} {Num(Y)} ⌄";
        public string GregorianBefore => GregorianTitle(FirstOfMonth.AddMonths(-1));
        public string GregorianNext => GregorianTitle(FirstOfMonth.AddMonths(1));
        public string GregorianToday => GregorianTitle(Now);
        static DateTime FirstOfMonth => new(Now.Year, Now.Month, 1);
        public string Picked => PersianMonths[M == 1 ? 1 : 0];
        public string PickedTitle => $"{Picked} {Num(Y)} ⌄";
        static int OtherDay => D == 10 ? 11 : 10;
        static DateTime OtherNow => Now.AddDays(OtherDay - D);
        public string Other => Num(OtherDay);
        public string OtherDate => $"{Weekdays[(int)OtherNow.DayOfWeek]} {Other} {PersianMonths[M - 1]} {Num(Y)}";
        public string OtherGregorian => GregorianDate(OtherNow);
    }

    static readonly Words En = new("en", "Persian", "Gregorian", "Today", "‹", "›", "New yearly event",
        ["Farvardin", "Ordibehesht", "Khordad", "Tir", "Mordad", "Shahrivar", "Mehr", "Aban", "Azar", "Dey", "Bahman", "Esfand"],
        ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"],
        ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"],
        "Gahshomar on the Widgets board", "The date widget in its medium size", "The other calendar", "The next month", "The month before", "Back to today", "The Persian calendar again",
        "The month’s name opens the twelve months", "Pick a month", "Click a day: it is at the top in both calendars", "New yearly event opens the app");
    static readonly Words Fa = new("fa", "شمسی", "میلادی", "امروز", "‹", "›", "رویداد سالانهٔ تازه",
        ["فروردین", "اردیبهشت", "خرداد", "تیر", "مرداد", "شهریور", "مهر", "آبان", "آذر", "دی", "بهمن", "اسفند"],
        ["ژانویه", "فوریه", "مارس", "آوریل", "مه", "ژوئن", "ژوئیه", "اوت", "سپتامبر", "اکتبر", "نوامبر", "دسامبر"],
        ["یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه", "شنبه"],
        "گاه‌شمار روی تختهٔ ابزارک‌های ویندوز", "ابزارک تاریخ در اندازهٔ متوسط", "تقویم دیگر", "ماه بعد", "ماه قبل", "بازگشت به امروز", "دوباره تقویم شمسی",
        "نام ماه، دوازده ماه را باز می‌کند", "برگزیدن ماه", "با کلیک روی یک روز، تاریخ آن در هر دو تقویم بالا می‌آید", "رویداد سالانهٔ تازه برنامه را باز می‌کند");

    public bool Run()
    {
        using var prompts = Ready();
        Theme.Set(dark: false);
        StartApp(En.Lang);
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
                StartApp(w.Lang);
                Open();
                Pictures(w, "dark");
                Buttons(w, null, "dark");
                NewEvent(w, "dark");
            });
            Try($"{w.Lang} app closed", () =>
            {
                // The board starts the app itself when it is closed.
                Close("Gahshomar");
                ChooseLanguage(w.Lang);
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

        // Last: it sets the computer's clock.
        NewDay(() =>
        {
            Try("over midnight", () => OverMidnight(En, closed: false));
            Try("over midnight, app closed", () => OverMidnight(Fa, closed: true));
        });

        return Passed();
    }

    /// <summary>The board is open and nobody touches it while the day changes (the running app tells it); or the app
    /// is ended just before, and the board is opened again after midnight, which starts the app.</summary>
    void OverMidnight(Words w, bool closed)
    {
        bool Both() => Has(Date, w.Date) && Has(Calendar, w.Chosen);
        var what = closed ? "app closed" : "app running";
        // The midnight after next, so that the clock only goes ahead, also late in the evening.
        var midnight = DateTime.UtcNow.Date.AddDays(2);
        RunnerClock.Set(midnight.AddHours(-1));
        StartApp(w.Lang);
        if (closed) ChooseLanguage(w.Lang);
        Open();
        Resize(DateName, "Medium");
        Check(Wait(Both), $"before midnight, {what}: both widgets say {w.Date}");
        RunnerClock.Set(midnight.AddSeconds(-30));
        if (closed) Close("Gahshomar");
        RunnerClock.WaitUntil(midnight.AddSeconds(-3));
        Console.WriteLine($"NEW DAY {what}, 3 s before midnight: the widgets {(Both() ? "say" : "do not say")} {w.Date}");
        RunnerClock.WaitUntil(midnight.AddSeconds(closed ? 5 : 0));
        if (closed) Open();
        var turned = Wait(Both, 45);
        Console.WriteLine($"NEW DAY {what}: {(turned ? "the new day" : "STALE, not the new day")} {(DateTime.UtcNow - midnight).TotalSeconds:0} s after midnight");
        Check(turned, $"after midnight, {what}: both widgets say {w.Date}");
        RunnerClock.MustGoOn();
        Stage($"midnight-{(closed ? "closed" : "running")}");
    }

    /// <summary>Every button of both widgets, on video.</summary>
    void Use(Words w)
    {
        StartApp(w.Lang);
        Open();
        using var film = new Film(Path.Combine(Output, $"widgets-{w.Lang}.mp4"), "1400:1080:0:0");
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
        Then(w.GregorianToday, "the other calendar");
        if (film is not null) Picture($"calendar-gregorian-{w.Lang}", Calendar);
        film?.Step(w.CaptionNext);
        ClickText(Calendar, w.Next);
        Then(w.GregorianNext, "next month");
        film?.Step(w.CaptionPrevious);
        ClickText(Calendar, w.Previous);
        Then(w.GregorianToday, "previous month");
        ClickText(Calendar, w.Previous);
        Then(w.GregorianBefore, "a month before");
        film?.Step(w.CaptionToday);
        ClickText(Calendar, w.Today, ControlType.Button);
        Then(w.GregorianToday, "today");
        film?.Step(w.CaptionPersian);
        ClickText(Calendar, w.Persian, ControlType.Button);
        Then(w.Title, "back to the Persian calendar");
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
        Then(w.OtherGregorian, "a clicked day in the other calendar");
        if (film is not null) Picture($"calendar-day-{w.Lang}", Calendar);
        film?.Step(w.CaptionToday);
        ClickText(Calendar, w.Today, ControlType.Button);
        Then(w.Chosen, "today after a clicked day");
        Then(w.ChosenGregorian, "today after a clicked day, in the other calendar");
    }

    void NewEvent(Words w, string when)
    {
        ClickText(Date, "+ " + w.New);
        Settle(5000);
        Stage($"{w.Lang}-new-event-{when}");
        Check(Desktop.FindAllChildren(cf => cf.ByClassName("WinUIDesktopWin32WindowClass")).Any(x => x.FindFirstDescendant(cf => cf.ByControlType(ControlType.Edit)) is not null),
            $"{w.Lang}, {when}: New yearly event opens the app's form");
    }

    /// <summary>The next thing in Coming up of the medium widget, in each language; null when there is none.</summary>
    readonly Dictionary<string, string?> next = [];

    void Small(Words w, string theme)
    {
        Check(Wait(() => new[] { w.Weekday, w.Day, w.Month, w.Year }.All(s => Has(Date, s)) && !Has(Date, "+ " + w.New)), $"{w.Lang} {theme}: the small date widget");
        if (next.GetValueOrDefault(w.Lang) is { } title) Check(Wait(() => Has(Date, title)), $"{w.Lang} {theme}: the small date widget shows {title}");
        NoName(DateName, $"{w.Lang} {theme}, small");
        MenuClear(DateName, $"{w.Lang} {theme}, small");
        Stage($"{w.Lang}-small-{theme}");
        Picture($"date-small-{w.Lang}-{theme}", Date);
    }

    /// <summary>The board writes no name on top of the widget (the card says so with an empty header).</summary>
    void NoName(string name, string what) =>
        Check(Card(name)?.FindFirstDescendant(cf => cf.ByName(name).And(cf.ByControlType(ControlType.Text))) is null, $"{what}: no name on top");

    /// <summary>No text of the widget is under the dots of its "…" menu (the middle of the button).</summary>
    void MenuClear(string name, string what)
    {
        var card = Card(name);
        if (card?.FindFirstDescendant(cf => cf.ByAutomationId("WidgetFrame_MoreButton")) is not { } more) { Check(false, $"{what}: the menu's button"); return; }
        var dots = more.BoundingRectangle;
        dots.Inflate(-dots.Width / 4, -dots.Height / 4);
        var under = card.FindAllDescendants(cf => cf.ByControlType(ControlType.Text))
            .Where(t => !string.IsNullOrWhiteSpace(t.Name) && t.BoundingRectangle.IntersectsWith(dots) && !more.BoundingRectangle.Contains(t.BoundingRectangle))
            .Select(t => $"{t.Name} {t.BoundingRectangle}").ToList();
        Check(under.Count == 0, $"{what}: no text under the menu {string.Join(" | ", under)}".TrimEnd());
    }

    void Pictures(Words w, string theme)
    {
        Check(Wait(() => Has(Date, w.Date) && Has(Date, w.Weekday) && Has(Date, "+ " + w.New) && Has(Calendar, w.Chosen) && Has(Calendar, w.ChosenGregorian)), $"{w.Lang} {theme}: both widgets say {w.Date}");
        NoName(DateName, $"{w.Lang} {theme}, medium");
        MenuClear(DateName, $"{w.Lang} {theme}, medium");
        NoName(CalendarName, $"{w.Lang} {theme}, large");
        MenuClear(CalendarName, $"{w.Lang} {theme}, large");
        next[w.Lang] = Names(Date).SkipWhile(s => s != "●").Skip(1).FirstOrDefault();
        Stage($"{w.Lang}-{theme}");
        Picture($"date-medium-{w.Lang}-{theme}", Date);
        Picture($"calendar-{w.Lang}-{theme}", Calendar);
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
            // A board that hangs hangs again when it is only opened again: its processes start afresh.
            foreach (var part in new[] { "Widgets", "WidgetBoard", "WidgetService" }) if (Close(part)) Console.WriteLine($"closed {part}");
            Wait(() => DashboardWindow() is null);
            Settle(5000);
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
        // Looked up anew each time: the dialog draws its list again while it loads.
        AutomationElement? Mine() => Dialog()?.FindFirstDescendant(cf => cf.ByName(Provider).And(cf.ByControlType(ControlType.ListItem)));
        bool Selected()
        {
            try { return Mine()?.Patterns.SelectionItem.PatternOrDefault?.IsSelected.ValueOrDefault == true; }
            catch (COMException) { return false; }
        }
        if (Wait(Mine, 30) is null) { Check(false, "Gahshomar is not in the Add widget dialog"); return false; }
        // While the dialog still loads, a click can be lost.
        for (var i = 0; i < 4 && !Selected(); i++)
        {
            Settle(1500);
            if (Mine() is { } mine) Press(mine, Provider);
            Settle(1500);
        }
        if (!Wait(Selected, 5)) { Check(false, "Gahshomar cannot be selected in the Add widget dialog"); return false; }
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

    void Expect(string text, string what, bool gone = false)
    {
        var ok = Retry.WhileFalse(() => Calendar is { } c && (gone ? Has(c, "‹") && !Has(c, text) : Has(c, text)), TimeSpan.FromSeconds(12), TimeSpan.FromMilliseconds(400)).Success;
        Check(ok, what);
        Settle(1200);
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
        Capture.Rectangle(card.BoundingRectangle).ToFile(Path.Combine(Output, $"widget-{name}.png"));
    }
}
