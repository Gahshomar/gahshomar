using Gahshomar.Glance;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;
using Windows.ApplicationModel.Activation;

namespace Gahshomar;

public partial class App : Application
{
    public static new App? Current { get; private set; }
    public Options Options { get; }
    public AppHost Host { get; private set; } = null!;
    public MainWindow? Window { get; private set; }
    TrayIcon? tray;
    public DispatcherQueue Queue { get; private set; } = null!;

    public App(string[] args)
    {
        Options = Options.Parse(args);
        if (Options.Theme == "light") RequestedTheme = ApplicationTheme.Light;
        else if (Options.Theme == "dark") RequestedTheme = ApplicationTheme.Dark;
        InitializeComponent();
        Current = this;
        UnhandledException += (_, e) => Crash.Log(e.Exception);
    }

    protected override void OnLaunched(Microsoft.UI.Xaml.LaunchActivatedEventArgs args)
    {
        Queue = DispatcherQueue.GetForCurrentThread();
        Host = new AppHost(Options);
        WidgetServer.Start(Host);
        PaletteServer.Start(Host);
        tray = new TrayIcon(Host);
        Glances.Start(Host);
        var startup = AppInstance.GetCurrent().GetActivatedEventArgs().Kind == ExtendedActivationKind.StartupTask;
        // --tray: just the flyout, as a click on the icon gives (the tray icon's own tests).
        if (Options.Tray) tray.ShowFlyout();
        else if (!Options.ComServer && !Options.Background && !startup) Show(Options);
    }

    /// <summary>A second start was handed to this one (Jump List, Start menu, a terminal).</summary>
    public void OnRedirected(AppActivationArguments e)
    {
        var line = e.Data is ILaunchActivatedEventArgs l ? l.Arguments : null;
        var o = Options.Parse(Options.Split(line));
        Queue.TryEnqueue(() =>
        {
            if (quitting) return;
            if (o.Tray) tray?.ShowFlyout();
            // The Widgets board or the startup task started a second process: nothing to show.
            else if (!o.ComServer && !o.Background && e.Kind != ExtendedActivationKind.StartupTask) Show(o);
        });
    }

    /// <summary>Opens (or brings to the front) the window, then does what the start asked for.</summary>
    public void Show(Options o)
    {
        if (quitting) return;
        if (Window is null)
        {
            Window = new MainWindow(Host, Options);
            Window.Closed += (_, _) => Window = null;
        }
        Window.Present();
        Window.Run(o);
        Glances.WindowShown();
    }

    bool quitting;

    /// <summary>First the Jump List is saved without today's number, which takes three seconds at most. Only then are the
    /// windows closed: with the last one WinUI ends the message loop, and the process with it.</summary>
    public void Quit()
    {
        if (quitting) return;
        quitting = true;
        Glances.End().ContinueWith(_ => Queue.TryEnqueue(Leave), TaskScheduler.Default);
        // Whatever holds the windows or WinUI up, a person can quit: three seconds for the list, five for the rest.
        Task.Delay(TimeSpan.FromSeconds(8)).ContinueWith(_ =>
        {
            Crash.Log(new TimeoutException($"Quit did not end the app by itself: {stage}"));
            Environment.Exit(0);
        }, TaskScheduler.Default);
    }

    /// <summary>How far Quit came, for the log.</summary>
    volatile string stage = "the windows were not being closed yet";

    void Leave()
    {
        stage = "the icon or a window did not close, or WinUI went on after Exit";
        tray?.Dispose();
        WidgetServer.Stop();
        PaletteServer.Stop();
        Window?.Close();
        Exit();
    }
}

/// <summary>Writes an unexpected error next to the data, for the next start's tests to find.</summary>
static class Crash
{
    public static void Log(Exception e)
    {
        try
        {
            var dir = Windows.Storage.ApplicationData.Current.LocalFolder.Path;
            File.AppendAllText(Path.Combine(dir, "crash.log"), $"{DateTime.Now:O} {e}\n");
        }
        catch { }
    }
}
