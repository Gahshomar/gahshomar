using System.Text.Json;
using Gahshomar.Core;

namespace Gahshomar.Kit;

/// <summary>A read-only view of the app's data for the glance surfaces (tray, widgets, Jump List).
/// They show the Persian date only: Windows already shows the Gregorian one.</summary>
public sealed class GlanceData
{
    public Prefs Prefs { get; }
    public Fmt Fmt { get; }
    public EventBook Book { get; }
    public Weekday WeekStart => CoreExtensions.WeekdayFromIndex(Prefs.Week);

    public GlanceData(IAppStore store, IEnumerable<string> languages)
    {
        Prefs = Prefs.Load(store, Prefs.Defaults(languages));
        Fmt = new Fmt(Prefs.Lang, Prefs.Names);
        EventBook? book = null;
        if (store.Get(AppModel.Keys.Events) is { } s) { try { book = EventBook.FromJson(s); } catch (CoreException) { } }
        Book = book ?? new EventBook();
    }

    /// <param name="Key">The event's id or the occasion's name in the core.</param>
    public sealed record Upcoming(string Id, string Key, ItemKind Kind, string Title, string Date, string When, string Countdown, int Days);

    /// <summary>The next <paramref name="count"/> events and occasions from today, each once.</summary>
    public List<Upcoming> UpcomingFrom(string today, int count) => UpcomingFrom(today, count, GahshomarCore.ComingUpDays());

    public List<Upcoming> UpcomingFrom(string today, int count, uint days)
    {
        var t = Fmt.T;
        var seen = new HashSet<string>();
        var list = new List<Upcoming>();
        foreach (var it in Book.Upcoming(today, days, Prefs.Occasions))
        {
            if (list.Count >= count) break;
            var key = (it.Kind == ItemKind.Event ? "e:" : "o:") + it.Id;
            if (!seen.Add(key)) continue;
            var n = GahshomarCore.DaysBetween(today, it.Date);
            var rel = n == 0 ? t.TodayW : n == 1 ? t.Tomorrow : t.InDays(Fmt.Days(n));
            var title = it.Kind == ItemKind.Event ? (Book.Get(it.Id) is { } e ? Fmt.Title(e) : "") : Fmt.Occasion(it.Id);
            list.Add(new Upcoming(key, it.Id, it.Kind, title, it.Date, Fmt.DayMonth(it.Date, CalendarKind.Persian), rel, n));
        }
        return list;
    }

    /// <summary>"27 Azar 1405" (Persian digits in Persian).</summary>
    public string PersianDate(string iso) => Fmt.Long(iso, CalendarKind.Persian);
}

/// <summary>Text drawn in icon-sized surfaces (tray icon, taskbar overlay, Jump List, small widget):
/// today's Persian day of the month, and the month's name where it fits. Never a plain calendar glyph.</summary>
public sealed record DayGlyph(string Day, string Month)
{
    public static DayGlyph For(string today, AppLang lang, MonthNames names)
    {
        var p = GahshomarCore.YmdOf(today, CalendarKind.Persian);
        return new DayGlyph(GahshomarCore.FormatNumber(p.Day, lang.Core()),
            GahshomarCore.MonthName(CalendarKind.Persian, p.Month, lang.Core(), names));
    }
}

/// <summary>What the interactive large widget and the tray flyout grid show: a month (‹ › change
/// it, Today goes back, the switch picks Persian or Gregorian) or, after a click on its title, that
/// year's 12 months. Kept in the store; a new day starts again on today's Persian month.</summary>
public sealed record WidgetMonth
{
    public bool Persian { get; init; } = true;
    public int Year { get; init; }
    public int Month { get; init; }
    /// <summary>"days" or "months".</summary>
    public string Mode { get; init; } = "days";
    /// <summary>The day this was saved on.</summary>
    public string On { get; init; } = "";

    public const string Key = "widget.month.v1";

    public static WidgetMonth Start(string today)
    {
        var m = GahshomarCore.MonthOf(CalendarKind.Persian, today);
        return new WidgetMonth { Persian = true, Year = m.Year, Month = m.Number, Mode = "days", On = today };
    }

    public static WidgetMonth Load(IAppStore store, string today)
    {
        try
        {
            var w = store.Get(Key) is { } s ? JsonSerializer.Deserialize<WidgetMonth>(s) : null;
            return w is not null && w.On == today ? w : Start(today);
        }
        catch (JsonException) { return Start(today); }
    }

    public void Save(IAppStore store) => store.Set(Key, JsonSerializer.Serialize(this));

    public CalendarKind Calendar => Persian ? CalendarKind.Persian : CalendarKind.Gregorian;
    public Month Value => GahshomarCore.MakeMonth(Calendar, Year, (byte)Month);

    WidgetMonth With(Month m) => this with { Year = m.Year, Month = m.Number };

    /// <summary>‹ or ›: a month in the month view, a year in the months view.</summary>
    public WidgetMonth Step(int delta)
    {
        try
        {
            var m = Value;
            if (Mode == "months") return With(GahshomarCore.MonthWithYear(m, m.Year + delta));
            return With(delta > 0 ? GahshomarCore.NextMonth(m) : GahshomarCore.PrevMonth(m));
        }
        catch (CoreException) { return this; }
    }

    /// <summary>Today's month, in the calendar shown now.</summary>
    public WidgetMonth GoToday(string today)
    {
        var s = Start(today);
        return Persian ? s : s.With(GahshomarCore.MonthOf(CalendarKind.Gregorian, today)) with { Persian = false };
    }

    /// <summary>Persian or Gregorian: shows the month that holds the picked day, or today when none
    /// is picked, whatever month ‹ › had opened (rule calendar-switch-keeps-day).</summary>
    public WidgetMonth SetCalendar(bool persian, string? picked = null)
    {
        if (persian == Persian) return this;
        var next = this with { Persian = persian };
        return next.With(GahshomarCore.MonthOf(next.Calendar, picked ?? On));
    }

    public WidgetMonth ShowMonths() => this with { Mode = "months" };
    /// <summary>A month of the 12: its days. A month that the first or the last year of the core's
    /// range does not have changes nothing, so that <see cref="Value"/> is always a month there is.</summary>
    public WidgetMonth Pick(int n)
    {
        if (n is < 1 or > 12) return this;
        try { return With(GahshomarCore.MakeMonth(Calendar, Year, (byte)n)) with { Mode = "days" }; }
        catch (CoreException) { return this; }
    }
}
