using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.Tools;
using FlaUI.UIA3;
using Application = FlaUI.Core.Application;

/// <summary>What the tests on Windows 11's own surfaces share: the app with its example events, checks that do
/// not stop the test, and each stage kept as a picture and the UI Automation tree of the screen.</summary>
abstract class Driver(string output) : IDisposable
{
    protected readonly UIA3Automation automation = new();
    readonly List<string> problems = [];
    int stage;
    protected string Output => output;
    protected AutomationElement Desktop => automation.GetDesktop();

    /// <summary>A large screen, past Windows' first pages, and no prompts until this is disposed.</summary>
    protected Timer Ready()
    {
        Console.WriteLine($"screen {Screen.Largest()}");
        PastSignInPage();
        // The machine opens a prompt of its own (a Linux update) at any moment, which takes the focus.
        return new Timer(_ => { foreach (var name in new[] { "wsl", "WindowsTerminal" }) if (Close(name)) Console.WriteLine($"closed {name}"); }, null, 0, 500);
    }

    protected static bool Close(string process)
    {
        var any = false;
        foreach (var p in Process.GetProcessesByName(process))
            try { p.Kill(); p.WaitForExit(5000); any = true; } catch (Exception) { }
        return any;
    }

    protected bool Passed()
    {
        foreach (var p in problems) Console.WriteLine("PROBLEM " + p);
        return problems.Count == 0;
    }

    /// <summary>One part of the test; what stops it is a problem, and the next parts still run.</summary>
    protected void Try(string part, Action run)
    {
        Console.WriteLine($"-- {part}");
        try { run(); }
        catch (Exception e) { Console.WriteLine(e); Check(false, $"{part}: {e.Message}"); }
    }

    /// <summary>The part of the test that sets the computer's clock. It is put back here, and once more by the
    /// workflow when this did not get that far.</summary>
    protected void NewDay(Action run)
    {
        try { run(); }
        finally { Try("the clock again", RunnerClock.Restore); }
    }

    /// <summary>The app with its example events, out of the way.</summary>
    protected void StartApp(string lang, string more = "")
    {
        Close("Gahshomar");
        Application.LaunchStoreApp(Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")!, $"--reset --lang={lang} --no-tour --demo {more}");
        Settle(8000);
        // The app's window, and the console the machine's own agent runs in.
        foreach (var window in Desktop.FindAllChildren(cf => cf.ByClassName("WinUIDesktopWin32WindowClass").Or(cf.ByClassName("ConsoleWindowClass"))))
            try { window.Patterns.Window.PatternOrDefault?.SetWindowVisualState(WindowVisualState.Minimized); }
            catch (Exception e) { Console.WriteLine(e.Message); }
        Settle(1500);
    }

    /// <summary>What choosing the language in the app's settings saves; --lang lasts for one start.</summary>
    protected static void ChooseLanguage(string lang)
    {
        var package = Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")!.Split('!')[0];
        var file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages", package, "LocalState", "gahshomar.json");
        var data = System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(file))!;
        data["prefs.v1"] = $$"""{"lang":"{{lang}}","week":{{(lang == "fa" ? 6 : 1)}}}""";
        File.WriteAllText(file, System.Text.Json.JsonSerializer.Serialize(data));
    }

    protected static T? Wait<T>(Func<T?> get, int seconds = 15) where T : class => Retry.WhileNull(get, TimeSpan.FromSeconds(seconds), TimeSpan.FromMilliseconds(400)).Result;
    protected static bool Wait(Func<bool> done, int seconds = 15) => Retry.WhileFalse(done, TimeSpan.FromSeconds(seconds), TimeSpan.FromMilliseconds(400)).Success;

    /// <summary>Whether the widget holds this text, whole (writing-direction marks aside).</summary>
    protected static bool Has(AutomationElement? card, string text) => Names(card).Contains(text);

    /// <summary>The names of everything in the widget, in order.</summary>
    protected static string[] Names(AutomationElement? card)
    {
        try { return card?.FindAllDescendants().Select(e => Plain(e.Properties.Name.ValueOrDefault)).ToArray() ?? []; }
        catch (System.Runtime.InteropServices.COMException) { return []; } // it was drawn anew meanwhile
    }

    protected static string Plain(string? name) => string.Concat((name ?? "").Where(c => c is not ('\u200e' or '\u200f' or (>= '\u202a' and <= '\u202e') or (>= '\u2066' and <= '\u2069')))).Trim();

    protected void Check(bool ok, string what)
    {
        Console.WriteLine($"{(ok ? "ok  " : "FAIL")} {what}");
        if (ok) return;
        problems.Add(what);
        Stage("failed");
    }

    protected static void Press(AutomationElement e, string what)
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
    protected void PastSignInPage()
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

    protected void Stage(string name)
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

    protected static void Settle(int ms) => Thread.Sleep(ms);

    public void Dispose() => automation.Dispose();
}

/// <summary>Films the screen with ffmpeg; the captions' times are kept beside it for qa/caption_video.py.</summary>
sealed class Film : IDisposable
{
    readonly Process ffmpeg;
    readonly Stopwatch clock = Stopwatch.StartNew();
    readonly string path;
    readonly List<object> steps = [];

    /// <param name="crop">The part of the screen to film, as ffmpeg's crop: width:height:x:y.</param>
    public Film(string path, string crop)
    {
        this.path = path;
        ffmpeg = Process.Start(new ProcessStartInfo("ffmpeg",
            $"-hide_banner -loglevel error -y -f gdigrab -framerate 15 -draw_mouse 1 -i desktop -vf crop={crop} -c:v libx264 -preset veryfast -pix_fmt yuv420p -crf 25 \"{path}\"")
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
