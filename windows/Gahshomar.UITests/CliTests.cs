using System.Text.Json.Nodes;
using System.Diagnostics;
using System.Text;
using FlaUI.Core.Tools;
using FlaUI.UIA3;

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
        // A program it started must not keep the pipes open (gahshomar open).
        Assert.True(Task.WaitAll([stdout, stderr], 10000), $"gahshomar {args} left its output open");
        return (p.ExitCode, stdout.Result.TrimEnd(), stderr.Result.TrimEnd());
    }

    static string Ok(string args)
    {
        var (code, output, err) = Run(args);
        Assert.True(code == 0, $"gahshomar {args} exited {code}: {err}");
        File.AppendAllText(Path.Combine(App.Shots, "cli.txt"), $"> gahshomar {args}\n{output}\n\n");
        return output;
    }

    /// <summary>`gahshomar mcp` answering one tools/call, as an assistant would ask it.</summary>
    static string Mcp(string tool, string arguments)
    {
        var psi = new ProcessStartInfo(Alias, "mcp")
        {
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            StandardOutputEncoding = Encoding.UTF8,
            UseShellExecute = false,
            CreateNoWindow = true,
        };
        psi.Environment["GAHSHOMAR_TODAY"] = App.Today;
        using var p = Process.Start(psi)!;
        var stdout = p.StandardOutput.ReadToEndAsync();
        p.StandardInput.Write(
            "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-06-18\",\"capabilities\":{},\"clientInfo\":{\"name\":\"ci\",\"version\":\"1\"}}}\n" +
            "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n" +
            $"{{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{{\"name\":\"{tool}\",\"arguments\":{arguments}}}}}\n");
        p.StandardInput.Close();
        Assert.True(p.WaitForExit(30000), "gahshomar mcp did not finish");
        var answer = stdout.Result.Split('\n', StringSplitOptions.RemoveEmptyEntries).Last();
        Assert.Contains("\"id\":2", answer);
        File.AppendAllText(Path.Combine(App.Shots, "cli.txt"), $"> gahshomar mcp ({tool})\n{answer}\n\n");
        return answer;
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
        Assert.Contains("Baba Bozorg’s memorial", coming);   // 3 Bahman, in 36 days
        Assert.DoesNotContain("Maman", coming);              // 5 Esfand: past the 60 days
        Assert.Contains("Yalda", coming);                    // an occasion
        var month = Ok("--lang en month");
        Assert.Contains("Azar 1405", month);
        var ics = Ok("--lang en export --years 1");
        Assert.Contains("BEGIN:VCALENDAR", ics);
        Assert.Contains("Sara’s birthday", ics);
        // An assistant asking `gahshomar mcp` gets the same saved events.
        Assert.Contains("Sara’s birthday", Mcp("upcoming", "{\"days\":60}"));
        // Linux only: the D-Bus service, the tray and the formats for Linux bars.
        foreach (var c in new[] { "service", "tray", "panel --format waybar", "panel --format genmon", "panel --format i3blocks" })
            Assert.NotEqual(0, Run(c).Code);

        // `gahshomar open` starts the app, as itself, on that day.
        App.KillAll();
        Ok("open 2026-12-25");
        var started = Retry.WhileNull(() => Process.GetProcessesByName("Gahshomar").FirstOrDefault(), TimeSpan.FromSeconds(30)).Result;
        Assert.NotNull(started);
        using (var automation = new UIA3Automation())
        {
            var app = FlaUI.Core.Application.Attach(started);
            var window = Retry.WhileNull(() => app.GetMainWindow(automation, TimeSpan.FromSeconds(2)), TimeSpan.FromSeconds(30)).Result;
            Assert.NotNull(window);
            var title = Retry.WhileNull(() => window.FindFirstDescendant(cf => cf.ByAutomationId("DayTitle")), TimeSpan.FromSeconds(15)).Result;
            Assert.NotNull(title);
            // In front of the runner's console, which the picture would otherwise show.
            window.SetForeground();
            App.Settle(800);
            App.ShotOf(window, "cli-open-2026-12-25");
            // The app keeps the language it saved (English here); 25 December 2026 is 4 Dey 1405.
            var day = title.N();
            Assert.True(day.Contains("December 25") || day.Contains("۴ دی"), $"gahshomar open 2026-12-25 shows \"{day}\"");
        }
        App.KillAll();
        Assert.Equal(2, Run("open 2026-13-40").Code);
    }

    /// <summary>linux/cli/tests/terminal_demo.py, found from the test's folder up to the repository.</summary>
    static string Script()
    {
        for (var d = new DirectoryInfo(AppContext.BaseDirectory); d is not null; d = d.Parent)
        {
            var f = Path.Combine(d.FullName, "linux", "cli", "tests", "terminal_demo.py");
            if (File.Exists(f)) return f;
        }
        throw new FileNotFoundException("terminal_demo.py not found above " + AppContext.BaseDirectory);
    }

    /// <summary>Gives the first event the app saved (LocalState, the app closed) another title.</summary>
    static void Retitle(string title)
    {
        var family = Environment.GetEnvironmentVariable("GAHSHOMAR_AUMID")!.Split('!')[0];
        var file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Packages", family, "LocalState", "gahshomar.json");
        var saved = JsonNode.Parse(File.ReadAllText(file))!;
        var events = JsonNode.Parse(saved["events.v2"]!.GetValue<string>())!;
        var list = events as JsonArray ?? events["events"]!.AsArray();
        list[0]!["title"] = title;
        saved["events.v2"] = events.ToJsonString();
        File.WriteAllText(file, saved.ToJsonString());
    }

    /// <summary>A half-space, lam with alef, brackets.</summary>
    const string Hard = "سالگرد خانه‌مان (سلام)";

    /// <summary>Films the command in a terminal for the visual review (GAHSHOMAR_CLI_FILMS), after the
    /// app saved its example events in each language. Raw: the captions are added on Linux.</summary>
    /// <param name="title">Another title for the first event: letters that terminals get wrong.</param>
    /// <param name="console">In the old console window, not in Windows Terminal.</param>
    [Theory, InlineData("en"), InlineData("fa"), InlineData("fa", Hard), InlineData("fa", Hard, true)]
    public void Film(string lang, string? title = null, bool console = false)
    {
        var dir = Environment.GetEnvironmentVariable("GAHSHOMAR_CLI_FILMS");
        if (dir is null) return;
        App.KillAll();
        using (new App(lang, ownData: true, demo: true)) { }
        App.KillAll();
        if (title is not null) Retitle(title);
        var name = title is null ? "cli-windows" : console ? "cli-windows-titles-console" : "cli-windows-titles";
        var script = Script();
        var psi = new ProcessStartInfo("python", $"\"{script}\" \"{Alias}\" {lang} \"{Path.Combine(dir, $"{name}-{lang}.mp4")}\"")
        {
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
        };
        if (title is not null) psi.Environment["GAHSHOMAR_DEMO_ONLY"] = "today,upcoming";
        if (console) psi.Environment["GAHSHOMAR_DEMO_CONSOLE"] = "1";
        using var p = Process.Start(psi)!;
        var output = p.StandardOutput.ReadToEndAsync();
        var errors = p.StandardError.ReadToEndAsync();
        var box = false;
        using (var automation = new UIA3Automation())
            for (var end = DateTime.Now.AddMinutes(3); !p.WaitForExit(2000) && DateTime.Now < end;)
                box |= MessageBoxInTerminal(automation);
        Assert.True(p.HasExited, "the film did not finish");
        Assert.True(p.ExitCode == 0, $"the film failed: {output.Result} {errors.Result}");
        Assert.False(box, "Windows Terminal shows a message box over the film");
    }

    /// <summary>Whether a Windows Terminal window shows a message of its own, such as "Failed to load
    /// settings", over the text.</summary>
    static bool MessageBoxInTerminal(UIA3Automation automation)
    {
        try
        {
            return automation.GetDesktop().FindAllChildren(cf => cf.ByClassName("CASCADIA_HOSTING_WINDOW_CLASS"))
                .Any(w => w.FindFirstDescendant(cf => cf.ByName("Failed to load settings").Or(cf.ByName("OK"))) is not null);
        }
        catch (Exception)
        {
            return false; // the window closed while it was read
        }
    }
}
