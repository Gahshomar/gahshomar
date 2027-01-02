using System.Drawing;
using System.Runtime.InteropServices;
using System.Text.Json;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.WindowsAPI;
using Gahshomar.Glance;
using Gahshomar.Kit;
using Regex = System.Text.RegularExpressions.Regex;

namespace Gahshomar.UITests;

/// <summary>The new day without a made-up clock (rule windows-turns-at-midnight, issue #379): the app is left alone
/// over a real midnight, over a jump of eight hours (what its timer sees after a sleep) and over a change of the
/// time zone, once with its window open and once with it closed to the notification area. Each place that shows
/// today must say the old day before and the new day after.
/// It sets the clock of the whole computer, so windows.yml runs it by itself, in a step that gives the file for its
/// report (GAHSHOMAR_MIDNIGHT), and always puts the clock back after it.</summary>
public class MidnightTests
{
    static readonly string? Report = Environment.GetEnvironmentVariable("GAHSHOMAR_MIDNIGHT");

    /// <summary>The app looks at the day every 20 seconds; the rest is for a slow machine and for the looking.</summary>
    static readonly TimeSpan Limit = TimeSpan.FromSeconds(45);

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out int process);

    /// <param name="Says">What the place says now; null when it is not there.</param>
    /// <param name="Of">What it must say on a day, each of these.</param>
    /// <param name="Others">The other days in what it says, where there must be none.</param>
    sealed record Place(string Name, Func<string?> Says, Func<DateTime, string[]> Of, Func<string, DateTime, string[]>? Others = null)
    {
        public bool IsOn(DateTime day, out string? said)
        {
            // An element may be drawn anew, or its window be gone, while it is read: then it is not there now.
            try { said = Says(); } catch (Exception e) when (e is COMException or FlaUI.Core.Exceptions.FlaUIException or TimeoutException) { said = null; }
            return said is { } s && Of(day).All(s.Contains) && OthersIn(s, day) is [];
        }

        string[] OthersIn(string said, DateTime day) => Others?.Invoke(said, day) ?? [];

        public string Wrong(string? said, DateTime day) => said is null ? $"{Name} is not there"
            : $"{Name} says “{said}”" + (OthersIn(said, day) is { Length: > 0 } others ? $", with another day in it: {string.Join(", ", others)}" : "");
    }

    [Theory, InlineData("en", false), InlineData("fa", true)]
    public void EveryPlaceTurnsToTheNewDay(string lang, bool hidden)
    {
        if (Report is null) return;
        var t = lang == "fa" ? Strings.Fa : Strings.En;
        var when = hidden ? "window closed" : "window open";
        // The icon's name has two lines, and windows.yml reads the report line by line.
        void Say(string line) => File.AppendAllText(Report!, $"{lang}, {when}: {line.ReplaceLineEndings(" | ")}\n");

        // Always ahead of the clock, which the second of the two runs finds where the first left it: about six days
        // ahead at the end. The app's day is UTC's.
        var first = DateTime.UtcNow.Date.AddDays(1);
        DateTime second = first.AddDays(1), third = first.AddDays(2);
        RunnerClock.Set(first.AddHours(12));

        // One event, on the third day, and no occasions: what is coming up is known without the app's core.
        var title = lang == "fa" ? "تولد سارا" : "Sara’s birthday";
        var data = Directory.CreateTempSubdirectory("gahshomar-midnight").FullName;
        var (month, dayOfMonth) = DayWords.PersianOf(third);
        File.WriteAllText(Path.Combine(data, "gahshomar.json"), JsonSerializer.Serialize(new Dictionary<string, string>
        {
            [AppModel.Keys.Events] = JsonSerializer.Serialize(new[] { new { id = "sara", title, cal = "persian", m = month, d = dayOfMonth, alarm = -1, note = "" } }),
            [AppModel.Keys.Prefs] = $$"""{"lang":"{{lang}}","calendar":"{{(lang == "fa" ? "persian" : "gregorian")}}","occasions":false,"week":{{(lang == "fa" ? 6 : 1)}}}""",
            [AppModel.Keys.Pins] = "[]",
            [AppModel.Keys.TourSeen] = "1",
        }));
        using var app = new App(lang, today: null, reopen: true, data: data);

        var window = new Place("the window's today", () => TodayIn(app), d =>
            [DayWords.Weekday(lang, d), DayWords.Persian(lang, d), DayWords.Gregorian(lang, d), "marked day-" + DayWords.Iso(d)]);
        var coming = new Place("the window's first Coming up item and its days left", () => MainWindow(app)?.FindFirstDescendant(cf => cf.ByAutomationId("Coming0"))?.N(), d =>
            [title, ", " + ((third - d).Days switch { 0 => t.TodayW, 1 => t.Tomorrow, var n => t.InDays(DayWords.Number(lang, n) + (lang == "fa" ? " روز" : " days")) })]);
        var jump = new Place("the Jump List's Today picture", JumpList, d => [$"today-{DayWords.Iso(d)}-"]);
        // Looked at last: it may be under "Show hidden icons", and opening that could bring the app's window to
        // the front, where the app looks at the day at once.
        var tray = new Place("the notification-area icon's name", () => TrayIcon(app, t.App), d => [DayWords.Persian(lang, d)],
            // Windows can keep the day on which the icon appeared and put it before today.
            (said, d) => [.. Regex.Matches(said, @"[0-9۰-۹]{1,2} \p{L}+ [0-9۰-۹]{4}").Select(x => x.Value).Where(x => x != DayWords.Persian(lang, d)).Distinct()]);
        var badge = new Place("the taskbar button's badge", () => Badge(app, t.App, lang, [first, second, third]), d => [$"day {DayWords.Number(lang, DayWords.PersianOf(d).Day)} "]);

        /// <summary>Until each place says this day; what each said last when one does not.</summary>
        string? Wait(IEnumerable<Place> places, DateTime day, DateTime until, Action<Place, string>? turned = null)
        {
            var left = places.ToDictionary(p => p, _ => (string?)null);
            while (left.Count > 0)
            {
                foreach (var p in left.Keys.ToList())
                {
                    if (p.IsOn(day, out var said)) { left.Remove(p); turned?.Invoke(p, said!); }
                    else left[p] = said;
                }
                if (left.Count == 0) return null;
                if (DateTime.UtcNow > until) return string.Join("; ", left.Select(l => l.Key.Wrong(l.Value, day)));
                RunnerClock.MustGoOn();
                Thread.Sleep(200);
            }
            return null;
        }

        void Must(string? wrong, string message)
        {
            if (wrong is null) return;
            Say($"{message}: {wrong}");
            Say(Kept(t.App));
            app.Dump($"midnight-{lang}");
            Assert.Fail($"{lang}, {when}: {message}: {wrong}");
        }

        /// <summary>The change, and then each place on the new day without a touch.</summary>
        void Cross(string what, Place[] places, DateTime old, DateTime now, Func<DateTime> change)
        {
            Must(Wait([.. places, tray], old, DateTime.UtcNow.AddSeconds(20)), $"before {what}, not on the old day {DayWords.Iso(old)}");
            LeaveAlone(app);
            var at = change();
            void Turned(Place p, string said) => Say($"{what}: {(DateTime.UtcNow - at).TotalSeconds:0.0} s after it {p.Name} says “{said}”");
            Must(Wait(places, now, at + Limit, Turned), $"STALE, {Limit.TotalSeconds:0} s after {what} not on the new day {DayWords.Iso(now)}");
            Assert.False(InFront(app), "the app came to the front by itself: then it looks at the day without its timer, and this shows nothing");
            var end = at + Limit;
            Must(Wait([tray], now, end > DateTime.UtcNow.AddSeconds(10) ? end : DateTime.UtcNow.AddSeconds(10), Turned), $"STALE, {Limit.TotalSeconds:0} s after {what} not on the new day {DayWords.Iso(now)}");
            Say(Kept(t.App));
            Capture.Screen().ToFile(Path.Combine(App.Shots, $"midnight-{lang}-{what.Replace(' ', '-')}.png"));
        }

        /// <summary>Only the badge may be left out, and only when there is none at the start: a taskbar with small
        /// buttons shows none. One with another day is wrong, and so is one that is gone later.</summary>
        bool HasBadge()
        {
            var wrong = Wait([badge], first, DateTime.UtcNow.AddSeconds(10));
            if (wrong is null || badge.IsOn(first, out var said)) return true;
            if (said is not null) Must(wrong, $"STALE, at the start, not on {DayWords.Iso(first)}");
            Say($"NOT CHECKED {badge.Name}: no badge was recognised on the app's taskbar button at the start");
            return false;
        }

        Place[] untouched = [window, coming, jump];
        Must(Wait([.. untouched, tray], first, DateTime.UtcNow.AddSeconds(30), (p, said) => { if (p == tray) Say($"at the start {p.Name} says “{said}”"); }), $"at the start, not on {DayWords.Iso(first)}");
        Say(Kept(t.App));
        var withBadge = HasBadge();
        if (hidden)
        {
            app.Window.SetForeground();
            App.Settle();
            Assert.True(InFront(app), "the app's window could not be brought to the front to close it");
            Keyboard.TypeSimultaneously(VirtualKeyShort.ALT, VirtualKeyShort.F4);
            App.Settle(1500);
            Assert.True(MainWindow(app) is null, "the window is still there after Alt+F4");
            Assert.False(app.Process.HasExited, "the app ended when its window was closed");
            untouched = [jump];
            Say("the window, its first Coming up item and the badge are looked at when it is opened again, at the end");
        }
        else if (withBadge) untouched = [.. untouched, badge];

        Cross("midnight", untouched, first, second, () =>
        {
            RunnerClock.Set(second.AddSeconds(-30));
            RunnerClock.WaitUntil(second.AddSeconds(-5));
            Must(Wait(untouched, first, DateTime.UtcNow.AddSeconds(3)), "5 s before midnight, not on the old day");
            RunnerClock.WaitUntil(second);
            return second;
        });
        // The same day, later, and then eight hours at once: for the app's timer that is a sleep.
        RunnerClock.Set(second.AddHours(20));
        Cross("a jump of 8 hours", untouched, second, third, () => { var to = third.AddHours(4); RunnerClock.Set(to); return to; });
        // Twelve hours behind UTC: there it is still the day before, at 16:00.
        Cross("a change of the time zone", untouched, third, second, () => { var at = DateTime.UtcNow; RunnerClock.Zone("Dateline Standard Time"); return at; });

        if (hidden)
        {
            var at = DateTime.UtcNow;
            App.OpenAgain();
            void Turned(Place p, string said) => Say($"opened again: {(DateTime.UtcNow - at).TotalSeconds:0.0} s after it {p.Name} says “{said}”");
            Must(Wait([window, coming], second, at.AddSeconds(20), Turned), $"STALE, opened again, not on {DayWords.Iso(second)}");
            if (withBadge) Must(Wait([badge], second, DateTime.UtcNow.AddSeconds(10), Turned), $"STALE, opened again, not on {DayWords.Iso(second)}");
            Capture.Screen().ToFile(Path.Combine(App.Shots, $"midnight-{lang}-opened-again.png"));
        }
        // Every one of them was waited for above, or the test has failed.
        Say("CHECKED the window, the notification-area icon and the Jump List");
    }

    /// <summary>The pointer and the keyboard on the empty desktop, right of the app's window.</summary>
    static void LeaveAlone(App app)
    {
        Mouse.MoveTo(new Point(1700, 500));
        Mouse.Click();
        App.Settle(700);
        Assert.False(InFront(app), "the app is still in front after a click on the desktop");
    }

    static bool InFront(App app)
    {
        _ = GetWindowThreadProcessId(GetForegroundWindow(), out var process);
        return process == app.Process.ProcessId;
    }

    /// <summary>The app's window while it is on the screen; its tray flyout is hidden and not in this list.</summary>
    internal static AutomationElement? MainWindow(App app) => app.Automation.GetDesktop()
        .FindFirstChild(cf => cf.ByProcessId(app.Process.ProcessId).And(cf.ByClassName("WinUIDesktopWin32WindowClass")));

    /// <summary>The selected day, which stands on today and goes along with it, as the text and as the month mark it.</summary>
    static string? TodayIn(App app)
    {
        if (MainWindow(app) is not { } w) return null;
        string Of(string id) => w.FindFirstDescendant(cf => cf.ByAutomationId(id))?.N() ?? "";
        var marked = w.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
            .FirstOrDefault(b => b.Properties.ItemStatus.ValueOrDefault == "selected")?.Properties.AutomationId.ValueOrDefault;
        return $"{Of("DayWeekday")} {Of("DayTitle")}, {Of("OtherCalendar")}, marked {marked}";
    }

    /// <summary>The picture of the Jump List's Today. The app deletes every other one only after Windows has saved the
    /// list, so the one that is there alone is the one in the list.</summary>
    internal static string? JumpList()
    {
        var folder = JumpListFolder;
        // While the app changes it there may be two: then it is not known.
        return Directory.Exists(folder) && Directory.GetFiles(folder, "today-*.png") is [var one] ? Path.GetFileName(one) : null;
    }

    /// <summary>The Jump List's pictures, in the app's own folder (LocalState).</summary>
    internal static string JumpListFolder => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages",
        Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")!.Split('!')[0], "LocalState", "jump");

    /// <summary>The icon's name ("Gahshomar", 27 Azar 1405), on the taskbar or under "Show hidden icons".</summary>
    static string? TrayIcon(App app, string name)
    {
        var desktop = app.Automation.GetDesktop();
        if (desktop.FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd")) is not { } bar) return null;
        AutomationElement? Find() => ShellTests.TrayButton(bar, name)
            ?? desktop.FindAllChildren().Where(w => w.Properties.ProcessId.ValueOrDefault != app.Process.ProcessId)
                .Select(w => ShellTests.TrayButton(w, name)).FirstOrDefault(b => b is not null);
        if (Find() is { } there) return there.N();
        bar.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
            .FirstOrDefault(b => b.Properties.AutomationId.ValueOrDefault == "SystemTrayIcon" || b.N().Contains("hidden icons", StringComparison.OrdinalIgnoreCase))?.Click();
        App.Settle(1000);
        return Find()?.N();
    }

    /// <summary>The first tooltips Windows has written down for the app's icon; only said, as Microsoft describes them
    /// nowhere. Next to the icon's name they show where an old day in it comes from.</summary>
    static string Kept(string name)
    {
        try
        {
            using var all = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Control Panel\NotifyIconSettings");
            var kept = new List<string>();
            foreach (var id in all?.GetSubKeyNames() ?? [])
            {
                using var one = all!.OpenSubKey(id);
                var tip = one?.GetValue("InitialTooltip") as string;
                if ((one?.GetValue("ExecutablePath") as string)?.Contains("Gahshomar", StringComparison.OrdinalIgnoreCase) == true || tip?.StartsWith(name) == true)
                    kept.Add(tip is null ? "none" : $"“{tip}”");
            }
            return $"InitialTooltip of the notification-area icon in the registry: {(kept.Count > 0 ? string.Join(", ", kept) : "no entry for the app")}";
        }
        catch (Exception e) when (e is System.Security.SecurityException or UnauthorizedAccessException or IOException)
        {
            return $"InitialTooltip of the notification-area icon could not be read: {e.Message}";
        }
    }

    /// <summary>Which of these days' badges is on the app's taskbar button: each is drawn as the app draws it and
    /// looked for in a picture of the button. Null when none of them is there.</summary>
    static string? Badge(App app, string name, string lang, DateTime[] days)
    {
        var button = app.Automation.GetDesktop().FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd"))?
            .FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
            // The notification-area icon has such a name too, with the date in it.
            .FirstOrDefault(b => (b.N().StartsWith("Gahshomar") || b.N().StartsWith(name)) && !Regex.IsMatch(b.N(), "[0-9۰-۹]{4}"));
        if (button is null) return null;
        using var capture = Capture.Rectangle(button.BoundingRectangle);
        var picture = Pixels(capture.Bitmap);
        var best = days.Select(d => DayWords.Number(lang, DayWords.PersianOf(d).Day)).Select(day =>
        {
            using var drawn = DateIcon.Badge(new DayGlyph(day), DateIcon.TraySize());
            return (Day: day, Off: Difference(picture, Pixels(drawn)));
        }).MinBy(x => x.Off);
        // In the pictures of windows.yml the right day is off by 0.1 and the next best by more than 20.
        return best.Off < 8 ? $"day {best.Day} (off by {best.Off:0.0})" : null;
    }

    static Color[,] Pixels(Bitmap b)
    {
        var all = new Color[b.Width, b.Height];
        for (var x = 0; x < b.Width; x++) for (var y = 0; y < b.Height; y++) all[x, y] = b.GetPixel(x, y);
        return all;
    }

    /// <summary>The least mean difference of a colour channel, over all places in the picture; without the badge's
    /// edge, through which the button shows.</summary>
    static double Difference(Color[,] picture, Color[,] badge)
    {
        const int edge = 2;
        int width = badge.GetLength(0) - 2 * edge, height = badge.GetLength(1) - 2 * edge;
        var least = double.MaxValue;
        for (var left = 0; left + width <= picture.GetLength(0); left++)
            for (var top = 0; top + height <= picture.GetLength(1); top++)
            {
                var sum = 0;
                for (var x = 0; x < width; x++)
                    for (var y = 0; y < height; y++)
                    {
                        Color a = picture[left + x, top + y], b = badge[edge + x, edge + y];
                        sum += Math.Abs(a.R - b.R) + Math.Abs(a.G - b.G) + Math.Abs(a.B - b.B);
                    }
                least = Math.Min(least, sum / (3.0 * width * height));
            }
        return least;
    }
}
