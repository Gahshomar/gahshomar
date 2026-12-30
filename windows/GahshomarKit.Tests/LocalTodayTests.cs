using System.Diagnostics;
using System.Globalization;
using Gahshomar.Kit;
using Xunit;

namespace Gahshomar.Kit.Tests;

/// <summary>The app runs for weeks (tray icon, widgets, Command Palette), and the PC may be taken
/// to another time zone meanwhile: today is then the new zone's day, without a restart. The other
/// tests pin today with a clock of their own; these use the PC's clock, as the app does.</summary>
public class LocalTodayTests
{
    // Fourteen hours ahead of UTC and twelve behind: 26 hours apart, so the two never share a
    // date, whenever the test runs. Neither has summer time.
    static readonly Zone East = new("Line Islands Standard Time", "Etc/GMT-14", 14);
    static readonly Zone West = new("Dateline Standard Time", "Etc/GMT+12", -12);

    [Fact]
    public void TodayFollowsAChangedTimeZone()
    {
        using var pc = new PcTimeZone();
        pc.Set(East);
        Assert.Contains(AppModel.LocalToday(), East.Days());
        pc.Set(West);
        Assert.Contains(AppModel.LocalToday(), West.Days());
        pc.Set(East);
        Assert.Contains(AppModel.LocalToday(), East.Days());
    }

    /// <summary>What the app's 20-second timer does (AppHost): it asks the model for a new day.</summary>
    [Fact]
    public void ARunningAppPicksUpTheNewZonesDay()
    {
        using var pc = new PcTimeZone();
        pc.Set(East);
        var m = new AppModel(new MemoryStore(), ["en"]);
        Assert.Contains(m.Today, East.Days());
        var changes = 0;
        m.Changed += () => changes++;

        pc.Set(West);
        Assert.True(m.RefreshToday());
        Assert.Contains(m.Today, West.Days());
        Assert.Equal(m.Today, m.Selected);
        Assert.Equal(1, changes);
    }

    /// <param name="Windows">Its name in Windows.</param>
    /// <param name="Tz">Its name in the tz database (Linux, macOS), where the sign is the other way round.</param>
    sealed record Zone(string Windows, string Tz, int Hours)
    {
        /// <summary>The zone's date now. Two, in the second in which its day changes during the test.</summary>
        public string[] Days()
        {
            var now = DateTime.UtcNow.AddHours(Hours);
            return [.. new[] { now.AddSeconds(-30), now }.Select(t => t.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)).Distinct()];
        }
    }

    /// <summary>Changes the time zone as a traveller's PC does, and puts it back. On Linux and macOS
    /// .NET takes the zone from TZ, so only this process changes. Windows has one zone for the whole
    /// PC, so there the test runs only where that is allowed (GAHSHOMAR_CHANGE_TIME_ZONE=1, as in
    /// windows.yml).</summary>
    sealed class PcTimeZone : IDisposable
    {
        readonly string? before;

        public PcTimeZone()
        {
            if (!OperatingSystem.IsWindows()) { before = Environment.GetEnvironmentVariable("TZ"); return; }
            Assert.SkipUnless(Environment.GetEnvironmentVariable("GAHSHOMAR_CHANGE_TIME_ZONE") == "1",
                "changes this PC's time zone for a moment: set GAHSHOMAR_CHANGE_TIME_ZONE=1 to allow it");
            before = Tzutil("/g").Trim();
        }

        public void Set(Zone z)
        {
            if (OperatingSystem.IsWindows()) Tzutil("/s", z.Windows);
            else Environment.SetEnvironmentVariable("TZ", z.Tz);
        }

        public void Dispose()
        {
            if (!OperatingSystem.IsWindows()) Environment.SetEnvironmentVariable("TZ", before);
            else if (before is not null) Tzutil("/s", before);
            // The other tests of this run get the real zone again.
            TimeZoneInfo.ClearCachedData();
        }

        /// <summary>Windows' own tool for the time zone: /g prints its name, /s sets it.</summary>
        static string Tzutil(params string[] args)
        {
            using var p = Process.Start(new ProcessStartInfo("tzutil", args)
            {
                RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false, CreateNoWindow = true,
            })!;
            var output = p.StandardOutput.ReadToEnd();
            var error = p.StandardError.ReadToEnd();
            p.WaitForExit();
            Assert.True(p.ExitCode == 0, $"tzutil {string.Join(' ', args)}: {output} {error}");
            return output;
        }
    }
}
