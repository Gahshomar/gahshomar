using Gahshomar.Core;
using Gahshomar.Kit;
using Xunit;

namespace Gahshomar.Kit.Tests;

public class AppModelTests
{
    static AppModel Model(IAppStore? store = null, string[]? langs = null, string today = "2026-12-18") =>
        new(store ?? new MemoryStore(), langs ?? ["en-US"], () => today);

    [Fact]
    public void LanguageDetection()
    {
        Assert.Equal(AppLang.Fa, AppLangs.Detect(["fa-IR"]).Lang);
        Assert.False(AppLangs.Detect(["fa-IR"]).Afghan);
        Assert.True(AppLangs.Detect(["fa-AF"]).Afghan);
        Assert.True(AppLangs.Detect(["fa-Arab-AF"]).Afghan);
        Assert.Equal(AppLang.Fa, AppLangs.Detect(["prs"]).Lang);
        Assert.True(AppLangs.Detect(["prs-AF"]).Afghan);
        Assert.Equal(AppLang.Fa, AppLangs.Detect(["de-CH", "fa"]).Lang);
        Assert.Equal(AppLang.En, AppLangs.Detect(["de-CH", "en-GB"]).Lang);
        Assert.Equal(AppLang.En, AppLangs.Detect(["ja"]).Lang);
        Assert.Equal(AppLang.En, AppLangs.Detect([]).Lang);
    }

    [Fact]
    public void FirstLaunchFollowsSystemLanguage()
    {
        var fa = Model(langs: ["fa-IR"]);
        Assert.True(fa.FirstLaunch);
        Assert.Equal(AppLang.Fa, fa.Prefs.Lang);
        Assert.Equal(CalendarKind.Persian, fa.Cal);
        Assert.Equal(Weekday.Saturday, fa.WeekStart);
        var en = Model(langs: ["en-US"]);
        Assert.Equal(CalendarKind.Gregorian, en.Cal);
        Assert.Equal(Weekday.Monday, en.WeekStart);
    }

    [Fact]
    public void FirstLaunchHasOneExampleEventToday()
    {
        var m = Model();
        Assert.Single(m.Events);
        Assert.True(m.HasSamples);
        var first = m.DayRows[0];
        Assert.Equal("2026-12-18", first.Date);
        Assert.Equal(ItemKind.Event, first.Kind);
        Assert.Equal("Today", first.Countdown);
        Assert.True(first.Soon);
        // Only today starts pinned.
        Assert.Equal(["2026-12-18"], m.Pins);
    }

    [Fact]
    public void SavedChoicesWin()
    {
        var store = new MemoryStore();
        var a = Model(store, ["en"]);
        a.SetLanguage(AppLang.Fa);
        a.SetCalendar(CalendarKind.Gregorian);
        a.SetOccasions(false);
        var b = Model(store, ["en"]);
        Assert.False(b.FirstLaunch);
        Assert.Equal(AppLang.Fa, b.Prefs.Lang);
        Assert.Equal(CalendarKind.Gregorian, b.Cal);
        Assert.False(b.Prefs.Occasions);
        Assert.Single(b.Events); // the example is not added twice
    }

    [Fact]
    public void CalendarSwitchKeepsTheDay()
    {
        var m = Model();
        m.SetCalendar(CalendarKind.Persian);
        Assert.Equal(CalendarKind.Persian, m.Month.Calendar);
        Assert.Equal(1405, m.Month.Year);
        Assert.Equal(9, m.Month.Number);
        Assert.Equal("2026-12-18", m.Selected);
        m.SetCalendar(CalendarKind.Gregorian);
        Assert.Equal(12, m.Month.Number);
    }

    [Fact]
    public void MonthNavigationClampsTheDay()
    {
        var m = Model();
        m.SetCalendar(CalendarKind.Persian);
        m.Select("2026-09-22"); // 31 Shahrivar 1405
        m.NextMonth();           // Mehr has 30 days
        Assert.Equal(7, m.Month.Number);
        Assert.Equal(new Ymd(1405, 7, 30), GahshomarCore.YmdOf(m.Selected, CalendarKind.Persian));
        m.SetMonth(1);
        Assert.Equal(1, m.Month.Number);
        m.SetYear(1410);
        Assert.Equal(1410, m.Month.Year);
        m.PreviousMonth();
        Assert.Equal(1409, m.Month.Year);
        Assert.Equal(12, m.Month.Number);
        m.SetYear(99999); // out of range: nothing happens
        Assert.Equal(1409, m.Month.Year);
        m.GoToday();
        Assert.Equal("2026-12-18", m.Selected);
        Assert.Equal(9, m.Month.Number);
    }

    /// <summary>The core has no month past either end of its range (the first pages are April 1799 and
    /// Ordibehesht 1178, the last February 3622 and Bahman 3000), and the first and the last year lack
    /// some months. A step or a choice there changes nothing and does not throw: the arrows, PageUp and
    /// PageDown and the month picker call these with nothing in between.</summary>
    [Fact]
    public void MonthStepsStopAtTheEndsOfTheRange()
    {
        var m = Model();
        (int, int, string) Shown() => (m.Month.Year, m.Month.Number, m.Selected);
        void Stays(Action step)
        {
            var before = Shown();
            step();
            Assert.Equal(before, Shown());
        }
        void Ends(CalendarKind cal, (int Year, int Month) first, (int Year, int Month) last, int[] missingFirst, int[] missingLast)
        {
            m.GoToday();
            m.SetCalendar(cal);
            var dayOfMonth = GahshomarCore.YmdOf(m.Selected, cal).Day;
            // From the first year the year picker offers, the arrow reaches the first page and stops.
            m.SetYear(m.YearRange.First);
            m.SetMonth(1);
            Assert.Equal((m.YearRange.First, 1), (m.Month.Year, m.Month.Number));
            for (var i = 0; i < 12 - first.Month + 1; i++) m.PreviousMonth();
            Assert.Equal(first, (m.Month.Year, m.Month.Number));
            Assert.Equal(dayOfMonth, GahshomarCore.YmdOf(m.Selected, cal).Day); // the selected day came along
            Stays(m.PreviousMonth);
            foreach (var n in missingFirst) Stays(() => m.SetMonth(n));
            Stays(() => m.SetYear(first.Year - 1));
            m.SetMonth(12);
            Assert.Equal((first.Year, 12), (m.Month.Year, m.Month.Number));

            m.SetYear(m.YearRange.Last);
            m.SetMonth(12);
            while ((m.Month.Year, m.Month.Number) != last)
            {
                var before = Shown();
                m.NextMonth();
                Assert.NotEqual(before, Shown());
            }
            Stays(m.NextMonth);
            foreach (var n in missingLast) Stays(() => m.SetMonth(n));
            Stays(() => m.SetYear(last.Year + 1));
            m.SetMonth(1);
            Assert.Equal((last.Year, 1), (m.Month.Year, m.Month.Number));
            // No month has such a number, in any year.
            foreach (var n in new[] { 0, 13, -1, 257, int.MaxValue }) Stays(() => m.SetMonth(n));
        }
        Ends(CalendarKind.Gregorian, (1799, 4), (3622, 2), [1, 2, 3], [3, 4, 12]);
        Ends(CalendarKind.Persian, (1178, 2), (3000, 11), [1], [12]);
        m.GoToday();
        Assert.Equal((1405, 9, "2026-12-18"), Shown());
    }

    [Fact]
    public void GridMarksTodayAndEvents()
    {
        var m = Model();
        m.SetCalendar(CalendarKind.Persian);
        var g = m.Grid;
        Assert.Equal(0, g.Days.Length % 7);
        Assert.Equal(Weekday.Monday, g.Weekdays[0]);
        var today = g.Days.First(d => d.IsToday);
        Assert.Equal(27, today.DayOfMonth);
        Assert.True(today.HasEvents);
        Assert.True(g.Days.First(d => d.Date == "2026-12-21").HasOccasions);
        m.SetOccasions(false);
        Assert.False(m.Grid.Days.First(d => d.Date == "2026-12-21").HasOccasions);
    }

    [Fact]
    public void DayRowsCountDaysFromTheSelectedDay()
    {
        var m = Model();
        m.RemoveSamples();
        m.Select("2026-12-21");
        var rows = m.DayRows;
        Assert.Equal("Yalda night", rows[0].Title);
        Assert.Equal("This day", rows[0].Countdown);
        Assert.Equal(rows.Count, rows.Select(r => r.Id).Distinct().Count());
        var sadeh = rows.First(r => r.Title == "Sadeh");
        Assert.StartsWith("in ", sadeh.Countdown);
        Assert.Contains("Occasion", sadeh.Subtitle);
        Assert.Single(rows, r => r.Title == "Yalda night");
    }

    [Fact]
    public void PersianRowsUsePersianDigits()
    {
        var m = Model(langs: ["fa"]);
        m.Select("2026-12-21");
        var r = m.DayRows.First(x => x.Kind == ItemKind.Occasion && !x.Soon);
        Assert.DoesNotContain(r.Countdown, c => char.IsAsciiDigit(c));
        Assert.EndsWith("دیگر", r.Countdown);
        Assert.DoesNotContain(" · ", r.Subtitle); // the Persian comma, not a dot that reads as zero
    }

    [Fact]
    public void Pins()
    {
        var m = Model();
        m.ClearPins();
        m.Select("2026-12-18"); m.TogglePin();
        m.Select("2026-12-21"); m.TogglePin();
        m.Select("2027-03-21"); m.TogglePin();
        Assert.True(m.IsPinned);
        var rows = m.PinnedRows;
        Assert.Equal(["", "3 days", "90 days"], rows.Select(r => r.FromPrevious));
        Assert.Contains(rows[1].Items, i => i.Title == "Yalda night");
        // Both calendars on every row.
        Assert.Equal("30 Azar 1405", rows[1].Persian);
        Assert.Equal("December 21, 2026", rows[1].Gregorian);
        Assert.Equal("Monday", rows[1].Weekday);
        m.MovePin(2, 0);
        Assert.Equal(["2027-03-21", "2026-12-18", "2026-12-21"], m.Pins);
        m.SetPinOrder(["2026-12-21", "2027-03-21", "2026-12-18"]);
        Assert.Equal(["2026-12-21", "2027-03-21", "2026-12-18"], m.Pins);
        m.SetPinOrder(["2026-12-21"]); // not the same dates: ignored
        Assert.Equal(3, m.Pins.Count);
        m.Unpin("2027-03-21");
        Assert.Equal(["2026-12-21", "2026-12-18"], m.Pins);
        m.TogglePin(); // selected 2027-03-21 is not pinned any more: pins it again
        Assert.Equal("2027-03-21", m.Pins[^1]);
    }

    /// <summary>1290 to 1303: the months of the time. Khordad 1302 had 32 days.</summary>
    [Fact]
    public void AMonthOf32Days()
    {
        var m = Model();
        m.Select("1923-06-22");
        m.SetCalendar(CalendarKind.Persian);
        Assert.Equal(new Ymd(1302, 3, 32), GahshomarCore.YmdOf(m.Selected, CalendarKind.Persian));
        Assert.Equal((1302, (byte)3, (byte)32), (m.Month.Year, m.Month.Number, m.Month.Length));
        // A yearly event is on a day of today's calendar: a new one from there starts on the 31st.
        var e = m.DraftEvent();
        Assert.Equal((3, 31), (e.Month, e.Day));
        m.NextMonth();
        Assert.Equal("1923-06-23", m.Month.FirstDay);
        Assert.Equal("1921-02-21", GahshomarCore.FromYmd(CalendarKind.Persian, 1299, 12, 3));
        Assert.Contains("may differ by a day", GahshomarCore.DateNote("1921-02-21", Lang.En));
        Assert.Null(GahshomarCore.DateNote("1925-03-21", Lang.En));
        // What the day's card shows under the two dates.
        Assert.Contains("may differ by a day", m.Fmt.DateNote("1921-02-21"));
        Assert.Contains("counted back", m.Fmt.DateNote("1906-08-05"));
        Assert.Null(m.Fmt.DateNote(m.Today));
    }

    [Fact]
    public void EventEditing()
    {
        var m = Model();
        m.Select("2026-12-19"); // 28 Azar 1405
        var e = m.DraftEvent();
        Assert.Equal(9, e.Month);
        Assert.Equal(28, e.Day);
        Assert.Equal(EventProblem.EmptyTitle, m.SaveEvent(e, null));
        e = e with { Title = "  Sara’s birthday ", Year = 1371 };
        Assert.Null(m.SaveEvent(e, null));
        var saved = m.Event(e.Id)!;
        Assert.Equal("Sara’s birthday", saved.Title);
        var row = m.DayRows.First(r => r.EventId == e.Id);
        Assert.Equal("This day", row.Countdown);
        Assert.Contains("34 years", row.Subtitle);
        Assert.Null(m.Validate(saved));
        Assert.Equal("2026-12-19", m.Preview(saved)[0].Date);
        Assert.Equal(EventProblem.BadYear, m.Validate(e with { Year = 1500 }));
        m.DeleteEvent(e.Id);
        Assert.Null(m.Event(e.Id));
    }

    [Fact]
    public void EditingTheExampleMakesItYourOwn()
    {
        var m = Model();
        var sample = m.Events[0];
        Assert.Null(m.SaveEvent(sample with { Title = "My own" }, sample));
        Assert.False(m.HasSamples);
        Assert.Single(m.Events);
        Assert.NotEqual(sample.Id, m.Events[0].Id);
    }

    [Fact]
    public void ExportAndBackup()
    {
        var store = new MemoryStore();
        Demo.Seed(store, AppLang.En);
        var m = Model(store);
        Assert.Equal(3, m.Events.Length);
        var x = m.ExportIcs([], 5, true);
        Assert.StartsWith("BEGIN:VCALENDAR", x.Text);
        Assert.Equal(3u, x.Events);
        Assert.Contains("BEGIN:VALARM", x.Text);
        var one = m.ExportIcs(["demo-sara"], 5, false);
        Assert.Equal(1u, one.Events);
        Assert.DoesNotContain("VALARM", one.Text);

        var other = Model(new MemoryStore());
        Assert.Equal(3, other.Restore(m.BackupJson()));
        Assert.Equal(0, other.Restore(m.BackupJson()));
        Assert.Null(other.Restore("{\"hello\":1}"));
    }

    [Fact]
    public void UnreadableEventsAreKept()
    {
        var store = new MemoryStore(new() { [AppModel.Keys.Events] = "[{\"broken\":true}]" });
        var m = Model(store);
        Assert.Empty(m.Events);
        Assert.Equal("[{\"broken\":true}]", store.Values[AppModel.Keys.Events + ".unreadable"]);
    }

    [Fact]
    public void Midnight()
    {
        var now = "2026-12-18";
        var m = new AppModel(new MemoryStore(), ["en"], () => now);
        var changes = 0;
        m.Changed += () => changes++;
        Assert.False(m.RefreshToday());
        now = "2026-12-19";
        Assert.True(m.RefreshToday());
        Assert.Equal("2026-12-19", m.Today);
        Assert.Equal("2026-12-19", m.Selected);
        Assert.Equal(1, changes);
    }

    [Fact]
    public void FileStoreSurvivesRestartAndBadFiles()
    {
        var dir = Directory.CreateTempSubdirectory();
        var path = Path.Combine(dir.FullName, "store.json");
        var a = new FileStore(path);
        a.Set("k", "v");
        Assert.Equal("v", new FileStore(path).Get("k"));
        File.WriteAllText(path, "{not json");
        var b = new FileStore(path);
        Assert.Null(b.Get("k"));
        Assert.True(File.Exists(path + ".unreadable"));
    }

    /// <summary>The app closed (or killed: every change is on disk at once) and opened again on the
    /// same file, as after an update.</summary>
    [Fact]
    public void EverythingIsKeptAfterClosing()
    {
        var path = Path.Combine(Directory.CreateTempSubdirectory().FullName, "store.json");
        AppModel Open() => new(new FileStore(path), ["en-US"], () => "2026-12-18");
        var a = Open();
        a.SetLanguage(AppLang.Fa);
        a.SetWeekStart(0);
        a.SetAfghanNames(true);
        a.SetOccasions(false);
        a.SetCalendar(CalendarKind.Gregorian);
        a.TourSeen = true;
        a.Set(AppModel.Keys.Panes, "{}");
        a.ClearPins();
        foreach (var d in new[] { "2027-02-13", "2026-12-21", "2026-12-25" }) { a.Select(d); a.TogglePin(); }
        a.MovePin(2, 0);
        a.Unpin("2026-12-21");
        var events = a.Book.ToJson();

        var b = Open();
        Assert.False(b.FirstLaunch);
        Assert.Equal(["2026-12-25", "2027-02-13"], b.Pins);
        Assert.Equal(a.Prefs, b.Prefs);
        Assert.Equal(CalendarKind.Gregorian, b.Cal);
        Assert.Equal(events, b.Book.ToJson());
        Assert.True(b.TourSeen);
        Assert.Equal("{}", b.Get(AppModel.Keys.Panes));
        // An emptied table stays empty.
        b.ClearPins();
        Assert.Empty(Open().Pins);
    }

    [Fact]
    public void UnreadablePinsAreCopied()
    {
        var store = new MemoryStore(new() { [AppModel.Keys.Pins] = "not json" });
        Assert.Equal(["2026-12-18"], Model(store).Pins);
        Assert.Equal("not json", store.Get(AppModel.Keys.Pins + ".unreadable"));
        // One bad date costs only itself.
        const string mixed = """["2026-12-21","2026-13-40",null,"2027-02-13"]""";
        store = new MemoryStore(new() { [AppModel.Keys.Pins] = mixed });
        Assert.Equal(["2026-12-21", "2027-02-13"], Model(store).Pins);
        Assert.Equal(mixed, store.Get(AppModel.Keys.Pins + ".unreadable"));
        // Nothing wrong, nothing copied.
        store = new MemoryStore(new() { [AppModel.Keys.Pins] = "[]" });
        Assert.Empty(Model(store).Pins);
        Assert.Null(store.Get(AppModel.Keys.Pins + ".unreadable"));
    }

    [Fact]
    public void UnreadableSettingsAreCopied()
    {
        // One bad setting costs only itself.
        const string mixed = """{"lang":"en","calendar":"persian","occasions":false,"week":"Sunday","afghanNames":true,"later":1}""";
        var store = new MemoryStore(new() { [AppModel.Keys.Prefs] = mixed });
        var p = Model(store).Prefs;
        Assert.Equal((AppLang.En, CalendarKind.Persian, false, true), (p.Lang, p.Cal, p.Occasions, p.AfghanNames));
        Assert.Equal(mixed, store.Get(AppModel.Keys.Prefs + ".unreadable"));
        store = new MemoryStore(new() { [AppModel.Keys.Prefs] = "not json" });
        Model(store);
        Assert.Equal("not json", store.Get(AppModel.Keys.Prefs + ".unreadable"));
        // Nothing wrong, nothing copied; a setting this version does not know is not an error.
        store = new MemoryStore(new() { [AppModel.Keys.Prefs] = """{"lang":"en","later":1}""" });
        Model(store);
        Assert.Null(store.Get(AppModel.Keys.Prefs + ".unreadable"));
    }

    [Fact]
    public void DataHeldAtStartComesBack()
    {
        var path = Path.Combine(Directory.CreateTempSubdirectory().FullName, "store.json");
        const string pins = """["2026-12-21","2026-13-40"]""", prefs = """{"lang":"en","week":"Sunday","occasions":false}""";
        var before = new FileStore(path);
        before.Set(AppModel.Keys.Events, "not json");
        before.Set(AppModel.Keys.Pins, pins);
        before.Set(AppModel.Keys.Prefs, prefs);
        FileStore store;
        AppModel m;
        using (new FileStream(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
        {
            store = new FileStore(path);
            m = Model(store);
            Assert.True(store.Unread);
            Assert.False(m.Reload());
        }
        // Free again: AppHost calls this every second until the store has its data.
        Assert.True(m.Reload());
        Assert.False(store.Unread);
        Assert.Equal(["2026-12-21"], m.Pins);
        Assert.False(m.Prefs.Occasions);
        m.TogglePin();
        // What could not be read in it was copied before that saved over it.
        var again = new FileStore(path);
        Assert.Equal(("not json", pins, prefs), (again.Get(AppModel.Keys.Events + ".unreadable"),
            again.Get(AppModel.Keys.Pins + ".unreadable"), again.Get(AppModel.Keys.Prefs + ".unreadable")));
        Assert.Equal(["2026-12-21", "2026-12-18"], Model(again).Pins);
    }

    [Fact]
    public void FileStoreKeepsItsDataWhenTheFileBreaks()
    {
        var path = Path.Combine(Directory.CreateTempSubdirectory().FullName, "store.json");
        var store = new FileStore(path);
        store.Set("events", "e");
        // Broken while the app runs, and no copy can be made: nothing is saved over it.
        File.WriteAllText(path, "{ broken");
        Directory.CreateDirectory(path + ".unreadable");
        store.Set("pins", "p");
        Assert.Equal("{ broken", File.ReadAllText(path));
        Assert.Equal("p", store.Get("pins"));
        // A copy can be made again: the next change saves everything the app holds.
        Directory.Delete(path + ".unreadable");
        store.Set("prefs", "s");
        Assert.Equal("{ broken", File.ReadAllText(path + ".unreadable"));
        var again = new FileStore(path);
        Assert.Equal(("e", "p", "s"), (again.Get("events"), again.Get("pins"), again.Get("prefs")));
    }

    [Fact]
    public async Task FileStoreWaitsForAFileHeldAtStart()
    {
        var path = Path.Combine(Directory.CreateTempSubdirectory().FullName, "store.json");
        new FileStore(path).Set("k", "v");
        var held = new FileStream(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None);
        var opening = Task.Run(() => new FileStore(path), TestContext.Current.CancellationToken);
        await Task.Delay(300, TestContext.Current.CancellationToken);
        held.Dispose();
        Assert.Equal("v", (await opening).Get("k"));
    }

    [Fact]
    public void FileStoreNeverSavesOverDataItCouldNotRead()
    {
        var path = Path.Combine(Directory.CreateTempSubdirectory().FullName, "store.json");
        new FileStore(path).Set("k", "v");
        FileStore late;
        using (new FileStream(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) late = new FileStore(path);
        // Free now, but the app does not have its data yet: its first save waits.
        late.Set("k", "default");
        Assert.Equal("default", late.Get("k"));
        Assert.Equal("v", new FileStore(path).Get("k"));
        Assert.True(late.Reload());
        Assert.False(late.Unread);
        Assert.Equal("v", late.Get("k"));
        late.Set("k", "new");
        Assert.Equal("new", new FileStore(path).Get("k"));
    }

    [Fact]
    public void FileHeldAtStartThatHoldsNothingIsSavedTo()
    {
        var path = Path.Combine(Directory.CreateTempSubdirectory().FullName, "store.json");
        File.WriteAllText(path, "{ broken");
        FileStore late;
        using (new FileStream(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) late = new FileStore(path);
        late.Set("k", "default");
        Assert.False(late.Reload());
        Assert.False(late.Unread);
        Assert.Equal("{ broken", File.ReadAllText(path + ".unreadable"));
        Assert.Equal("default", new FileStore(path).Get("k"));
    }

    [Fact]
    public void FileStoreNoticesAnotherWriterEvenAfterItsOwnWrite()
    {
        var path = Path.Combine(Directory.CreateTempSubdirectory().FullName, "store.json");
        var mine = new FileStore(path);
        var other = new FileStore(path);
        Assert.False(mine.Reload());
        other.Set("events", "new");
        // A write of ours picks up the other's key before the watcher's reload runs...
        mine.Set("widget", "x");
        Assert.Equal("new", mine.Get("events"));
        // ...and that reload still reports it, so the window refreshes.
        Assert.True(mine.Reload());
        Assert.False(mine.Reload());
        // A file held by someone else for a moment loses nothing.
        using (new FileStream(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
            mine.Set("pins", "p");
        Assert.Equal("new", mine.Get("events"));
        Assert.Equal("p", mine.Get("pins"));
        // It is in the file with the next change, beside what another process wrote meanwhile.
        other.Set("events", "newer");
        mine.Set("widget", "y");
        var again = new FileStore(path);
        Assert.Equal(("newer", "p", "y"), (again.Get("events"), again.Get("pins"), again.Get("widget")));
    }

    [Fact]
    public void OneEventIsNotPlural() =>
        Assert.Equal("1 event, 20 dates, until 2046.", Strings.En.ExportSummary("1", "20", "2046"));

    [Fact]
    public void SideColumnsFitTheWindow()
    {
        for (var width = 792.0; width <= 2000; width += 7)
        {
            var day = PaneFit.Two(width, 400);
            Assert.InRange(PaneFit.Left2 + PaneFit.Divider + day, 0, width);
            Assert.True(day >= PaneFit.Day2);
        }
        for (var width = 1402.0; width <= 2600; width += 7)
        {
            var (cal, day) = PaneFit.Three(width, 520, 400);
            Assert.InRange(cal + day + PaneFit.Pins3 + 2 * PaneFit.Divider, 0, width + 0.01);
            Assert.True(cal >= PaneFit.Cal3 && day >= PaneFit.Day3);
        }
        // Room enough: as the user chose.
        Assert.Equal((520, 400), PaneFit.Three(1700, 520, 400));
    }

    [Fact]
    public void StringsAreComplete()
    {
        foreach (var l in AppLangs.All)
        {
            var t = l.Strings();
            foreach (var s in Enum.GetValues<TourStep>())
            {
                Assert.NotEmpty(t.Tour[s].Title);
                Assert.NotEmpty(t.Tour[s].Body);
            }
            Assert.Equal([-1, 0, 1, 3, 7], t.Alarms.Keys.Order().Select(k => (int)k));
            Assert.Equal([0, 1, 6], t.Weekdays.Keys.Order());
            // Every string field is filled in.
            foreach (var f in typeof(Strings).GetFields().Where(f => f.FieldType == typeof(string)))
                Assert.False(string.IsNullOrWhiteSpace((string?)f.GetValue(t)), $"{l} {f.Name}");
        }
    }

    [Fact]
    public void GlanceShowsPersianDatesOnly()
    {
        var store = new MemoryStore();
        Demo.Seed(store, AppLang.En);
        Model(store);
        var g = new GlanceData(store, ["en"]);
        Assert.Equal("27 Azar 1405", g.PersianDate("2026-12-18"));
        var up = g.UpcomingFrom("2026-12-18", 3);
        Assert.Equal("Sara’s birthday", up[0].Title);
        Assert.Equal("28 Azar", up[0].When);
        Assert.Equal("Tomorrow", up[0].Countdown);
        Assert.Equal("Yalda night", up[1].Title);
        Assert.Equal(new DayGlyph("27", "Azar"), DayGlyph.For("2026-12-18", AppLang.En, MonthNames.Iranian));
        Assert.Equal("۲۷", DayGlyph.For("2026-12-18", AppLang.Fa, MonthNames.Iranian).Day);
    }

    [Fact]
    public void WidgetMonthSteps()
    {
        var store = new MemoryStore();
        var w = WidgetMonth.Load(store, "2026-12-18");
        Assert.True(w.Persian && w.Year == 1405 && w.Month == 9 && w.Mode == "days");
        w = w.Step(1); Assert.Equal(10, w.Month);
        w = w.Step(-1).Step(-1); Assert.Equal(8, w.Month);
        w = w.SetCalendar(false); Assert.True(!w.Persian && w.Year == 2026 && w.Month == 12);
        w = w.ShowMonths().Step(1); Assert.True(w.Mode == "months" && w.Year == 2027);
        w = w.Pick(3); Assert.True(w.Mode == "days" && w.Month == 3 && w.Year == 2027);
        w.Save(store);
        Assert.Equal(w, WidgetMonth.Load(store, "2026-12-18"));
        // A new day starts again on today's Persian month.
        Assert.Equal(9, WidgetMonth.Load(store, "2026-12-19").Month);
        w = w.GoToday("2026-12-18"); Assert.True(!w.Persian && w.Month == 12 && w.Year == 2026);
        w = w.SetCalendar(true).GoToday("2026-12-18"); Assert.True(w.Persian && w.Month == 9 && w.Year == 1405);
        // The Gregorian days begin on 21 March 1799, so 1799 has April to December: a month it does
        // not have is not opened, and the widget and the tray always have a month to show.
        w = new WidgetMonth { Persian = false, Year = 1799, Month = 4, Mode = "months", On = "2026-12-18" };
        foreach (var n in new[] { 1, 3, 0, 13, 257 }) Assert.Equal(w, w.Pick(n));
        Assert.Equal(w, w.Step(-1)); // no April 1798
        w = w.Pick(12); Assert.True(w.Mode == "days" && w.Month == 12 && w.Value.Number == 12);
        w = w.Step(-1); Assert.Equal(11, w.Month);
        w = new WidgetMonth { Persian = true, Year = 3000, Month = 11, Mode = "days", On = "2026-12-18" };
        Assert.Equal(w, w.Step(1)); // no Esfand 3000
        Assert.Equal(w, w.Pick(12) with { Mode = "days" });
        Assert.Equal(11, w.Value.Number);
    }

    [Fact]
    public void WidgetCalendarSwitchKeepsTheDay()
    {
        // 26 December 2026 is 5 Dey 1405; 1 December is in Azar.
        const string today = "2026-12-26";
        var w = WidgetMonth.Start(today).SetCalendar(false);
        Assert.Equal((2026, 12), (w.Year, w.Month));
        w = w.SetCalendar(true);
        Assert.Equal((1405, 10), (w.Year, w.Month));
        // Whatever month ‹ › had opened: they pick no day here.
        w = w.Step(3).SetCalendar(false);
        Assert.Equal((2026, 12), (w.Year, w.Month));
        // A picked day leads to the same month as in the app's window.
        foreach (var day in new[] { today, "2026-12-03", "2027-01-11", "2027-03-21" })
        {
            var m = Model();
            m.Select(day);
            foreach (var persian in new[] { false, true, false })
            {
                m.SetCalendar(persian ? CalendarKind.Persian : CalendarKind.Gregorian);
                w = w.SetCalendar(!persian).SetCalendar(persian, day);
                Assert.Equal(m.Month, w.Value);
            }
        }
        // The twelve months stay open, in the year of the picked day.
        w = WidgetMonth.Start(today).ShowMonths().SetCalendar(false, "2027-01-11");
        Assert.Equal(("months", 2027), (w.Mode, w.Year));
    }
}
