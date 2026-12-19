using System.Diagnostics;
using System.Text;

namespace Gahshomar.UITests;

/// <summary>The `gahshomar` command that comes with the app: Windows starts it through the
/// package's App Execution Alias, and it reads the events the app saved in its own folder.</summary>
public class CliTests
{
    static readonly string Alias = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Microsoft", "WindowsApps", "gahshomar.exe");

    static (int Code, string Out, string Err) Run(string args)
    {
        var psi = new ProcessStartInfo(Alias, args)
        {
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8,
            UseShellExecute = false,
            CreateNoWindow = true,
        };
        psi.Environment["GAHSHOMAR_TODAY"] = App.Today;
        using var p = Process.Start(psi)!;
        var stdout = p.StandardOutput.ReadToEndAsync();
        var stderr = p.StandardError.ReadToEndAsync();
        Assert.True(p.WaitForExit(30000), $"gahshomar {args} did not finish");
        return (p.ExitCode, stdout.Result.TrimEnd(), stderr.Result.TrimEnd());
    }

    static string Ok(string args)
    {
        var (code, output, err) = Run(args);
        Assert.True(code == 0, $"gahshomar {args} exited {code}: {err}");
        File.AppendAllText(Path.Combine(App.Shots, "cli.txt"), $"> gahshomar {args}\n{output}\n\n");
        return output;
    }

    [Fact]
    public void ReadsTheAppsEventsAndOpensTheApp()
    {
        Assert.True(File.Exists(Alias), $"no App Execution Alias at {Alias}");
        // Before the app saved anything: dates work, nothing of the user's is coming up.
        App.KillAll();
        using (new App("en", ownData: true, demo: false)) { }
        Assert.Equal("27 Azar 1405", Ok("--lang en panel"));
        Assert.Equal("۱۴۰۵/۰۹/۲۷", Ok("--lang fa panel --style numeric"));
        Assert.Contains("March 21, 2026", Ok("--lang en convert 1405-01-01"));
        Assert.DoesNotContain("Sara", Ok("--lang en upcoming"));

        // The app saves its example events in its own folder; the command shows them.
        using (new App("en", ownData: true, demo: true)) { }
        var coming = Ok("--lang en upcoming");
        Assert.Contains("Sara’s birthday", coming);          // 28 Azar, tomorrow
        Assert.Contains("Baba Bozorg’s memorial", coming);   // 3 Bahman, in 37 days
        Assert.DoesNotContain("Maman", coming);              // 5 Esfand: past the 60 days
        Assert.Contains("Yalda", coming);                    // an occasion
        var month = Ok("--lang en month");
        Assert.Contains("Azar 1405", month);
        var ics = Ok("--lang en export --years 1");
        Assert.Contains("BEGIN:VCALENDAR", ics);
        Assert.Contains("Sara’s birthday", ics);

        // `gahshomar open` starts the app on that day.
        App.KillAll();
        Ok("open 2026-12-25");
        var started = Stopwatch.StartNew();
        while (Process.GetProcessesByName("Gahshomar").Length == 0 && started.Elapsed < TimeSpan.FromSeconds(30))
            Thread.Sleep(300);
        Assert.NotEmpty(Process.GetProcessesByName("Gahshomar"));
        // Still running a few seconds later: it found its package data (a start outside the
        // package would fail at once).
        Thread.Sleep(5000);
        Assert.NotEmpty(Process.GetProcessesByName("Gahshomar"));
        App.KillAll();
    }
}
