using System.Diagnostics;
using System.Globalization;

/// <summary>The runner's real clock, for the tests of the new day (issue #379): MidnightTests of the app, and the
/// last part of the tests of the Widgets board and the Command Palette. clock.ps1 sets it, and refuses on any
/// computer that is not one of GitHub's.</summary>
static class RunnerClock
{
    static DateTime set;
    static readonly Stopwatch since = new();

    /// <summary>Sets the clock, and the computer's time zone.</summary>
    public static void Set(DateTime utc, string zone = "UTC")
    {
        Script("set", utc.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture), zone);
        set = DateTime.UtcNow;
        since.Restart();
        if (set < utc.AddSeconds(-2) || set > utc.AddSeconds(20)) throw new InvalidOperationException($"the clock was set to {utc:u} and says {set:u}");
    }

    /// <summary>Another time zone, as for a traveller; the clock goes on.</summary>
    public static void Zone(string name) => Script("zone", name);

    public static void Restore() => Script("restore");

    /// <summary>Fails when something else set the clock meanwhile: what was seen then says nothing.</summary>
    public static void MustGoOn()
    {
        var off = DateTime.UtcNow - set - since.Elapsed;
        if (Math.Abs(off.TotalSeconds) > 3) throw new InvalidOperationException($"something else moved the clock by {off.TotalSeconds:0} s during the test");
    }

    /// <summary>Waits for a moment to come by itself.</summary>
    public static void WaitUntil(DateTime utc)
    {
        for (; DateTime.UtcNow < utc; Thread.Sleep(50)) MustGoOn();
        MustGoOn();
    }

    static void Script(params string[] args)
    {
        var folder = Environment.GetEnvironmentVariable("GITHUB_WORKSPACE") ?? throw new InvalidOperationException("only on GitHub's runners");
        var start = new ProcessStartInfo("pwsh", ["-NoProfile", "-File", Path.Combine(folder, ".github", "scripts", "windows-clock", "clock.ps1"), .. args])
        { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false };
        using var p = Process.Start(start)!;
        var error = p.StandardError.ReadToEndAsync();
        var said = p.StandardOutput.ReadToEnd() + error.Result;
        p.WaitForExit();
        if (said.Trim().Length > 0) Console.WriteLine(said.Trim());
        // .NET keeps the zone it read first.
        TimeZoneInfo.ClearCachedData();
        if (p.ExitCode != 0) throw new InvalidOperationException($"clock.ps1 {string.Join(' ', args)}: {said}");
    }
}

/// <summary>A day in the words the app has for it, from .NET's own calendars and not from the app's core.</summary>
static class DayWords
{
    static readonly PersianCalendar calendar = new();
    static readonly string[] PersianEn = ["Farvardin", "Ordibehesht", "Khordad", "Tir", "Mordad", "Shahrivar", "Mehr", "Aban", "Azar", "Dey", "Bahman", "Esfand"];
    static readonly string[] PersianFa = ["فروردین", "اردیبهشت", "خرداد", "تیر", "مرداد", "شهریور", "مهر", "آبان", "آذر", "دی", "بهمن", "اسفند"];
    static readonly string[] GregorianEn = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
    static readonly string[] GregorianFa = ["ژانویه", "فوریه", "مارس", "آوریل", "مه", "ژوئن", "ژوئیه", "اوت", "سپتامبر", "اکتبر", "نوامبر", "دسامبر"];
    static readonly string[] WeekdaysEn = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
    static readonly string[] WeekdaysFa = ["یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه", "شنبه"];

    public static string Iso(DateTime d) => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
    public static (int Month, int Day) PersianOf(DateTime d) => (calendar.GetMonth(d), calendar.GetDayOfMonth(d));
    public static string Number(string lang, int n) => lang == "fa" ? string.Concat(n.ToString(CultureInfo.InvariantCulture).Select(c => (char)('۰' + c - '0'))) : n.ToString(CultureInfo.InvariantCulture);
    public static string Weekday(string lang, DateTime d) => (lang == "fa" ? WeekdaysFa : WeekdaysEn)[(int)d.DayOfWeek];

    /// <summary>"27 Azar 1405", «۲۷ آذر ۱۴۰۵».</summary>
    public static string Persian(string lang, DateTime d) =>
        $"{Number(lang, calendar.GetDayOfMonth(d))} {(lang == "fa" ? PersianFa : PersianEn)[calendar.GetMonth(d) - 1]} {Number(lang, calendar.GetYear(d))}";

    /// <summary>"December 18, 2026", «۱۸ دسامبر ۲۰۲۶».</summary>
    public static string Gregorian(string lang, DateTime d) => lang == "fa"
        ? $"{Number(lang, d.Day)} {GregorianFa[d.Month - 1]} {Number(lang, d.Year)}"
        : $"{GregorianEn[d.Month - 1]} {d.Day}, {d.Year}";
}
