using FlaUI.Core.AutomationElements;
using FlaUI.Core.Capturing;
using FlaUI.Core.Definitions;
using FlaUI.Core.Input;
using FlaUI.Core.Tools;
using FlaUI.Core.WindowsAPI;
using FlaUI.UIA3;

namespace Gahshomar.UITests;

/// <summary>The app's widgets in Windows' own Widgets board, on video. Windows Server has no board,
/// so this runs only in windows.yml's job on Windows 11 (GAHSHOMAR_WIDGETS_BOARD). Each stage
/// leaves a picture and the board's UI Automation tree.</summary>
public class WidgetsBoardTests
{
    [Fact]
    public void AddThemToTheBoard()
    {
        if (Environment.GetEnvironmentVariable("GAHSHOMAR_WIDGETS_BOARD") is null) Assert.Skip("run by windows.yml on Windows 11");
        // The app's own data, with the example events, for the widgets to show.
        // The job starts on Windows' first sign-in page, before there is a taskbar: the app opens
        // all the same, and its icon comes when the taskbar does.
        using var automation = new UIA3Automation();
        var desktop = automation.GetDesktop();
        using (var app = new App("en", ownData: true))
        {
            Stage(desktop, "0-start");
            PastSignInPage(desktop);
            Stage(desktop, "0-taskbar");
            App.Settle(3000);
            ShellTests.TrayIcon(app, Gahshomar.Kit.Strings.En.App);
        }
        PrepareBoard(desktop);
        using var film = new Recorder(Path.Combine(App.Videos, "widgets-en.mp4"), desktop.BoundingRectangle);
        film.Step("Windows + W opens the Widgets board");
        Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_W);
        App.Settle(6000);
        Stage(desktop, "1-board");
        var add = Named(desktop, "Add widgets", "Add a widget", "Add widget");
        Assert.True(add is not null, "no Add widgets button on the board (see screenshots/widgets-board)");
        film.Step("Add widgets");
        add!.Click(moveMouse: true);
        App.Settle(4000);
        Stage(desktop, "2-add");
        foreach (var (name, caption, n) in new[] { ("Persian date", "Pin “Persian date”", 3), ("Persian calendar", "Pin “Persian calendar”", 4) })
        {
            film.Step(caption);
            var item = Named(desktop, name);
            Assert.True(item is not null, $"the board does not offer \"{name}\"");
            item!.Click(moveMouse: true);
            App.Settle(2500);
            Stage(desktop, $"{n}-{name.Replace(' ', '-').ToLowerInvariant()}");
            Named(desktop, "Pin", "Pin widget")?.Click(moveMouse: true);
            App.Settle(2500);
            if (Named(desktop, "Persian calendar") is null && Named(desktop, "Add widgets", "Add a widget", "Add widget") is { } more) { more.Click(); App.Settle(3000); }
        }
        Keyboard.Type(VirtualKeyShort.ESCAPE);
        App.Settle(2500);
        film.Step("Today’s Persian date and the month on the board");
        Stage(desktop, "5-pinned");
        App.Settle(3000);
    }

    /// <summary>Clicks through "Choose privacy settings for your device" until the desktop is there.
    /// Its one button is first "Next, tab through all privacy settings to continue", then "Accept".</summary>
    static void PastSignInPage(AutomationElement desktop)
    {
        var end = DateTime.Now.AddMinutes(4);
        var tries = 0;
        for (var quiet = 0; quiet < 3;)
        {
            if (DateTime.Now > end)
            {
                Stage(desktop, "0-stuck");
                Assert.Fail("Windows' first sign-in page did not go away");
            }
            var page = desktop.FindFirstChild(cf => cf.ByClassName("UserOOBEWindowClass"));
            var button = desktop.FindAllChildren(cf => cf.ByClassName("Windows.UI.Core.CoreWindow"))
                .Select(w => w.FindFirstDescendant(cf => cf.ByAutomationId("OobeSettingsAcceptButton"))).FirstOrDefault(b => b is not null);
            if (button is not null)
            {
                // The page is above the app; the mouse when its own way of pressing does nothing.
                try { if (tries++ % 2 == 0) button.AsButton().Invoke(); else button.Click(moveMouse: true); } catch (Exception) { }
            }
            quiet = page is null && button is null && desktop.FindFirstChild(cf => cf.ByClassName("Shell_TrayWnd")) is not null ? quiet + 1 : 0;
            App.Settle(1500);
        }
    }

    /// <summary>A new Windows opens the board with "Install required dependencies" (its own parts,
    /// from the Store) and one button. Done before the film; the board is closed again after it.</summary>
    static void PrepareBoard(AutomationElement desktop)
    {
        AutomationElement? Install() => desktop.FindFirstChild(cf => cf.ByClassName("WindowsDashboard"))
            ?.FindFirstDescendant(cf => cf.ByAutomationId("PrimaryButton").And(cf.ByName("Install")));
        // Other programs' windows are not part of the picture.
        Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_M);
        App.Settle(1500);
        Keyboard.TypeSimultaneously(VirtualKeyShort.LWIN, VirtualKeyShort.KEY_W);
        App.Settle(10000);
        Stage(desktop, "1-first");
        if (Install() is { } button)
        {
            button.Click(moveMouse: true);
            Retry.WhileNotNull(Install, TimeSpan.FromMinutes(5), TimeSpan.FromSeconds(5));
            App.Settle(15000);
            Stage(desktop, "1-installed");
            Assert.True(Install() is null, "Windows did not install the Widgets board's own parts");
        }
        Keyboard.Type(VirtualKeyShort.ESCAPE);
        App.Settle(3000);
    }

    static AutomationElement? Named(AutomationElement desktop, params string[] names) =>
        Retry.WhileNull(() => desktop.FindAllChildren().SelectMany(w => names.Select(n =>
                w.FindFirstDescendant(cf => cf.ByName(n, PropertyConditionFlags.IgnoreCase | PropertyConditionFlags.MatchSubstring)
                    .And(cf.ByControlType(ControlType.Button).Or(cf.ByControlType(ControlType.ListItem)).Or(cf.ByControlType(ControlType.TreeItem)).Or(cf.ByControlType(ControlType.MenuItem))))))
            .FirstOrDefault(e => e is not null), TimeSpan.FromSeconds(10)).Result;

    static void Stage(AutomationElement desktop, string name)
    {
        var dir = Path.Combine(App.Shots, "widgets-board");
        Directory.CreateDirectory(dir);
        Capture.Screen().ToFile(Path.Combine(dir, name + ".png"));
        var lines = new List<string>();
        void Walk(AutomationElement e, int depth)
        {
            if (depth > 40 || lines.Count > 3000) return;
            try { lines.Add($"{new string(' ', depth * 2)}{e.Properties.ControlType.ValueOrDefault} id='{e.Properties.AutomationId.ValueOrDefault}' name='{e.N()}' class='{e.Properties.ClassName.ValueOrDefault}' {e.Properties.BoundingRectangle.ValueOrDefault}"); }
            catch (Exception x) { lines.Add(x.Message); return; }
            foreach (var c in e.FindAllChildren()) Walk(c, depth + 1);
        }
        try { Walk(desktop, 0); } catch (Exception x) { lines.Add(x.Message); }
        File.WriteAllLines(Path.Combine(dir, name + ".txt"), lines);
    }
}
