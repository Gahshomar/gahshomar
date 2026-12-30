using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;
using Gahshomar.Core;

namespace Gahshomar.Kit;

/// <summary>The user's settings. Saved as JSON; missing fields fall back to the language's defaults.</summary>
public sealed record Prefs
{
    [JsonPropertyName("lang")] public string LangCode { get; init; } = "en";
    /// <summary>The calendar the month grid shows: "persian" or "gregorian".</summary>
    [JsonPropertyName("calendar")] public string Calendar { get; init; } = "persian";
    [JsonPropertyName("occasions")] public bool Occasions { get; init; } = true;
    /// <summary>First day of the week: 6 Saturday, 0 Sunday, 1 Monday.</summary>
    [JsonPropertyName("week")] public int Week { get; init; } = 6;
    [JsonPropertyName("afghanNames")] public bool AfghanNames { get; init; }

    [JsonIgnore] public AppLang Lang => AppLangs.Parse(LangCode);
    [JsonIgnore] public CalendarKind Cal => Calendar == "gregorian" ? CalendarKind.Gregorian : CalendarKind.Persian;
    [JsonIgnore] public MonthNames Names => AfghanNames ? MonthNames.Afghan : MonthNames.Iranian;

    public static Prefs Defaults(IEnumerable<string> tags)
    {
        var (lang, afghan) = AppLangs.Detect(tags);
        return new Prefs
        {
            LangCode = lang.Code(),
            Calendar = lang.MainCalendar() == CalendarKind.Persian ? "persian" : "gregorian",
            Occasions = true, Week = lang.WeekStart(), AfghanNames = afghan,
        };
    }

    /// <summary>The saved settings, read one by one: one that can't be read costs only itself.</summary>
    /// <param name="prefs">What to use for settings that are missing or can't be read.</param>
    /// <param name="keepCopy">Keep a copy of what could not be read, before the app saves over it.</param>
    public static Prefs Load(IAppStore store, Prefs prefs, bool keepCopy = false)
    {
        var s = store.Get(AppModel.Keys.Prefs);
        if (s is null) return prefs;
        JsonObject? saved = null;
        try { saved = JsonNode.Parse(s) as JsonObject; } catch (JsonException) { }
        var unreadable = saved is null;
        foreach (var (name, value) in saved?.ToArray() ?? [])
        {
            var with = (JsonObject)JsonSerializer.SerializeToNode(prefs)!;
            if (!with.ContainsKey(name)) continue;
            with[name] = value?.DeepClone();
            try { if (value is not null) prefs = with.Deserialize<Prefs>()!; else unreadable = true; }
            catch (JsonException) { unreadable = true; }
        }
        if (unreadable && keepCopy) store.Set(AppModel.Keys.Prefs + ".unreadable", s);
        return prefs;
    }
}

/// <summary>One row of the selected day's list: something on that day or after it.</summary>
/// <param name="EventId">The user's event id; null for an occasion.</param>
/// <param name="Countdown">"This day", "Today", "Tomorrow" or "in 33 days".</param>
/// <param name="Soon">True for "This day" / "Today" / "Tomorrow" (shown in the accent colour).</param>
public sealed record DayRow(string Id, string Date, ItemKind Kind, string? EventId, string Title, string Subtitle,
    string Countdown, bool Soon);

/// <summary>One row of the pinned dates.</summary>
/// <param name="FromPrevious">Days from the row before, as text ("3 days"); empty on the first row.</param>
/// <param name="Items">What is on that day (event and occasion titles).</param>
public sealed record PinnedRow(string Date, string Weekday, string Persian, string Gregorian, string FromPrevious,
    IReadOnlyList<(ItemKind Kind, string Title)> Items);

/// <summary>The app's state and everything it can do, without any UI. All date logic is the core's.</summary>
public sealed class AppModel
{
    public static class Keys
    {
        public const string Events = "events.v2";
        public const string Prefs = "prefs.v1";
        public const string Pins = "pins.v1";
        public const string TourSeen = "tourSeen.v1";
        public const string Panes = "panes.v1";
    }

    readonly IAppStore store;
    readonly Func<string> clock;

    public string Today { get; private set; }
    public string Selected { get; private set; }
    public Month Month { get; private set; }
    public Prefs Prefs { get; private set; }
    public List<string> Pins { get; private set; }
    /// <summary>True on the very first launch (no saved data): the app then shows the tour.</summary>
    public bool FirstLaunch { get; }
    public EventBook Book { get; private set; }

    /// <summary>Raised after every change, so the screen can draw itself again.</summary>
    public event Action? Changed;

    /// <param name="languages">The system's preferred languages, for the first launch.</param>
    /// <param name="clock">Today's date as ISO text (the core never reads the clock).</param>
    public AppModel(IAppStore store, IEnumerable<string> languages, Func<string>? clock = null)
    {
        this.store = store;
        this.clock = clock ?? LocalToday;
        Today = this.clock();

        var savedEvents = store.Get(Keys.Events);
        FirstLaunch = savedEvents is null && store.Get(Keys.Prefs) is null;
        if (savedEvents is not null)
        {
            Book = LoadEvents(savedEvents) ?? new EventBook();
        }
        else
        {
            Book = EventBook.WithWelcome(Today);
        }

        Prefs = Prefs.Load(store, Prefs.Defaults(languages), keepCopy: true);
        Selected = Today;
        Month = GahshomarCore.MonthOf(Prefs.Cal, Today);
        Pins = LoadPins() ?? [Today];
        Save();
    }

    /// <summary>The saved events; null when they can't be read (a copy is kept before the app saves
    /// over them).</summary>
    EventBook? LoadEvents(string saved)
    {
        try { return EventBook.FromJson(saved); }
        catch (CoreException)
        {
            store.Set(Keys.Events + ".unreadable", saved);
            return null;
        }
    }

    /// <summary>The saved pins, without any that is not a real date; null when there are none saved
    /// or they are not a list. A copy is kept of what could not be read.</summary>
    List<string>? LoadPins()
    {
        var s = store.Get(Keys.Pins);
        if (s is null) return null;
        List<string?>? saved = null;
        try { saved = JsonSerializer.Deserialize<List<string?>>(s); } catch (JsonException) { }
        var real = saved?.OfType<string>().Where(IsDate).ToList();
        if (saved is null || real?.Count != saved.Count) store.Set(Keys.Pins + ".unreadable", s);
        return real;
    }

    static bool IsDate(string iso)
    {
        try { GahshomarCore.WeekdayOf(iso); return true; }
        catch (CoreException) { return false; }
    }

    /// <summary>Today in the PC's time zone, as ISO text. .NET reads the time zone once and keeps
    /// it for as long as the app runs, and nothing tells it when Windows' zone changes. The tray
    /// icon, the widgets and the Command Palette entry run for weeks: after a flight they would
    /// show the old zone's day until the app was started again. So the kept zone is dropped before
    /// each reading, and every surface that asks here gets the zone the PC is in now.</summary>
    public static string LocalToday()
    {
        TimeZoneInfo.ClearCachedData();
        return DateTime.Now.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
    }

    // derived

    public Fmt Fmt => new(Prefs.Lang, Prefs.Names);
    public Strings T => Prefs.Lang.Strings();
    public CalendarKind Cal => Prefs.Cal;
    public Weekday WeekStart => CoreExtensions.WeekdayFromIndex(Prefs.Week);
    public bool IsPinned => Pins.Contains(Selected);
    public bool HasSamples => Book.HasSamples();
    public YearlyEvent[] Events => Book.Events();

    public MonthGrid Grid => Book.MonthGrid(Month, WeekStart, Today, Prefs.Occasions);

    /// <summary>The selected day's events and occasions, then everything in the 60 days after it, each once.</summary>
    public List<DayRow> DayRows
    {
        get
        {
            var f = Fmt; var t = f.T; var c = Cal;
            var items = Book.Upcoming(Selected, GahshomarCore.ComingUpDays(), Prefs.Occasions);
            var seen = new HashSet<string>();
            var rows = new List<DayRow>();
            var relative = Selected == Today;
            for (var i = 0; i < items.Length; i++)
            {
                var it = items[i];
                var key = (it.Kind == ItemKind.Event ? "e:" : "o:") + it.Id;
                if (!seen.Add(key)) continue;
                var n = GahshomarCore.DaysBetween(Selected, it.Date);
                var ev = it.Kind == ItemKind.Event ? Book.Get(it.Id) : null;
                var title = it.Kind == ItemKind.Event ? (ev is null ? "" : f.Title(ev)) : f.Occasion(it.Id);
                var sub = new List<string>();
                if (n != 0) sub.Add(f.DayMonth(it.Date, c) + f.Sep + f.Weekday(it.Date, true) + " " + f.DayMonth(it.Date, c.Other()));
                sub.Add(ev is not null ? f.Years(it.Ordinal) : t.Occasion);
                string countdown; bool soon;
                if (n == 0) { countdown = relative ? t.TodayW : t.ThisDay; soon = true; }
                else if (n == 1 && relative) { countdown = t.Tomorrow; soon = true; }
                else { countdown = t.InDays(f.Days(n)); soon = false; }
                rows.Add(new DayRow($"{key}@{it.Date}#{i}", it.Date, it.Kind, ev?.Id, title,
                    string.Join(f.Sep, sub.Where(s => s.Length > 0)), countdown, soon));
            }
            return rows;
        }
    }

    public List<PinnedRow> PinnedRows
    {
        get
        {
            var f = Fmt;
            return GahshomarCore.PinRows(Pins.ToArray()).Select(r => new PinnedRow(
                r.Date, f.Weekday(r.Date), f.Long(r.Date, CalendarKind.Persian), f.Long(r.Date, CalendarKind.Gregorian),
                r.FromPrevious is { } n ? f.Days(n) : "",
                Book.ItemsOn(r.Date, Prefs.Occasions).Select(it => (it.Kind,
                    it.Kind == ItemKind.Event ? (Book.Get(it.Id) is { } e ? f.Title(e) : "") : f.Occasion(it.Id))).ToList()
            )).ToList();
        }
    }

    /// <summary>Reads the events, settings and pins again from the store, keeping the month and day
    /// on screen (after another process changed the file). Returns whether anything changed.</summary>
    public bool Reload()
    {
        if (store is FileStore fs && !fs.Reload()) return false;
        if (store.Get(Keys.Events) is { } s && LoadEvents(s) is { } book) Book = book;
        var saved = Prefs.Load(store, Prefs, keepCopy: true);
        var calendarChanged = saved.Cal != Prefs.Cal;
        Prefs = saved;
        if (calendarChanged) Month = GahshomarCore.MonthOf(saved.Cal, Selected);
        if (LoadPins() is { } p) Pins = p;
        Changed?.Invoke();
        return true;
    }

    // navigation

    /// <summary>Picks up a new day after midnight. Returns whether the day changed.</summary>
    public bool RefreshToday()
    {
        var n = clock();
        if (n == Today) return false;
        if (Selected == Today) { Selected = n; Month = GahshomarCore.MonthOf(Cal, n); }
        Today = n;
        Changed?.Invoke();
        return true;
    }

    public void Select(string iso)
    {
        Selected = iso;
        Month = GahshomarCore.MonthOf(Cal, iso);
        Changed?.Invoke();
    }

    public void GoToday() { RefreshToday(); Select(Today); }

    public void SetCalendar(CalendarKind c)
    {
        Prefs = Prefs with { Calendar = c == CalendarKind.Gregorian ? "gregorian" : "persian" };
        Month = GahshomarCore.MonthOf(c, Selected);
        Save();
    }

    public void ShowMonth(Month m)
    {
        Month = m;
        // Keep the selected day of the month where it exists (31 Shahrivar -> 30 Mehr).
        var dom = GahshomarCore.YmdOf(Selected, m.Calendar).Day;
        Selected = GahshomarCore.ClampDay(m, dom);
        Changed?.Invoke();
    }

    // The core has no month past either end of its range (1 Farvardin 1178 to the end of 3000),
    // and the first and the last year of each calendar lack some months: there it throws, and
    // the step or the choice changes nothing. These are called straight from buttons and keys,
    // where an exception would close the app.
    public void NextMonth() => ShowIfThere(() => GahshomarCore.NextMonth(Month));
    public void PreviousMonth() => ShowIfThere(() => GahshomarCore.PrevMonth(Month));
    public void SetMonth(int number)
    {
        if (number is >= 1 and <= 12) ShowIfThere(() => GahshomarCore.MakeMonth(Month.Calendar, Month.Year, (byte)number));
    }
    public void SetYear(int year) => ShowIfThere(() => GahshomarCore.MonthWithYear(Month, year));

    void ShowIfThere(Func<Month> month)
    {
        Month m;
        try { m = month(); } catch (CoreException) { return; }
        ShowMonth(m);
    }

    /// <summary>The years the year picker offers: years of the shown calendar in which every month has
    /// a page, so that a year chosen there always opens. The first and the last year of the core's
    /// range lack some months; the arrows reach them.</summary>
    public (int First, int Last) YearRange => Month.Calendar == CalendarKind.Persian ? (1179, 2999) : (1800, 3620);

    // pins

    public void TogglePin()
    {
        if (!Pins.Remove(Selected)) Pins.Add(Selected);
        Save();
    }
    public void Unpin(string iso) { Pins.Remove(iso); Save(); }
    public void MovePin(int from, int to)
    {
        if (from < 0 || from >= Pins.Count || to < 0 || to >= Pins.Count || from == to) return;
        var d = Pins[from];
        Pins.RemoveAt(from);
        Pins.Insert(to, d);
        Save();
    }
    /// <summary>Puts the pins in this order (after a drag in the table).</summary>
    public void SetPinOrder(IEnumerable<string> order)
    {
        var o = order.ToList();
        if (o.Count != Pins.Count || o.Except(Pins).Any()) return;
        Pins = o;
        Save();
    }
    public void ClearPins() { Pins = []; Save(); }

    // events

    static string NewId() => "e" + Base36(DateTimeOffset.UtcNow.ToUnixTimeMilliseconds());
    static string Base36(long n)
    {
        const string d = "0123456789abcdefghijklmnopqrstuvwxyz";
        var s = "";
        do { s = d[(int)(n % 36)] + s; n /= 36; } while (n > 0);
        return s;
    }

    /// <summary>A new event on the selected day's Persian date.</summary>
    public YearlyEvent DraftEvent()
    {
        var p = GahshomarCore.YmdOf(Selected, CalendarKind.Persian);
        // A yearly event is on a day of today's calendar: 32 Khordad 1302 starts one on 31 Khordad.
        var day = Math.Min(p.Day, GahshomarCore.MaxMonthLength(CalendarKind.Persian, p.Month));
        return new YearlyEvent(NewId(), "", null, CalendarKind.Persian, p.Month, day, null, 1, "", false);
    }

    /// <summary>Saves an event (new or changed). Returns the core's objection, or null when saved.
    /// <paramref name="original"/> is the event as it was before editing, if any.</summary>
    public EventProblem? SaveEvent(YearlyEvent e, YearlyEvent? original)
    {
        var rec = e with { Title = e.Title.Trim(), Note = e.Note.Trim() };
        if (original is { Sample: true } o)
        {
            // A sample keeps its two-language title while the user leaves the title alone; one the
            // user makes their own gets a fresh id, so it cannot clash with another device's example.
            rec = rec.Title == Fmt.Title(o)
                ? rec with { Title = o.Title, TitleEn = o.TitleEn, Sample = true }
                : rec with { Id = NewId(), TitleEn = null, Sample = false };
        }
        EventProblem? problem;
        try { problem = Book.Upsert(rec, Today); } catch (CoreException) { return EventProblem.BadId; }
        if (problem is not null) return problem;
        if (original is not null && original.Id != rec.Id) Book.Remove(original.Id);
        Save();
        return null;
    }

    /// <summary>Checks an event as typed, without saving it.</summary>
    public EventProblem? Validate(YearlyEvent e)
    {
        try { return GahshomarCore.ValidateEvent(e, Today); } catch (CoreException) { return EventProblem.BadYear; }
    }

    public void DeleteEvent(string id) { Book.Remove(id); Save(); }
    public void RemoveSamples() { Book.RemoveSamples(); Save(); }
    public YearlyEvent? Event(string id) => Book.Get(id);

    /// <summary>The next few returns of an event, from today (for the editor's preview).</summary>
    public List<Occurrence> Preview(YearlyEvent e, int count = 4)
    {
        try { return GahshomarCore.Occurrences(e, Today, GahshomarCore.AddDays(Today, 365 * 5)).Take(count).ToList(); }
        catch (CoreException) { return []; }
    }

    // export and backup

    /// <summary>The .ics text of the events with these ids (all when empty).</summary>
    public IcsExport ExportIcs(IEnumerable<string> ids, int years, bool reminders, DateTimeOffset? now = null)
    {
        var stamp = (now ?? DateTimeOffset.UtcNow).UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'", System.Globalization.CultureInfo.InvariantCulture);
        var opts = new IcsOptions(Today, (uint)years, reminders, Prefs.Lang.Core(), Prefs.Names, stamp);
        return Book.ExportIcs(ids.ToArray(), opts);
    }

    public string BackupJson() => Book.ToBackupJson();

    /// <summary>Adds the events of a backup that are not here yet; returns how many, or null if the
    /// text is not a backup.</summary>
    public int? Restore(string json)
    {
        try
        {
            var n = (int)Book.MergeBackup(json);
            Save();
            return n;
        }
        catch (CoreException) { return null; }
    }

    // settings

    public void SetLanguage(AppLang l) { Prefs = Prefs with { LangCode = l.Code(), Week = l.WeekStart() }; Save(); }
    public void SetWeekStart(int w) { Prefs = Prefs with { Week = w }; Save(); }
    public void SetAfghanNames(bool on) { Prefs = Prefs with { AfghanNames = on }; Save(); }
    public void SetOccasions(bool on) { Prefs = Prefs with { Occasions = on }; Save(); }

    public bool TourSeen
    {
        get => store.Get(Keys.TourSeen) == "1";
        set => store.Set(Keys.TourSeen, value ? "1" : null);
    }

    public string? Get(string key) => store.Get(key);
    public void Set(string key, string? value) => store.Set(key, value);

    void Save()
    {
        store.Set(Keys.Events, Book.ToJson());
        store.Set(Keys.Prefs, JsonSerializer.Serialize(Prefs));
        store.Set(Keys.Pins, JsonSerializer.Serialize(Pins));
        Changed?.Invoke();
    }
}
