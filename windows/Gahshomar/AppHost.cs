using Gahshomar.Kit;
using Microsoft.UI.Dispatching;
using Windows.Storage;

namespace Gahshomar;

/// <summary>What the window, the tray, the widgets and the Jump List share: one store, one model,
/// and the clock. Everything runs on the UI thread except the widget provider's reads.</summary>
public sealed class AppHost
{
    public FileStore Store { get; }
    public AppModel Model { get; }
    public Func<string> Clock { get; }
    public string[] Languages { get; }
    readonly DispatcherQueueTimer timer;
    readonly FileSystemWatcher? watcher;
    bool reloading;

    /// <summary>After any change to the data, the settings or the day.</summary>
    public event Action? Changed;

    public AppHost(Options o)
    {
        var dir = o.Data ?? ApplicationData.Current.LocalFolder.Path;
        var path = Path.Combine(dir, "gahshomar.json");
        if (o.Reset)
        {
            foreach (var f in new[] { path, path + ".unreadable" }) if (File.Exists(f)) File.Delete(f);
        }
        Store = new FileStore(path);
        Languages = o.Lang is { } l ? [l] : Windows.System.UserProfile.GlobalizationPreferences.Languages.ToArray();
        if (o.Demo && Store.Get(AppModel.Keys.Events) is null)
            Demo.Seed(Store, AppLangs.Detect(Languages).Lang);
        Clock = o.Today is { } t ? () => t : AppModel.LocalToday;
        Model = new AppModel(Store, Languages, Clock);
        if (o.NoTour) Model.TourSeen = true;
        if (o.Pins is { } pins)
        {
            Model.ClearPins();
            foreach (var d in pins)
            {
                Model.Select(d);
                if (!Model.IsPinned) Model.TogglePin();
            }
            Model.GoToday();
        }
        Model.Changed += () => { if (!reloading) Changed?.Invoke(); };

        // A new day (midnight, after sleep, a changed clock or time zone): checked every 20 seconds,
        // which costs nothing and needs no event for each case, and no timer set for midnight that
        // a new zone would leave at the wrong hour. The clock reads the zone afresh each time
        // (AppModel.LocalToday).
        timer = DispatcherQueue.GetForCurrentThread().CreateTimer();
        timer.Interval = TimeSpan.FromSeconds(20);
        timer.Tick += (_, _) => { if (Model.RefreshToday()) Changed?.Invoke(); };
        timer.Start();

        // The data file was held when the app started: take the data back as soon as it is free.
        if (Store.Unread)
        {
            var retry = DispatcherQueue.GetForCurrentThread().CreateTimer();
            retry.Interval = TimeSpan.FromSeconds(1);
            retry.Tick += (t, _) => { Reload(); if (!Store.Unread) t.Stop(); };
            retry.Start();
        }

        // The widget provider runs in this process too, but a second process (an older one still
        // closing) may write the file: pick that up.
        try
        {
            watcher = new FileSystemWatcher(dir, "gahshomar.json") { NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName };
            var q = DispatcherQueue.GetForCurrentThread();
            watcher.Changed += (_, _) => q.TryEnqueue(Reload);
            watcher.Renamed += (_, _) => q.TryEnqueue(Reload);
            watcher.EnableRaisingEvents = true;
        }
        catch (Exception e) when (e is IOException or ArgumentException) { }
    }

    void Reload()
    {
        reloading = true;
        bool changed;
        try { changed = Model.Reload(); } finally { reloading = false; }
        if (changed) Changed?.Invoke();
    }

    public GlanceData Glance() => new(Store, Languages);
}
