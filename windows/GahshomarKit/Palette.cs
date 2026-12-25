using System.Globalization;
using Gahshomar.Core;

namespace Gahshomar.Kit;

/// <summary>One result of the PowerToys Command Palette page; choosing it opens the app on its day.</summary>
/// <param name="Kind">Null for a day itself: today, or a date that was typed.</param>
/// <param name="Tag">"Tomorrow", "in 3 days"; empty when there is nothing to count.</param>
/// <param name="Heading">The details beside the list: a small heading, one large line and rows under it.</param>
public sealed record PaletteRow(string Date, ItemKind? Kind, string Title, string Subtitle, string Tag,
    string Heading, string Large, IReadOnlyList<(string Key, string Value)> Details);

/// <summary>What the Command Palette page finds: with nothing typed (or "today"), today and what is
/// coming up; otherwise the yearly events and occasions by name, in either language, and a typed date
/// in the other calendar.</summary>
public static class Palette
{
    const int ComingUp = 5;

    public static List<PaletteRow> Find(GlanceData g, string today, string query)
    {
        var q = Plain(query);
        if (q.Length == 0 || IsToday(q)) return [Today(g, today), .. g.UpcomingFrom(today, ComingUp).Select(u => Item(g, u, today, near: true))];
        if (q.Length < 2) return [];
        if (Typed(q) is { } typed) return [Day(g, today, typed.Date, typed.Calendar)];
        return Everything(g, today)
            .Select(u => (Row: u, Score: Names(g, u).Max(n => Score(n, q))))
            .Where(x => x.Score > 0)
            .OrderByDescending(x => x.Score)
            .Select(x => Item(g, x.Row, today, near: false)).ToList();
    }

    /// <summary>The one result shown among everything else in the palette's first page: a date, or a
    /// name with a word that starts with what was typed.</summary>
    public static PaletteRow? Best(GlanceData g, string today, string query)
    {
        var q = Plain(query);
        if (q.Length < 3) return null;
        if (IsToday(q)) return Today(g, today);
        if (Typed(q) is { } typed) return Day(g, today, typed.Date, typed.Calendar);
        return Everything(g, today).Where(u => Names(g, u).Any(n => Score(n, q) == 2))
            .Select(u => Item(g, u, today, near: false)).FirstOrDefault();
    }

    /// <summary>Search finds every event and occasion, however far: each one comes within a year.</summary>
    static List<GlanceData.Upcoming> Everything(GlanceData g, string today) => g.UpcomingFrom(today, int.MaxValue, 366);

    /// <summary>The same for a name and for what is typed: Latin digits, small letters, and the Persian
    /// ی and ک also where a keyboard writes the Arabic ي and ك.</summary>
    static string Plain(string s) => GahshomarCore.NormalizeDigits(s.Trim()).ToLowerInvariant().Replace('ي', 'ی').Replace('ك', 'ک');

    static bool IsToday(string q) => q.Length >= 2 && AppLangs.All.Any(l => Plain(l.Strings().Today).StartsWith(q, StringComparison.Ordinal));

    static PaletteRow Today(GlanceData g, string today)
    {
        var f = g.Fmt; var t = f.T;
        var next = g.UpcomingFrom(today, 1).FirstOrDefault();
        return new PaletteRow(today, null, t.Today, $"{f.Weekday(today)} {g.PersianDate(today)}", "",
            f.Weekday(today), g.PersianDate(today),
            next is null ? [] : [(t.Next, next.Title + f.Sep + LowerFirst(next.Countdown))]);
    }

    static PaletteRow Item(GlanceData g, GlanceData.Upcoming u, string today, bool near)
    {
        var f = g.Fmt; var t = f.T;
        var date = $"{f.Weekday(u.Date)} {g.PersianDate(u.Date)}";
        return new PaletteRow(u.Date, u.Kind, u.Title, near ? u.When : date, u.Countdown, u.Title, u.Countdown,
            [(t.DateLabel, date), (t.KindLabel, u.Kind == ItemKind.Event ? t.YearlyEvent : t.Occasion)]);
    }

    /// <summary>A typed date, in the other calendar.</summary>
    static PaletteRow Day(GlanceData g, string today, string date, CalendarKind typed)
    {
        var f = g.Fmt; var t = f.T;
        var n = GahshomarCore.DaysBetween(today, date);
        var count = n == 0 ? t.TodayW : n == 1 ? t.Tomorrow : n > 0 ? t.InDays(f.Days(n)) : t.DaysAgo(f.Days(-n));
        var other = f.Long(date, typed.Other());
        return new PaletteRow(date, null, $"{f.Weekday(date)} {other}", f.Long(date, typed), count,
            f.Weekday(date), other, [(f.CalName(typed), f.Long(date, typed))]);
    }

    /// <summary>"1405/9/30", "2026-12-21", "1405.09.30": years before 1700 are Persian. Four digits for the
    /// year, so that a version number or an address is not taken for a date.</summary>
    static (string Date, CalendarKind Calendar)? Typed(string q)
    {
        if (q.Split('-', '/', '.') is not [{ Length: 4 } ys, var ms, var ds]) return null;
        if (!int.TryParse(ys, NumberStyles.None, CultureInfo.InvariantCulture, out var y)
            || !byte.TryParse(ms, NumberStyles.None, CultureInfo.InvariantCulture, out var m)
            || !byte.TryParse(ds, NumberStyles.None, CultureInfo.InvariantCulture, out var d)) return null;
        var cal = y < 1700 ? CalendarKind.Persian : CalendarKind.Gregorian;
        try { return (GahshomarCore.FromYmd(cal, y, m, d), cal); } catch (CoreException) { return null; }
    }

    static IEnumerable<string> Names(GlanceData g, GlanceData.Upcoming u) => AppLangs.All
        .Select(l => u.Kind == ItemKind.Occasion ? GahshomarCore.OccasionName(u.Key, l.Core())
            : g.Book.Get(u.Key) is { } e ? GahshomarCore.DisplayTitle(e, l.Core()) : null)
        .OfType<string>();

    /// <summary>2 where a word starts with the query, 1 where it is inside one.</summary>
    static int Score(string name, string q)
    {
        var n = Plain(name);
        return n.StartsWith(q, StringComparison.Ordinal) || n.Split(' ').Any(w => w.StartsWith(q, StringComparison.Ordinal)) ? 2
            : n.Contains(q, StringComparison.Ordinal) ? 1 : 0;
    }

    static string LowerFirst(string s) => s.Length == 0 ? s : char.ToLowerInvariant(s[0]) + s[1..];
}
