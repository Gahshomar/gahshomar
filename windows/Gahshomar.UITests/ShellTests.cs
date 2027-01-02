using System.Drawing;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.Tools;

namespace Gahshomar.UITests;

/// <summary>Pictures of the app where Windows draws it: its icon in the notification area, its
/// taskbar button with today's Persian day on it, and its Jump List.</summary>
public class ShellTests
{
    [Theory, InlineData("fa", "light"), InlineData("en", "light"), InlineData("fa", "dark"), InlineData("en", "dark")]
    public void Taskbar(string lang, string theme)
    {
        // Windows' own mode (Settings, Personalization, Colors): the taskbar and the icons drawn for it.
        using var mode = new WindowsMode(dark: theme == "dark");
        // Today is the machine's today: the pictures show Windows' own clock beside the app.
        using var app = new App(lang, theme, pins: ScreenTests.Pins, today: DateTime.Now.ToString("yyyy-MM-dd"));
        var tag = theme == "dark" ? $"{lang}-dark" : lang;
        var name = lang == "fa" ? Gahshomar.Kit.Strings.Fa.App : Gahshomar.Kit.Strings.En.App;
        // The badge and the Jump List are made after start.
        App.Settle(2500);
        var desktop = app.Automation.GetDesktop();
        var bar = desktop.FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd"));
        Assert.NotNull(bar);
        var screen = bar.BoundingRectangle;

        // The taskbar button, its badge drawn over the app icon, four times as big.
        var button = Retry.WhileNull(() => bar.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
            .FirstOrDefault(b => b.N().StartsWith("Gahshomar") || b.N().StartsWith(name)), TimeSpan.FromSeconds(10)).Result;
        Assert.True(button is not null, "no taskbar button for the app");
        var around = Rectangle.Inflate(button!.BoundingRectangle, 12, 0);
        Zoomed(around, 4, Path.Combine(App.Shots, $"shell-taskbar-{tag}.png"));

        // The notification area: the icon is either on the taskbar or under "Show hidden icons".
        var icon = TrayButton(bar, name);
        AutomationElement? overflow = null;
        if (icon is null)
        {
            var chevron = bar.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
                .FirstOrDefault(b => b.Properties.AutomationId.ValueOrDefault == "SystemTrayIcon" || b.N().Contains("hidden icons"));
            Assert.True(chevron is not null, "no Show hidden icons button");
            chevron!.Click();
            App.Settle(800);
            overflow = Retry.WhileNull(() => desktop.FindAllChildren()
                .FirstOrDefault(w => TrayButton(w, name) is not null), TimeSpan.FromSeconds(5)).Result;
            Assert.True(overflow is not null, "the app's icon is in neither the taskbar nor the hidden icons");
            icon = TrayButton(overflow!, name);
        }
        Assert.False(string.IsNullOrEmpty(icon!.N()));
        // The icon where it sits, three times as big, then the corner with its flyout open.
        Mouse.MoveTo(new Point(screen.Left + screen.Width / 2, screen.Top - 300));
        App.Settle(600);
        var place = overflow?.BoundingRectangle ?? Rectangle.Inflate(icon.BoundingRectangle, 60, 8);
        Zoomed(Rectangle.Inflate(place, 8, 8), 3, Path.Combine(App.Shots, $"shell-tray-icon-{tag}.png"));
        Zoomed(Rectangle.Inflate(icon.BoundingRectangle, 2, 2), 8, Path.Combine(App.Shots, $"shell-tray-icon-only-{tag}.png"));
        icon.Click();
        // The flyout opens over the corner, above the icon; the pointer goes away from its tooltip.
        Mouse.MoveTo(new Point(screen.Left + 200, screen.Top - 300));
        App.Settle(1200);
        var corner = new Rectangle(screen.Right - 560, screen.Top - 620, 560, 620 + screen.Height);
        Capture.Rectangle(corner).ToFile(Path.Combine(App.Shots, $"shell-tray-{tag}.png"));
        Keyboard.Type(FlaUI.Core.WindowsAPI.VirtualKeyShort.ESCAPE);
        App.Settle(600);

        // The Jump List: right-click the taskbar button.
        button.RightClick();
        App.Settle(1500);
        var list = new Rectangle(Math.Max(0, around.Left - 220), screen.Top - 560, 700, 560 + screen.Height);
        Capture.Rectangle(list).ToFile(Path.Combine(App.Shots, $"shell-jumplist-{tag}.png"));
        var pinned = desktop.FindFirstDescendant(cf => cf.ByName(lang == "fa" ? Gahshomar.Kit.Strings.Fa.PinnedJump : Gahshomar.Kit.Strings.En.PinnedJump));
        Keyboard.Type(FlaUI.Core.WindowsAPI.VirtualKeyShort.ESCAPE);
        Assert.True(pinned is not null, "the Jump List has no pinned dates group");
        App.Settle(600);

        // Start: the app's name in the list of apps (search for it).
        Keyboard.Type(FlaUI.Core.WindowsAPI.VirtualKeyShort.LWIN);
        App.Settle(1500);
        Keyboard.Type("Gahshomar");
        // Search results come in after a moment: wait for the app's entry before the picture.
        var found = Retry.WhileNull(() => desktop.FindFirstDescendant(cf => cf.ByControlType(ControlType.ListItem).And(cf.ByName("Gahshomar", FlaUI.Core.Definitions.PropertyConditionFlags.MatchSubstring))),
            TimeSpan.FromSeconds(20), TimeSpan.FromMilliseconds(500)).Result;
        App.Settle(1500);
        Capture.Screen().ToFile(Path.Combine(App.Shots, $"shell-start-{tag}.png"));
        Assert.True(found is not null, "Start search did not list the app");
        Keyboard.Type(FlaUI.Core.WindowsAPI.VirtualKeyShort.ESCAPE);
        App.Settle(600);
    }

    static Rectangle Screen(App app) => app.Automation.GetDesktop().BoundingRectangle;

    /// <summary>The app's icon in the notification area, where Windows shows it (opens the hidden
    /// icons when it is there).</summary>
    internal static AutomationElement TrayIcon(App app, string name)
    {
        var desktop = app.Automation.GetDesktop();
        var bar = desktop.FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd"));
        if (TrayButton(bar, name) is { } visible) return visible;
        // The hidden icons may still be open from before; the button would then shut them.
        AutomationElement? Hidden() => desktop.FindAllChildren().Where(w => w.Properties.ProcessId.ValueOrDefault != app.Process.ProcessId)
            .Select(w => TrayButton(w, name)).FirstOrDefault(b => b is not null);
        for (var times = 0; times < 2; times++)
        {
            if (Hidden() is { } open && !open.Properties.IsOffscreen.ValueOrDefault) return open;
            Retry.WhileNull(() => bar.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
                    .FirstOrDefault(b => b.Properties.AutomationId.ValueOrDefault == "SystemTrayIcon" || b.N().Contains("hidden icons", StringComparison.OrdinalIgnoreCase)),
                TimeSpan.FromSeconds(20), throwOnTimeout: true, timeoutMessage: "no Show hidden icons button").Result!.Click(moveMouse: true);
            App.Settle(1000);
            if (Retry.WhileNull(Hidden, TimeSpan.FromSeconds(5)).Result is { } shown) return shown;
        }
        app.Dump("tray-icon");
        var there = desktop.FindAllChildren().Where(w => w.Properties.ProcessId.ValueOrDefault != app.Process.ProcessId)
            .Select(w => $"{w.Properties.ClassName.ValueOrDefault}: {string.Join(", ", w.FindAllDescendants(cf => cf.ByControlType(ControlType.Button)).Select(b => $"“{b.N()}”"))}");
        throw new InvalidOperationException($"no tray icon; the app {(app.Process.HasExited ? "has ended" : "runs")}; the buttons outside it: {string.Join("; ", there)}");
    }

    /// <summary>Right-clicks the icon and clicks an entry of its menu, as a person does.</summary>
    static void Choose(App app, string icon, string entry)
    {
        TrayIcon(app, icon).RightClick();
        var item = Retry.WhileNull(() => MenuEntry(app, entry), TimeSpan.FromSeconds(8)).Result;
        if (item is null) app.Dump("tray-menu");
        Assert.True(item is not null, $"the icon's menu has no {entry}");
        Mouse.MoveTo(Middle(item!));
        App.Settle(500);
        Mouse.Click();
    }

    static AutomationElement? MenuEntry(App app, string entry) => app.Automation.GetDesktop().FindAllChildren()
        .Select(w => w.FindFirstDescendant(cf => cf.ByControlType(ControlType.MenuItem).And(cf.ByName(entry)))).FirstOrDefault(e => e is not null);

    /// <summary>Closes the window as a person does; the app goes on in the notification area.</summary>
    static void CloseWindow(App app)
    {
        app.Window.SetForeground();
        App.Settle();
        Keyboard.TypeSimultaneously(FlaUI.Core.WindowsAPI.VirtualKeyShort.ALT, FlaUI.Core.WindowsAPI.VirtualKeyShort.F4);
        App.Settle(1500);
        Assert.False(app.Process.HasExited, "the app ended when its window was closed");
        Assert.True(MidnightTests.MainWindow(app) is null, "the window is still there after Alt+F4");
    }

    /// <summary>The other two entries of the icon's menu, with the window closed: Open shows the window, New yearly event
    /// its form.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void TrayMenu(string lang)
    {
        var t = lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;
        using var app = new App(lang);
        foreach (var (entry, shows) in new[] { (t.OpenApp, "TodayButton"), (t.NewEvent, "EventTitle") })
        {
            CloseWindow(app);
            Choose(app, t.App, entry);
            var shown = Retry.WhileNull(() => MidnightTests.MainWindow(app)?.FindFirstDescendant(cf => cf.ByAutomationId(shows)), TimeSpan.FromSeconds(10)).Result;
            if (shown is null) app.Dump($"tray-menu-{lang}");
            Assert.True(shown is not null, $"“{entry}” in the icon's menu did not show {shows}; the window is {(MidnightTests.MainWindow(app) is null ? "closed" : "open")}");
        }
    }

    /// <summary>The notification-area icon and its flyout on video: every quick control in it.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void TrayFilm(string lang)
    {
        var name = lang == "fa" ? Gahshomar.Kit.Strings.Fa.App : Gahshomar.Kit.Strings.En.App;
        // The corner of the screen, right of the app's window.
        using var app = new App(lang, width: 1100, video: $"tray-{lang}", videoArea: new Rectangle(1280, 360, 640, 720), today: DateTime.Now.ToString("yyyy-MM-dd"));
        Assert.Equal(new Size(1920, 1080), Screen(app).Size);
        app.Step("Today’s Persian day in the notification area", "روز شمسی امروز در ناحیهٔ اعلان");
        App.Settle(1500);
        var icon = TrayIcon(app, name);
        Mouse.MoveTo(Middle(icon));
        App.Settle(1500);
        app.Step("Click it: the month, and what is coming up", "با کلیک: ماه و آنچه پیش رو است");
        icon.Click();
        app.Find("TrayDate");
        App.Settle(2000);
        app.Step("The other calendar", "تقویم دیگر");
        app.Mouse("TrayGregorian");
        App.Settle(1500);
        app.Step("Pick a month from the grid of twelve", "برگزیدن ماه از جدول دوازده‌تایی");
        app.Mouse("TrayMonthButton");
        App.Settle(1200);
        app.Mouse("TrayMonth1");
        App.Settle(1200);
        app.Step("Next month, then back to today", "ماه بعد، سپس بازگشت به امروز");
        app.Mouse("TrayNext");
        App.Settle(1000);
        app.Mouse("TrayToday");
        App.Settle(1500);
    }

    /// <summary>The taskbar button's badge and Jump List on video: a pinned date opens in the app.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void JumpListFilm(string lang)
    {
        var name = lang == "fa" ? Gahshomar.Kit.Strings.Fa.App : Gahshomar.Kit.Strings.En.App;
        var t = lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;
        using var app = new App(lang, pins: ScreenTests.Pins, video: $"jumplist-{lang}", videoArea: new Rectangle(0, 0, 1440, 1080));
        app.Step("Today’s Persian day on the taskbar button", "روز شمسی امروز روی دکمهٔ نوار وظیفه");
        App.Settle(3000);
        var desktop = app.Automation.GetDesktop();
        var bar = desktop.FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd"));
        var button = bar.FindAllDescendants(cf => cf.ByControlType(ControlType.Button)).First(b => b.N().StartsWith("Gahshomar") || b.N().StartsWith(name));
        app.Step("Right-click it: the pinned dates, Today and New yearly event", "با کلیک راست: تاریخ‌های سنجاق‌شده، امروز و رویداد تازه");
        Mouse.MoveTo(Middle(button));
        button.RightClick();
        App.Settle(2500);
        app.Step("A pinned date opens in the app", "تاریخ سنجاق‌شده در برنامه باز می‌شود");
        ClickJumpItem(app, lang == "fa" ? "۳۰ آذر ۱۴۰۵" : "30 Azar 1405");
        App.Settle(2000);
        Assert.Contains(lang == "fa" ? "۳۰ آذر" : "December 21", app.Text("DayTitle"));
        app.Step("New yearly event, straight from the taskbar", "رویداد سالانهٔ تازه، یکراست از نوار وظیفه");
        button.RightClick();
        App.Settle(1500);
        ClickJumpItem(app, t.NewEvent);
        app.Find("EventTitle");
        App.Settle(2000);
    }

    /// <summary>The Jump List's Today (issue #396): the app's day while it runs, also with its window closed; the app's
    /// icon without a number as soon as it has ended by Quit, or Windows has said that it signs out; the day again
    /// after a start. Known by the picture's file (<see cref="MidnightTests.JumpList"/>). Start's search, which shows
    /// the list of an app that does not run, is only pictured.</summary>
    [Theory, InlineData("fa", true), InlineData("en", false)]
    public void JumpListAfterQuit(string lang, bool dark)
    {
        using var mode = new WindowsMode(dark);
        var t = lang == "fa" ? Gahshomar.Kit.Strings.Fa : Gahshomar.Kit.Strings.En;
        var day = $"today-{App.Today}-{(dark ? "d" : "l")}.png";
        const string plain = "today-plain.png";
        void HasDay(App app, string when)
        {
            var shown = Retry.While(MidnightTests.JumpList, p => p != day, TimeSpan.FromSeconds(20), TimeSpan.FromMilliseconds(200)).Result;
            if (shown != day) app.Dump($"jumplist-{lang}");
            Assert.True(shown == day, $"{when} the Jump List's Today is {shown ?? "not known"}, not {day}");
        }

        using (var app = new App(lang, pins: ScreenTests.Pins))
        {
            HasDay(app, "after the start");
            CloseWindow(app);
            HasDay(app, "with the window closed");

            var log = CrashLog().Length;
            Choose(app, t.App, t.Quit);
            var ended = Retry.WhileFalse(() => app.Process.HasExited, TimeSpan.FromSeconds(15), TimeSpan.FromMilliseconds(50)).Result;
            // Not waited for: it has to be saved before the process ends.
            var after = MidnightTests.JumpList();
            var said = CrashLog()[log..];
            if (!ended) app.Dump($"quit-{lang}");
            // The plain picture: Quit was reached. Its menu still open: the click did not choose it.
            Assert.True(ended, $"the app still runs 15 s after Quit; the menu is {(MenuEntry(app, t.Quit) is null ? "closed" : "still open")}; the Jump List's Today is {after ?? "not known"}; the app's log: {(said == "" ? "nothing" : said)}");
            // Also when it had to end itself after eight seconds (App.Quit).
            Assert.True(said == "", $"the app ended after Quit, but not as it should: {said}");
            Assert.True(after == plain, $"after Quit the Jump List's Today is {after ?? "not known"}, not {plain}");

            Keyboard.Type(FlaUI.Core.WindowsAPI.VirtualKeyShort.LWIN);
            App.Settle(1500);
            Keyboard.Type("Gahshomar");
            App.Settle(4000);
            Capture.Screen().ToFile(Path.Combine(App.Shots, $"shell-start-after-quit-{lang}.png"));
            Keyboard.Type(FlaUI.Core.WindowsAPI.VirtualKeyShort.ESCAPE);
            App.Settle(600);
        }

        using (var app = new App(lang, pins: ScreenTests.Pins))
        {
            HasDay(app, "started again after Quit");
            SignOut(app.Process.ProcessId);
            var after = MidnightTests.JumpList();
            Assert.True(after == plain, $"after Windows said it signs out the Jump List's Today is {after ?? "not known"}, not {plain}");
        }
    }

    /// <summary>What the app has written about its errors (Crash in App.xaml.cs).</summary>
    static string CrashLog()
    {
        var file = Path.Combine(Path.GetDirectoryName(MidnightTests.JumpListFolder)!, "crash.log");
        return File.Exists(file) ? File.ReadAllText(file) : "";
    }

    /// <summary>Tells the app, and nobody else, what Windows tells every program when it signs out or shuts down
    /// (WM_ENDSESSION), at the window .NET has for such messages. When the answer is there, Windows may end the app.</summary>
    static void SignOut(int process)
    {
        var windows = new List<IntPtr>();
        EnumWindows((window, data) =>
        {
            var name = new System.Text.StringBuilder(256);
            _ = GetClassName(window, name, name.Capacity);
            _ = GetWindowThreadProcessId(window, out var of);
            if (of == process && name.ToString().StartsWith(".NET-BroadcastEventWindow")) windows.Add(window);
            return true;
        }, IntPtr.Zero);
        Assert.True(windows.Count == 1, $"{windows.Count} windows of the app hear that Windows signs out");
        Assert.True(SendMessageTimeout(windows[0], 0x0016, 1, 0, 0, 5000, out _) != 0, "the app did not answer within the 5 s that Windows gives it");
    }

    delegate bool EachWindow(IntPtr window, IntPtr data);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool EnumWindows(EachWindow each, IntPtr data);
    [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] static extern int GetClassName(IntPtr window, System.Text.StringBuilder name, int size);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out int process);
    [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SendMessageTimeoutW")] static extern nint SendMessageTimeout(IntPtr window, uint message, nint wParam, nint lParam, uint flags, uint timeout, out nint result);

    static Point Middle(AutomationElement e) =>
        new(e.BoundingRectangle.Left + e.BoundingRectangle.Width / 2, e.BoundingRectangle.Top + e.BoundingRectangle.Height / 2);

    /// <summary>Clicks an item of the open Jump List: a window of Explorer's, not the app's, which
    /// shows the same words.</summary>
    static void ClickJumpItem(App app, string text)
    {
        var item = Retry.WhileNull(() => app.Automation.GetDesktop().FindAllChildren()
                .Where(w => w.Properties.ProcessId.ValueOrDefault != app.Process.ProcessId)
                .Select(w => w.FindFirstDescendant(cf => cf.ByName(text, PropertyConditionFlags.MatchSubstring))).FirstOrDefault(e => e is not null),
            TimeSpan.FromSeconds(8)).Result;
        if (item is null) app.Dump("jumplist");
        Assert.True(item is not null, $"no Jump List item {text}");
        Mouse.MoveTo(Middle(item!));
        App.Settle(500);
        Mouse.Click();
    }

    /// <summary>Every day of the month as the notification area and the taskbar badge show it, at the
    /// sizes of 100, 125, 150 and 200 % scaling, light and dark, three times as big.</summary>
    [Fact]
    public void EveryDaysIcon()
    {
        const int cell = 36, times = 3;
        int[] sizes = [16, 20, 24, 32];
        foreach (var lang in new[] { "fa", "en" })
        {
            using var sheet = new Bitmap(31 * cell, sizes.Length * 4 * cell);
            using (var g = Graphics.FromImage(sheet))
            {
                for (var row = 0; row < sizes.Length * 4; row++)
                {
                    var light = row % 2 == 1;
                    var badge = row % 4 >= 2;
                    var size = sizes[row / 4];
                    using var back = new SolidBrush(light ? Color.FromArgb(238, 238, 238) : Color.FromArgb(32, 32, 32));
                    g.FillRectangle(back, 0, row * cell, sheet.Width, cell);
                    for (var d = 1; d <= 31; d++)
                    {
                        var text = lang == "fa" ? string.Concat(d.ToString().Select(c => (char)(c - '0' + '\u06F0'))) : d.ToString();
                        var glyph = new Gahshomar.Kit.DayGlyph(text);
                        using var icon = badge ? Gahshomar.Glance.DateIcon.Badge(glyph, size) : Gahshomar.Glance.DateIcon.Day(glyph, size, light);
                        g.DrawImage(icon, new Rectangle((d - 1) * cell + (cell - size) / 2, row * cell + (cell - size) / 2, size, size));
                    }
                }
            }
            using var big = new Bitmap(sheet.Width * times, sheet.Height * times);
            using (var g = Graphics.FromImage(big))
            {
                g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.Half;
                g.DrawImage(sheet, 0, 0, big.Width, big.Height);
            }
            big.Save(Path.Combine(App.Shots, $"icons-every-day-{lang}.png"), System.Drawing.Imaging.ImageFormat.Png);
        }
    }

    /// <summary>The icon is added without a tooltip, which can leave a space before its name.</summary>
    internal static AutomationElement? TrayButton(AutomationElement root, string name) =>
        root.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
            .FirstOrDefault(b => b.N().TrimStart().StartsWith(name) && System.Text.RegularExpressions.Regex.IsMatch(b.N(), "[0-9۰-۹]{4}"));

    static void Zoomed(Rectangle r, int times, string file)
    {
        using var shot = Capture.Rectangle(r).Bitmap;
        using var big = new Bitmap(shot.Width * times, shot.Height * times);
        using (var g = Graphics.FromImage(big))
        {
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.Half;
            g.DrawImage(shot, 0, 0, big.Width, big.Height);
        }
        big.Save(file, System.Drawing.Imaging.ImageFormat.Png);
    }

    /// <summary>The minimise, maximise and close buttons, which Windows draws, stand out on the title
    /// bar: when the app follows Windows, light or dark, and when Windows changes while it is open.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void WindowButtons(string lang)
    {
        using (new WindowsMode(dark: true))
        using (var app = new App(lang, theme: ""))
            Buttons(app, dark: true, $"window-buttons-{lang}-dark");
        using (new WindowsMode(dark: false))
        using (var app = new App(lang, theme: ""))
        {
            Buttons(app, dark: false, $"window-buttons-{lang}-light");
            using (new WindowsMode(dark: true)) Buttons(app, dark: true, $"window-buttons-{lang}-turned-dark");
            Buttons(app, dark: false, $"window-buttons-{lang}-turned-light");
        }
        // Turned dark or light, the whole window looks as if it had started that way.
        SamePicture($"window-buttons-{lang}-dark", $"window-buttons-{lang}-turned-dark");
        SamePicture($"window-buttons-{lang}-light", $"window-buttons-{lang}-turned-light");
        // The app dark on a light Windows, as the other tests picture it.
        using (new WindowsMode(dark: false))
        using (var app = new App(lang, "dark"))
            Buttons(app, dark: true, $"window-buttons-{lang}-only-app-dark");
    }

    /// <summary>The flyout of the notification area lives as long as the app: it follows Windows too.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void TrayFollowsWindows(string lang)
    {
        void Flyout(App app, string name) => App.ShotOf(app.Window, name);
        using (new WindowsMode(dark: true))
        using (var app = new App(lang, theme: "", extra: "--tray"))
            Flyout(app, $"tray-follows-{lang}-dark");
        using (new WindowsMode(dark: false))
        using (var app = new App(lang, theme: "", extra: "--tray"))
        {
            Flyout(app, $"tray-follows-{lang}-light");
            using (new WindowsMode(dark: true)) Flyout(app, $"tray-follows-{lang}-turned-dark");
        }
        SamePicture($"tray-follows-{lang}-dark", $"tray-follows-{lang}-turned-dark");
    }

    /// <summary>Two pictures of the same size in which hardly a point differs by more than a shade.</summary>
    static void SamePicture(string expected, string actual)
    {
        using var a = new Bitmap(Path.Combine(App.Shots, expected + ".png"));
        using var b = new Bitmap(Path.Combine(App.Shots, actual + ".png"));
        Assert.Equal(a.Size, b.Size);
        var different = 0;
        for (var y = 0; y < a.Height; y++)
            for (var x = 0; x < a.Width; x++)
                if (Math.Abs(a.GetPixel(x, y).GetBrightness() - b.GetPixel(x, y).GetBrightness()) > 0.12) different++;
        var part = 100.0 * different / (a.Width * a.Height);
        Assert.True(part < 0.3, $"{actual} differs from {expected} in {part:0.0} % of its points");
    }

    static void Buttons(App app, bool dark, string name)
    {
        app.Window.SetForeground();
        Mouse.MoveTo(new Point(App.Frame(app.Window).Left + 300, App.Frame(app.Window).Top + 300));
        using var shot = new Bitmap(app.Shot(name));
        // The three buttons, 46 x 32 each: on the left in Persian. The window's border is left out.
        var area = new Rectangle(app.Lang == "fa" ? 4 : shot.Width - 138, 4, 134, 24);
        var light = Enumerable.Range(area.Left, area.Width)
            .SelectMany(x => Enumerable.Range(area.Top, area.Height), (x, y) => shot.GetPixel(x, y).GetBrightness()).ToArray();
        var bar = light.Order().ElementAt(light.Length / 2);
        Assert.True(dark ? bar < 0.3 : bar > 0.7, $"{name}: the title bar is not {(dark ? "dark" : "light")} ({bar:0.00})");
        Assert.True((dark ? light.Max() - bar : bar - light.Min()) > 0.5, $"{name}: the window's buttons are hard to see");
    }

    /// <summary>Sets Windows' mode (light or dark, the taskbar and the apps) for one test and puts it back after.</summary>
    sealed class WindowsMode : IDisposable
    {
        const string Key = @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
        static readonly string[] Names = ["SystemUsesLightTheme", "AppsUseLightTheme"];
        readonly object?[] before;

        public WindowsMode(bool dark)
        {
            using var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key);
            before = [.. Names.Select(n => k.GetValue(n))];
            foreach (var n in Names) k.SetValue(n, dark ? 0 : 1, Microsoft.Win32.RegistryValueKind.DWord);
            Broadcast();
        }

        public void Dispose()
        {
            using var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key);
            foreach (var (n, value) in Names.Zip(before))
                if (value is null) k.DeleteValue(n, throwOnMissingValue: false);
                else k.SetValue(n, value, Microsoft.Win32.RegistryValueKind.DWord);
            Broadcast();
        }

        // What Settings does after a change: Explorer redraws the taskbar in the new mode.
        static void Broadcast()
        {
            SendMessageTimeout(new IntPtr(0xffff), 0x001A, IntPtr.Zero, "ImmersiveColorSet", 2, 3000, out _);
            App.Settle(2000);
        }

        [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, IntPtr wParam, string lParam, uint flags, uint timeout, out IntPtr result);
    }
}
