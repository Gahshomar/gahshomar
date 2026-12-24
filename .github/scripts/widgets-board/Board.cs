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

/// <summary>Pins Gahshomar's widgets to the Widgets board and uses them. Every stage is kept as a
/// picture and the UI Automation tree of what was on the screen (the board is Windows', and changes).</summary>
sealed class Board(string output) : IDisposable
{
    readonly UIA3Automation automation = new();
    AutomationElement Desktop => automation.GetDesktop();
    int stage;

    public bool Run()
    {
        Console.WriteLine($"screen {Screen.Largest()}");
        PastSignInPage();
        Application.LaunchStoreApp(Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")!, "--reset --lang=en --no-tour --demo");
        Settle(8000);
        Stage("app");
        Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_M);
        Settle(1500);
        Open();
        Stage("board");
        if (Button("Install") is { } install)
        {
            Press(install, "Install");
            var gone = Retry.WhileNotNull(() => Button("Install"), TimeSpan.FromMinutes(4), TimeSpan.FromSeconds(3)).Success;
            Settle(10000);
            Stage("installed");
            if (DashboardWindow() is null) { Open(); Stage("again"); }
            if (!gone || Button("Install") is not null) { Console.WriteLine("the board's own parts are still missing"); return false; }
        }
        var all = true;
        foreach (var name in new[] { "Persian date", "Persian calendar" })
        {
            var add = Named("Add widget");
            if (add is null) { Stage("no-add"); Console.WriteLine("no Add widgets button"); return false; }
            Press(add, "Add widgets");
            Settle(4000);
            Stage("add");
            var item = Named(name);
            if (item is null) { Console.WriteLine($"the board does not offer {name}"); all = false; }
            else
            {
                Press(item, name);
                Settle(3000);
                Stage("choose");
                if (Named("Pin") is { } pin) { Press(pin, "Pin"); Settle(4000); }
            }
            if (Named("Close") is { } close && Named("Pin") is not null) { Press(close, "Close"); Settle(1500); }
            Stage("pinned");
        }
        Settle(8000);
        Stage("widgets");
        return all;
    }

    void Open()
    {
        Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_W);
        Settle(10000);
    }

    AutomationElement? DashboardWindow() => Desktop.FindFirstChild(cf => cf.ByClassName("WindowsDashboard"));

    AutomationElement? Button(string name) => DashboardWindow()?.FindFirstDescendant(cf => cf.ByControlType(ControlType.Button).And(cf.ByName(name)));

    /// <summary>Something to press on the board whose name holds this text.</summary>
    AutomationElement? Named(string text) => Retry.WhileNull(() =>
        DashboardWindow()?.FindFirstDescendant(cf => cf.ByName(text, PropertyConditionFlags.IgnoreCase | PropertyConditionFlags.MatchSubstring)
            .And(cf.ByControlType(ControlType.Button).Or(cf.ByControlType(ControlType.ListItem)).Or(cf.ByControlType(ControlType.TreeItem)).Or(cf.ByControlType(ControlType.MenuItem)))),
        TimeSpan.FromSeconds(10)).Result;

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
            foreach (var c in e.FindAllChildren()) Walk(c, depth + 1);
        }
        try { Walk(Desktop, 0); } catch (Exception e) { lines.Add(e.Message); }
        File.WriteAllLines(file + ".txt", lines);
    }

    static void Settle(int ms) => Thread.Sleep(ms);

    public void Dispose() => automation.Dispose();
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
