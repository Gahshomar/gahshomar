using System.Diagnostics;
using System.Drawing;
using FlaUI.Core;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.Tools;
using FlaUI.UIA3;


namespace Gahshomar.UITests;

/// <summary>One run of the installed app in a known state: its own empty data folder, a fixed day
/// (Thursday 27 Azar 1405 = 18 December 2026, as on the design canvas), and the given language,
/// theme and window size.</summary>
public sealed class App : IDisposable
{
    public const string Today = "2026-12-18";
    static readonly string Aumid = Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")
        ?? throw new InvalidOperationException("GAHSHOMAR_AUMID is not set (the installed app's AppUserModelId)");
    public static readonly string Shots = Dir("GAHSHOMAR_SHOTS", "screenshots");
    public static readonly string Videos = Dir("GAHSHOMAR_VIDEOS", "videos");

    public UIA3Automation Automation { get; } = new();
    public Application Process { get; }
    public Window Window { get; private set; } = null!;
    public string Lang { get; }
    public string DataDir { get; }
    Recorder? recorder;
    static int startFailures;

    static string Dir(string env, string fallback)
    {
        var d = Environment.GetEnvironmentVariable(env) ?? Path.Combine(AppContext.BaseDirectory, fallback);
        Directory.CreateDirectory(d);
        return d;
    }

    /// <param name="video">Name of a screen recording of this run (GAHSHOMAR_VIDEOS), or null.</param>
    /// <param name="ownData">Keep the data in the app's own folder (LocalState), as for a user, instead of a
    /// test folder: what the `gahshomar` command reads.</param>
    public App(string lang = "en", string theme = "light", int width = 1240, int height = 760,
        bool tour = false, bool demo = true, string? pins = null, double textScale = 1, string? extra = null, string? video = null,
        bool ownData = false)
    {
        Lang = lang;
        // One start-up fault fails every test, each after a long wait: give up after three.
        if (startFailures >= 3) throw new InvalidOperationException("the app did not come up three times; not trying again");
        KillAll();
        DataDir = Path.Combine(Path.GetTempPath(), "gahshomar-ui", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(DataDir);
        var args = new List<string> { "--reset", $"--today={Today}", $"--lang={lang}", $"--theme={theme}", $"--size={width}x{height}" };
        if (!ownData) args.Insert(1, $"--data=\"{DataDir}\"");
        if (!tour) args.Add("--no-tour");
        if (demo) args.Add("--demo");
        if (pins is not null) args.Add($"--pins={pins}");
        if (textScale != 1) args.Add(FormattableString.Invariant($"--text-scale={textScale}"));
        if (extra is not null) args.Add(extra);
        if (video is not null) recorder = new Recorder(Path.Combine(Videos, video + ".mp4"));
        Process = Application.LaunchStoreApp(Aumid, string.Join(' ', args));
        try
        {
            Window = Retry.WhileNull(() => Process.GetMainWindow(Automation, TimeSpan.FromSeconds(2)),
                TimeSpan.FromSeconds(60), TimeSpan.FromMilliseconds(500), throwOnTimeout: true).Result!;
            if (extra?.Contains("--tray") == true) Find("TrayDate", 20);
            else
            {
                // Top left, so tall windows are not cut by the taskbar in pictures.
                if (Window.Patterns.Transform.IsSupported) Window.Patterns.Transform.Pattern.Move(0, 0);
                Window.SetForeground();
                Find("TodayButton", 20);
            }
        }
        catch (Exception)
        {
            startFailures++;
            try { Dump("start"); } catch (Exception) { }
            Dispose();
            throw;
        }
        Wait.UntilInputIsProcessed(TimeSpan.FromMilliseconds(400));
    }

    /// <summary>On a failure: a picture of the whole screen and the app's UI Automation tree, in
    /// screenshots/failures.</summary>
    public void Dump(string what)
    {
        var dir = Path.Combine(Shots, "failures");
        Directory.CreateDirectory(dir);
        var name = $"{what}-{DateTime.Now:HHmmss}";
        try { Capture.Screen().ToFile(Path.Combine(dir, name + ".png")); } catch (Exception) { }
        var lines = new List<string>();
        void Walk(AutomationElement e, int depth)
        {
            if (depth > 25 || lines.Count > 4000) return;
            try { lines.Add($"{new string(' ', depth * 2)}{e.ControlType} id='{e.Properties.AutomationId.ValueOrDefault}' name='{e.Properties.Name.ValueOrDefault}' class='{e.Properties.ClassName.ValueOrDefault}' rect={e.BoundingRectangle} off={e.Properties.IsOffscreen.ValueOrDefault}"); }
            catch (Exception x) { lines.Add(x.Message); return; }
            foreach (var c in e.FindAllChildren()) Walk(c, depth + 1);
        }
        try { foreach (var w in Process.GetAllTopLevelWindows(Automation)) Walk(w, 0);
            foreach (var w in Automation.GetDesktop().FindAllChildren(cf => cf.ByClassName("#32770"))) Walk(w, 0); } catch (Exception x) { lines.Add(x.ToString()); }
        File.WriteAllLines(Path.Combine(dir, name + ".txt"), lines);
    }

    public static void KillAll()
    {
        foreach (var p in System.Diagnostics.Process.GetProcessesByName("Gahshomar"))
        {
            try { p.Kill(); p.WaitForExit(5000); } catch (Exception) { }
        }
    }

    /// <summary>An element by AutomationId in any of the app's windows (flyouts and the tray
    /// flyout are windows of their own).</summary>
    public AutomationElement Find(string id, double seconds = 10) =>
        Retry.WhileNull(() => TryFind(id), TimeSpan.FromSeconds(seconds), TimeSpan.FromMilliseconds(200),
            throwOnTimeout: true, timeoutMessage: $"no element {id}").Result!;

    public AutomationElement? TryFind(string id)
    {
        var e = Window.FindFirstDescendant(cf => cf.ByAutomationId(id));
        if (e is not null) return e;
        foreach (var w in Process.GetAllTopLevelWindows(Automation))
        {
            if (w.Properties.AutomationId.ValueOrDefault == id) return w;
            e = w.FindFirstDescendant(cf => cf.ByAutomationId(id));
            if (e is not null) return e;
        }
        return Automation.GetDesktop().FindFirstChild(cf => cf.ByProcessId(Process.ProcessId).And(cf.ByAutomationId(id)));
    }

    public AutomationElement? ByName(string name) =>
        Window.FindFirstDescendant(cf => cf.ByName(name))
        ?? Process.GetAllTopLevelWindows(Automation).Select(w => w.FindFirstDescendant(cf => cf.ByName(name))).FirstOrDefault(e => e is not null);

    public void Click(string id)
    {
        var e = Find(id);
        if (e.Patterns.Invoke.IsSupported) e.Patterns.Invoke.Pattern.Invoke();
        else if (e.Patterns.Toggle.IsSupported) e.Patterns.Toggle.Pattern.Toggle();
        else if (e.Patterns.SelectionItem.IsSupported) e.Patterns.SelectionItem.Pattern.Select();
        else if (e.Patterns.ExpandCollapse.IsSupported) e.Patterns.ExpandCollapse.Pattern.Expand();
        else e.Click();
        Settle();
    }

    /// <summary>A real mouse click, so the video shows the pointer moving.</summary>
    public void Mouse(string id)
    {
        var e = Find(id);
        if (e.Patterns.ScrollItem.IsSupported) e.Patterns.ScrollItem.Pattern.ScrollIntoView();
        try { e.Click(moveMouse: true); Settle(); }
        catch (FlaUI.Core.Exceptions.NoClickablePointException) { Click(id); }
    }

    public static void Settle(int ms = 350)
    {
        Wait.UntilInputIsProcessed(TimeSpan.FromMilliseconds(ms));
        Thread.Sleep(ms);
    }

    /// <summary>The Settings item at the foot of the navigation pane.</summary>
    public void OpenSettings()
    {
        var item = TryFind("NavSettings") ?? ByName(Lang == "fa" ? Gahshomar.Kit.Strings.Fa.Settings : Gahshomar.Kit.Strings.En.Settings);
        Assert.NotNull(item);
        item!.Click(moveMouse: true);
        Settle();
        Find("LanguageBox");
    }

    public string Text(string id) => Find(id).N();

    /// <summary>Picks an item of a ComboBox by its position.</summary>
    public void Choose(string id, int index)
    {
        var box = Find(id).AsComboBox();
        box.Expand();
        Settle();
        box.Select(index);
        Settle();
        if (box.ExpandCollapseState == ExpandCollapseState.Expanded) box.Collapse();
        Settle();
    }

    /// <summary>Saves a picture of the window (and its open flyouts, which draw inside it) as
    /// screenshots/&lt;name&gt;.png.</summary>
    public string Shot(string name)
    {
        Settle(500);
        var path = Path.Combine(Shots, name + ".png");
        Capture.Rectangle(Window.BoundingRectangle).ToFile(path);
        return path;
    }

    public static string ShotOf(AutomationElement e, string name)
    {
        Settle(500);
        var path = Path.Combine(Shots, name + ".png");
        Capture.Rectangle(e.BoundingRectangle).ToFile(path);
        return path;
    }

    /// <summary>Where a control is. Panels have no UI Automation element, so two names stand for
    /// groups: "CalendarSwitch" (its two items) and "Days" (every day of the month grid).</summary>
    public Rectangle Rect(string id) => id switch
    {
        "CalendarSwitch" => Rectangle.Union(Find("PersianItem").BoundingRectangle, Find("GregorianItem").BoundingRectangle),
        "Days" => Window.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
            .Where(e => e.Properties.AutomationId.ValueOrDefault?.StartsWith("day-") == true)
            .Select(e => e.BoundingRectangle).Aggregate(Rectangle.Union),
        "NavSettings" => (TryFind("NavSettings") ?? ByName(Lang == "fa" ? Gahshomar.Kit.Strings.Fa.Settings : Gahshomar.Kit.Strings.En.Settings))!.BoundingRectangle,
        _ => Find(id).BoundingRectangle,
    };

    public void Dispose()
    {
        try { Process.Kill(); } catch (Exception) { }
        Process.Dispose();
        Automation.Dispose();
        recorder?.Dispose();
        try { Directory.Delete(DataDir, true); } catch (Exception) { }
    }
}

/// <summary>Records the screen with ffmpeg (gdigrab) while a flow runs, when GAHSHOMAR_VIDEOS is set.</summary>
public sealed class Recorder : IDisposable
{
    readonly Process? ffmpeg;

    public Recorder(string path)
    {
        if (Environment.GetEnvironmentVariable("GAHSHOMAR_VIDEOS") is null) return;
        ffmpeg = System.Diagnostics.Process.Start(new ProcessStartInfo("ffmpeg",
            $"-hide_banner -loglevel error -y -f gdigrab -framerate 15 -draw_mouse 1 -i desktop -c:v libx264 -preset veryfast -pix_fmt yuv420p -crf 28 \"{path}\"")
        {
            RedirectStandardInput = true,
            UseShellExecute = false,
            CreateNoWindow = true,
        });
        Thread.Sleep(800);
    }

    public void Dispose()
    {
        if (ffmpeg is null) return;
        Thread.Sleep(600);
        try
        {
            ffmpeg.StandardInput.Write('q');
            ffmpeg.StandardInput.Flush();
            if (!ffmpeg.WaitForExit(15000)) ffmpeg.Kill();
        }
        catch (Exception) { }
        ffmpeg.Dispose();
    }
}

public static class ElementExtensions
{
    /// <summary>The element's name, or "" when it has none (WinUI leaves it unset on some elements,
    /// and FlaUI throws on reading it then).</summary>
    public static string N(this AutomationElement e) => e.Properties.Name.ValueOrDefault ?? "";
}
