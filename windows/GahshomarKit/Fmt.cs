using Gahshomar.Core;

namespace Gahshomar.Kit;

/// <summary>Text for the screen. Every date, name and count is worded by the core; this only binds
/// the current language and month-name set, like the web app's format.ts.</summary>
public sealed class Fmt(AppLang lang, MonthNames names)
{
    public AppLang Lang { get; } = lang;
    public MonthNames Names { get; } = names;
    public Strings T => Lang.Strings();
    Lang L => Lang.Core();

    /// <summary>Joins parts of a line. In Persian a middle dot reads as the digit zero (۰), so it is
    /// the Persian comma there.</summary>
    public string Sep => Lang == AppLang.Fa ? "، " : " · ";

    public string Num(long n) => GahshomarCore.FormatNumber(n, L);
    public string Long(string iso, CalendarKind cal) => Date(iso, cal, DateStyle.Long);
    public string DayMonth(string iso, CalendarKind cal) => Date(iso, cal, DateStyle.DayMonth);
    public string MonthTitle(Month m) => Date(m.FirstDay, m.Calendar, DateStyle.MonthYear);
    public string MonthName(CalendarKind cal, int m) => GahshomarCore.MonthName(cal, (byte)m, L, Names);
    public string Weekday(string iso, bool shortName = false)
    {
        try { return WeekdayName(GahshomarCore.WeekdayOf(iso), shortName); } catch (CoreException) { return ""; }
    }
    public string WeekdayName(Weekday w, bool shortName) => GahshomarCore.WeekdayName(w, L, shortName);
    /// <summary>The core's sentence for a day before 1304, that a document of the time may differ by
    /// a day; null from 1304 on.</summary>
    public string? DateNote(string iso)
    {
        try { return GahshomarCore.DateNote(iso, L); } catch (CoreException) { return null; }
    }
    public string CalName(CalendarKind c) => GahshomarCore.CalendarName(c, L);
    public string Days(int n) => GahshomarCore.DaysText(n, L);
    /// <summary>"34 years" on an event's 34th return; empty without a start year.</summary>
    public string Years(uint? n) => n is > 0 ? GahshomarCore.YearsText(n.Value, L) : "";
    public string Title(YearlyEvent e) => GahshomarCore.DisplayTitle(e, L);
    public string Occasion(string key) => GahshomarCore.OccasionName(key, L) ?? key;
    public string Every(YearlyEvent e) => GahshomarCore.EveryText(e, L, Names);
    /// <summary>Digits in the language's script (Persian digits in the Persian interface).</summary>
    public string Digits(string s) => GahshomarCore.LocalizeDigits(s, L);

    /// <summary>"Tomorrow" inside a line: "28 Azar · tomorrow".</summary>
    public static string LowerFirst(string s) => s.Length == 0 ? s : char.ToLowerInvariant(s[0]) + s[1..];

    string Date(string iso, CalendarKind cal, DateStyle style)
    {
        try { return GahshomarCore.FormatDate(iso, cal, style, L, Names); } catch (CoreException) { return iso; }
    }
}

public static class CoreExtensions
{
    public static CalendarKind Other(this CalendarKind c) => c == CalendarKind.Persian ? CalendarKind.Gregorian : CalendarKind.Persian;

    /// <summary>0 for Sunday up to 6 for Saturday (the settings' "week starts on" values).</summary>
    public static Weekday WeekdayFromIndex(int i) =>
        new[] { Weekday.Sunday, Weekday.Monday, Weekday.Tuesday, Weekday.Wednesday, Weekday.Thursday, Weekday.Friday, Weekday.Saturday }[((i % 7) + 7) % 7];
}
