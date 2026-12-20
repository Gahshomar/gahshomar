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

    static AutomationElement? TrayButton(AutomationElement root, string name) =>
        root.FindAllDescendants(cf => cf.ByControlType(ControlType.Button))
            .FirstOrDefault(b => b.N().StartsWith(name) && System.Text.RegularExpressions.Regex.IsMatch(b.N(), "[0-9۰-۹]{4}"));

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

    /// <summary>Sets Windows' mode (light or dark taskbar) for one test and puts it back after.</summary>
    sealed class WindowsMode : IDisposable
    {
        const string Key = @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
        readonly object? before;

        public WindowsMode(bool dark)
        {
            using var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key);
            before = k.GetValue("SystemUsesLightTheme");
            k.SetValue("SystemUsesLightTheme", dark ? 0 : 1, Microsoft.Win32.RegistryValueKind.DWord);
            Broadcast();
        }

        public void Dispose()
        {
            using var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key);
            if (before is null) k.DeleteValue("SystemUsesLightTheme", throwOnMissingValue: false);
            else k.SetValue("SystemUsesLightTheme", before, Microsoft.Win32.RegistryValueKind.DWord);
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
