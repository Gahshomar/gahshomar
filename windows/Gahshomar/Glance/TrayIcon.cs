using System.Runtime.InteropServices;
using System.Windows.Input;
using Gahshomar.Kit;
using H.NotifyIcon;
using Microsoft.UI.Xaml.Controls;

namespace Gahshomar.Glance;

/// <summary>The notification-area icon: today's Persian day number drawn into it, the Persian date
/// as its tooltip ("Gahshomar" and "27 Azar 1405"). A click opens the flyout; the right-click menu
/// opens the app, adds an event or quits.</summary>
public sealed class TrayIcon : IDisposable
{
    readonly AppHost host;
    readonly TaskbarIcon icon;
    readonly MenuFlyoutItem open = new(), add = new(), quit = new();
    TrayFlyout? flyout;
    IntPtr hicon;
    string drawn = "";
    bool failed;
    readonly Microsoft.UI.Dispatching.DispatcherQueueTimer retry;

    public TrayIcon(AppHost host)
    {
        this.host = host;
        open.Click += (_, _) => App.Current!.Show(new Options());
        add.Click += (_, _) => App.Current!.Show(new Options { NewEvent = true });
        quit.Click += (_, _) => App.Current!.Quit();
        var menu = new MenuFlyout();
        menu.Items.Add(open);
        menu.Items.Add(add);
        menu.Items.Add(new MenuFlyoutSeparator());
        menu.Items.Add(quit);
        icon = new TaskbarIcon
        {
            ContextMenuMode = ContextMenuMode.PopupMenu,
            ContextFlyout = menu,
            NoLeftClickDelay = true,
            LeftClickCommand = new Command(ShowFlyout),
        };
        retry = queue.CreateTimer();
        retry.Interval = TimeSpan.FromSeconds(2);
        retry.IsRepeating = false;
        retry.Tick += (_, _) => Update();
        Update();
        host.Changed += Update;
        // The taskbar's light or dark mode changes the icon's colours.
        Microsoft.Win32.SystemEvents.UserPreferenceChanged += (_, e) => queue.TryEnqueue(() => { drawn = ""; Update(); });
    }

    readonly Microsoft.UI.Dispatching.DispatcherQueue queue = Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread();

    /// <summary>Without a taskbar (the app started with Windows before it, or Explorer is starting
    /// again) the icon can't be made or changed: that must not end the app, so it tries again.</summary>
    void Update()
    {
        try
        {
            // The tooltip is only sent when it changes: one that was refused is sent again.
            if (failed) icon.ToolTipText = "";
            Draw();
            icon.ForceCreate(false);
            failed = false;
        }
        catch (Exception e)
        {
            if (!failed) Crash.Log(e);
            failed = true;
            drawn = "";
            retry.Start();
        }
    }

    void Draw()
    {
        var m = host.Model;
        var g = host.Glance();
        var t = m.T;
        open.Text = t.OpenApp;
        add.Text = t.NewEvent;
        quit.Text = t.Quit;
        // Tray labels show only the Persian date (the clock already shows the Gregorian one).
        icon.ToolTipText = t.App + "\n" + g.PersianDate(m.Today);
        var glyph = DayGlyph.For(m.Today, m.Prefs.Lang, m.Prefs.Names);
        var light = DateIcon.TaskbarIsLight();
        var key = $"{glyph}|{light}|{DateIcon.TraySize()}";
        if (key == drawn) return;
        drawn = key;
        using var bmp = DateIcon.Draw(glyph, DateIcon.TraySize(), light, withMonth: false);
        var h = bmp.GetHicon();
        if (!icon.UpdateIcon(System.Drawing.Icon.FromHandle(h)))
        {
            DestroyIcon(h);
            throw new InvalidOperationException("Windows refused the notification-area icon.");
        }
        if (hicon != IntPtr.Zero) DestroyIcon(hicon);
        hicon = h;
    }

    public void ShowFlyout()
    {
        flyout ??= new TrayFlyout(host);
        flyout.Toggle();
    }

    public void Dispose()
    {
        retry.Stop();
        icon.Dispose();
        flyout?.Exit();
        if (hicon != IntPtr.Zero) DestroyIcon(hicon);
    }

    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

    sealed class Command(Action run) : ICommand
    {
        public event EventHandler? CanExecuteChanged { add { } remove { } }
        public bool CanExecute(object? p) => true;
        public void Execute(object? p) => run();
    }
}
