using System.Drawing;
using System.Runtime.InteropServices;
using System.Text.Json;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.Tools;
using FlaUI.Core.WindowsAPI;

namespace Gahshomar.UITests;

/// <summary>A sharp picture of every step of the how-to video, with the place of each click
/// (GAHSHOMAR_HOWTO/&lt;lang&gt;/NN-state.png and clicks.json: the click that led to the state, in
/// pixels of the picture before it). The screen's scale is raised first, so that close-ups stay
/// sharp; it runs by itself after the other tests, which expect 100 %.</summary>
public class HowtoTests
{
    static readonly string? Root = Environment.GetEnvironmentVariable("GAHSHOMAR_HOWTO");

    [Theory, InlineData("fa"), InlineData("en")]
    public void Walk(string lang)
    {
        if (Root is null) return;
        var t = lang == "fa" ? Kit.Strings.Fa : Kit.Strings.En;
        using var screen = new Sharp();
        foreach (var old in Exports()) File.Delete(old);
        using (var app = new App(lang, height: Sharp.Height, pins: ""))
        {
            var walk = new Pictures(app, lang);
            walk.Take("start");
            walk.Click("yalda", app.Find("day-2026-12-21"));
            Assert.Contains(lang == "fa" ? "۳۰ آذر" : "December 21", app.Text("DayTitle"));
            walk.Click("before", app.Find("TodayButton"));
            walk.Click("months", app.Find("MonthButton"));
            walk.Click("month", app.Find(lang == "fa" ? "Month1" : "Month3"));
            walk.Click("years", app.Find("YearBox"));
            walk.Click("year", Item(app, lang == "fa" ? "۱۴۰۶" : "2027"));
            walk.Click("nowruz", app.Find("day-2027-03-21"));
            // Three dates of one's own. In Persian all three lie in the month after this one.
            walk.Click("again", app.Find("TodayButton"));
            if (lang == "fa") walk.Click("next", app.Find("NextMonth"));
            walk.Click("first", app.Find("day-2026-12-28"));
            walk.Click("pin1", app.Find("PinButton"));
            if (lang == "en") walk.Click("next", app.Find("NextMonth"));
            walk.Click("second", app.Find("day-2027-01-03"));
            walk.Click("pin2", app.Find("PinButton"));
            walk.Click("third", app.Find("day-2027-01-11"));
            walk.Click("pinned", app.Find("PinButton"));
            var row = 0;
            foreach (var day in new[] { "2026-12-28", "2027-01-03", "2027-01-11" }) walk.Mark($"row{++row}", app.Find("pin-" + day));
            walk.Click("today", app.Find("TodayButton"));
            walk.Click("other", app.Find(lang == "fa" ? "GregorianItem" : "PersianItem"));
            walk.Click("main", app.Find(lang == "fa" ? "PersianItem" : "GregorianItem"));
            walk.Click("day", app.Find("day-2026-12-24"));
            walk.Click("new", app.Find("NewEvent"));
            walk.Click("title", app.Find("EventTitle"));
            var parts = lang == "fa" ? new[] { "تول", "د آ", "رش" } : ["Ara", "sh’s birt", "hday"];
            for (var i = 0; i < parts.Length; i++)
            {
                Keyboard.Type(parts[i]);
                walk.Take($"type{i + 1}");
            }
            walk.Click("saved", app.ByName(t.Save)!);
            Assert.Contains(lang == "fa" ? "تولد آرش" : "Arash’s birthday",
                string.Join(" ", app.Find("ComingUp").FindAllDescendants().Select(e => e.N())));
            walk.Click("export", app.Find("Export"));
            walk.Click("file", app.ByName(t.SaveIcs)!, wait: 2500);
            var dialog = FlowTests.SaveAsDialog(app);
            Assert.NotNull(dialog);
            walk.Take("file");
            walk.Click("file-saved", dialog!.FindFirstDescendant(cf => cf.ByAutomationId("1").And(cf.ByControlType(ControlType.Button)))!, wait: 1500);
            Assert.NotEmpty(Exports());
            walk.Save("walk");
        }
        foreach (var made in Exports()) File.Delete(made);
    }

    [Fact]
    public void Language()
    {
        if (Root is null) return;
        using var screen = new Sharp();
        using var app = new App("en", height: Sharp.Height, demo: false, pins: "");
        app.Mouse("RemoveSample");
        var walk = new Pictures(app, "lang");
        walk.Take("e0");
        walk.Click("settings", app.TryFind("NavSettings") ?? app.ByName(Kit.Strings.En.Settings)!, wait: 900);
        walk.Click("choose", app.Find("LanguageBox"));
        walk.Click("persian", Item(app, "فارسی"), wait: 900);
        Assert.Equal(Kit.Strings.Fa.Settings, app.Find("PageTitle").N());
        walk.Click("e1", app.Find("NavCalendar"), wait: 900);
        walk.Save("lang");
    }

    /// <summary>The date near the clock and its month. The app fills the screen behind it; the
    /// workflow has set the clock to the app's day.</summary>
    [Theory, InlineData("fa"), InlineData("en")]
    public void Clock(string lang)
    {
        if (Root is null) return;
        using var screen = new Sharp(taskbar: true);
        using var app = new App(lang, pins: "");
        app.Window.Patterns.Window.Pattern.SetWindowVisualState(WindowVisualState.Maximized);
        App.Settle(1500);
        var walk = new Pictures(app, lang, whole: true);
        walk.Take("clock");
        var name = (lang == "fa" ? Kit.Strings.Fa : Kit.Strings.En).App;
        var bar = app.Automation.GetDesktop().FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd"));
        var icon = ShellTests.TrayButton(bar, name);
        if (icon is null)
        {
            var hidden = Retry.WhileNull(() => bar.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
                    .FirstOrDefault(b => b.Properties.AutomationId.ValueOrDefault == "SystemTrayIcon" || b.N().Contains("hidden icons", StringComparison.OrdinalIgnoreCase)),
                TimeSpan.FromSeconds(20), throwOnTimeout: true, timeoutMessage: "no Show hidden icons button").Result!;
            walk.Click("hidden", hidden, wait: 1000);
            icon = Retry.WhileNull(() => app.Automation.GetDesktop().FindAllChildren().Select(w => ShellTests.TrayButton(w, name)).FirstOrDefault(b => b is not null),
                TimeSpan.FromSeconds(5), throwOnTimeout: true, timeoutMessage: "no tray icon").Result!;
        }
        walk.Click("flyout", icon, wait: 1500);
        app.Find("TrayDate");
        walk.Save("clock");
    }

    /// <summary>An entry of the open list of a ComboBox.</summary>
    static AutomationElement Item(App app, string name) =>
        Retry.WhileNull(() => app.Process.GetAllTopLevelWindows(app.Automation).Prepend(app.Window)
                .Select(w => w.FindFirstDescendant(cf => cf.ByControlType(ControlType.ListItem).And(cf.ByName(name)))).FirstOrDefault(e => e is not null),
            TimeSpan.FromSeconds(5), throwOnTimeout: true, timeoutMessage: $"no entry {name}").Result!;

    /// <summary>What the app saved, wherever the Save As dialog opened.</summary>
    static IEnumerable<string> Exports() =>
        new[] { "Downloads", "Documents", "Desktop" }.Select(d => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), d))
            .Where(Directory.Exists).SelectMany(d => Directory.GetFiles(d, "*.ics")).ToList();

    sealed class Pictures
    {
        readonly App app;
        readonly string dir;
        readonly Rectangle area;
        readonly Dictionary<string, int[]> clicks = [];

        public Pictures(App app, string folder, bool whole = false)
        {
            this.app = app;
            dir = Path.Combine(Root!, folder);
            Directory.CreateDirectory(dir);
            area = whole ? app.Automation.GetDesktop().BoundingRectangle : App.Frame(app.Window);
        }

        public void Take(string state)
        {
            App.Settle(600);
            Capture.Rectangle(area).ToFile(Path.Combine(dir, state + ".png"));
        }

        /// <summary>A real click; then the pointer leaves for an empty part of the title bar, so
        /// that nothing is lit under it.</summary>
        public void Click(string state, AutomationElement what, int wait = 300)
        {
            var r = what.BoundingRectangle;
            clicks[state] = [r.Left + r.Width / 2 - area.Left, r.Top + r.Height / 2 - area.Top, r.Width, r.Height];
            what.Click(moveMouse: true);
            App.Settle(wait);
            Mouse.MoveTo(new Point(area.Left + area.Width / 2, area.Top + 8));
            Take(state);
        }

        /// <summary>The place of something that the film lights up.</summary>
        public void Mark(string name, AutomationElement what)
        {
            var r = what.BoundingRectangle;
            clicks[name] = [r.Left + r.Width / 2 - area.Left, r.Top + r.Height / 2 - area.Top, r.Width, r.Height];
        }

        public void Save(string name) => File.WriteAllText(Path.Combine(dir, name + ".json"),
            JsonSerializer.Serialize(new { width = area.Width, height = area.Height, clicks }));
    }

    /// <summary>The screen at 150 % (as Windows' Settings, Display, Scale sets it), the taskbar out of the way.</summary>
    sealed class Sharp : IDisposable
    {
        /// <summary>The window's height that fits 1080 pixels at 150 %.</summary>
        public const int Height = 712;
        static readonly int[] Steps = [100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500];
        readonly int before;

        public Sharp(bool taskbar = false)
        {
            SetProcessDpiAwarenessContext(-4);
            SetThreadDpiAwarenessContext(-4);
            before = Scale(150);
            Taskbar(hidden: !taskbar);
            App.Settle(2500);
        }

        public void Dispose()
        {
            Taskbar(hidden: false);
            Scale(before);
            App.Settle(1500);
        }

        static void Taskbar(bool hidden)
        {
            var d = new AppBar { Size = Marshal.SizeOf<AppBar>(), Param = hidden ? 1 : 0 };
            SHAppBarMessage(10 /* ABM_SETSTATE */, ref d);
        }

        /// <summary>Sets the main screen's scale and returns the one it had.</summary>
        static int Scale(int percent)
        {
            int paths = 0, modes = 0;
            Assert.Equal(0, GetDisplayConfigBufferSizes(2, ref paths, ref modes));
            // DISPLAYCONFIG_PATH_INFO is 72 bytes and starts with the source's adapter and id.
            var p = new byte[72 * paths];
            Assert.Equal(0, QueryDisplayConfig(2, ref paths, p, ref modes, new byte[64 * modes], IntPtr.Zero));
            var get = new int[8];
            get[0] = -3; get[1] = 32;
            Buffer.BlockCopy(p, 0, get, 8, 12);
            Assert.Equal(0, DisplayConfigGetDeviceInfo(get));
            // Steps are counted from the scale Windows recommends for the screen.
            int least = get[5], current = get[6], most = get[7];
            var recommended = -least;
            var step = Array.IndexOf(Steps, percent) - recommended;
            Assert.True(step >= least && step <= most, $"{percent} % is not offered: {Steps[recommended]} % is recommended, {least} to {most} steps from it");
            var set = new int[6];
            set[0] = -4; set[1] = 24; set[5] = step;
            Array.Copy(get, 2, set, 2, 3);
            Assert.Equal(0, DisplayConfigSetDeviceInfo(set));
            return Steps[recommended + current];
        }

        [StructLayout(LayoutKind.Sequential)]
        struct AppBar { public int Size; public IntPtr Window; public int Message, Edge, Left, Top, Right, Bottom; public IntPtr Param; }

        [DllImport("shell32.dll")] static extern IntPtr SHAppBarMessage(int message, ref AppBar data);
        [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr context);
        [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
        [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(int flags, ref int paths, ref int modes);
        [DllImport("user32.dll")] static extern int QueryDisplayConfig(int flags, ref int paths, [Out] byte[] path, ref int modes, [Out] byte[] mode, IntPtr topology);
        [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo([In, Out] int[] packet);
        [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(int[] packet);
    }
}
