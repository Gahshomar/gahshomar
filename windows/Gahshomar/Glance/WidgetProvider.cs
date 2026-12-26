using System.Collections.Concurrent;
using Gahshomar.Kit;

using Microsoft.Windows.Widgets;
using Microsoft.Windows.Widgets.Providers;

namespace Gahshomar.Glance;

/// <summary>The Widgets board provider. "Today" (small, medium): today's Persian date, and in the
/// medium size what is coming up and New yearly event. "Month" (large): the month with quick
/// controls (Persian | Gregorian, ‹ ›, Today; the month's name swaps the grid for a 3×4 month grid).
/// Cards are built by <see cref="WidgetCards"/>; calls come from the board on any thread.</summary>
public sealed class WidgetProvider : IWidgetProvider
{
    readonly AppHost host;
    readonly ConcurrentDictionary<string, (string Definition, WidgetSize Size, bool Active)> widgets = new();
    readonly ConcurrentDictionary<string, WidgetMonth> months = new();
    readonly ConcurrentDictionary<string, string> picked = new();
    readonly Microsoft.UI.Dispatching.DispatcherQueue queue = Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread();

    public WidgetProvider(AppHost host)
    {
        this.host = host;
        host.Changed += UpdateAll;
    }

    /// <summary>Widgets pinned before this start.</summary>
    public void Recover()
    {
        foreach (var info in WidgetManager.GetDefault().GetWidgetInfos() ?? [])
        {
            var c = info.WidgetContext;
            widgets[c.Id] = (c.DefinitionId, c.Size, c.IsActive);
        }
        UpdateAll();
    }

    public void CreateWidget(WidgetContext c)
    {
        widgets[c.Id] = (c.DefinitionId, c.Size, true);
        Update(c.Id);
    }

    public void DeleteWidget(string id, string customState)
    {
        widgets.TryRemove(id, out _);
        months.TryRemove(id, out _);
        picked.TryRemove(id, out _);
    }

    public void OnActionInvoked(WidgetActionInvokedArgs a)
    {
        var id = a.WidgetContext.Id;
        var today = host.Clock();
        var m = months.GetOrAdd(id, _ => WidgetMonth.Start(today));
        var data = a.Data ?? "";
        switch (a.Verb)
        {
            case "prev": m = m.Step(-1); break;
            case "next": m = m.Step(1); break;
            case "today": m = m.GoToday(today); picked.TryRemove(id, out _); break;
            case "persian": m = m.SetCalendar(true, picked.GetValueOrDefault(id)); break;
            case "gregorian": m = m.SetCalendar(false, picked.GetValueOrDefault(id)); break;
            case "months": m = m.ShowMonths(); break;
            case "pick": if (int.TryParse(WidgetCards.Arg(data, "month"), out var n)) m = m.Pick(n); break;
            case "day": if (WidgetCards.Arg(data, "date") is { } d) picked[id] = d; break;
            case "new": queue.TryEnqueue(() => App.Current!.Show(new Options { NewEvent = true })); break;
            case "open": queue.TryEnqueue(() => App.Current!.Show(new Options { Select = WidgetCards.Arg(data, "date") })); break;
        }
        months[id] = m;
        Update(id);
    }

    public void OnWidgetContextChanged(WidgetContextChangedArgs a)
    {
        var c = a.WidgetContext;
        widgets[c.Id] = (c.DefinitionId, c.Size, c.IsActive);
        Update(c.Id);
    }

    public void Activate(WidgetContext c)
    {
        widgets[c.Id] = (c.DefinitionId, c.Size, true);
        Update(c.Id);
    }

    public void Deactivate(string id)
    {
        if (widgets.TryGetValue(id, out var w)) widgets[id] = w with { Active = false };
    }

    public void UpdateAll()
    {
        foreach (var id in widgets.Keys) Update(id);
    }

    void Update(string id)
    {
        if (!widgets.TryGetValue(id, out var w)) return;
        try
        {
            var today = host.Clock();
            var g = host.Glance();
            var m = months.GetOrAdd(id, _ => WidgetMonth.Start(today));
            if (m.On != today) months[id] = m = WidgetMonth.Start(today);
            var card = w.Definition == "Month"
                ? WidgetCards.Month(g, today, m, picked.TryGetValue(id, out var p) ? p : today)
                : WidgetCards.Today(g, today, w.Size == WidgetSize.Small);
            WidgetManager.GetDefault().UpdateWidget(new WidgetUpdateRequestOptions(id) { Template = card, Data = "{}" });
        }
        catch (Exception e) { Crash.Log(e); }
    }
}
