namespace Gahshomar;

/// <summary>Command-line options. Real starts use the first few (Jump List, tray, startup task);
/// the rest let the UI tests and screenshots start the app in a known state.</summary>
public sealed record Options
{
    /// <summary>Started by the Widgets board (COM): no window.</summary>
    public bool ComServer { get; init; }
    /// <summary>Started at sign-in (startup task): tray only.</summary>
    public bool Background { get; init; }
    public string? Select { get; init; }
    public bool GoToday { get; init; }
    public bool NewEvent { get; init; }
    public bool Export { get; init; }
    public string? Page { get; init; }
    public bool Tray { get; init; }
    // tests
    public bool Reset { get; init; }
    public string? Today { get; init; }
    public bool Demo { get; init; }
    public bool NoTour { get; init; }
    public string? Lang { get; init; }
    public string? Theme { get; init; }
    public (int W, int H)? Size { get; init; }
    public string? Data { get; init; }
    public double? TextScale { get; init; }
    /// <summary>Dates to pin at start (comma separated, ISO).</summary>
    public string[]? Pins { get; init; }

    public static Options Parse(IEnumerable<string> args)
    {
        var o = new Options();
        foreach (var a in args)
        {
            var (k, v) = a.IndexOf('=') is var i and > 0 ? (a[..i], a[(i + 1)..]) : (a, null);
            o = k switch
            {
                "-RegisterProcessAsComServer" or "-Embedding" => o with { ComServer = true },
                "--background" => o with { Background = true },
                "--select" => o with { Select = v },
                "--go-today" => o with { GoToday = true },
                "--new-event" => o with { NewEvent = true },
                "--export" => o with { Export = true },
                "--page" => o with { Page = v },
                "--tray" => o with { Tray = true },
                "--reset" => o with { Reset = true },
                "--today" => o with { Today = v },
                "--demo" => o with { Demo = true },
                "--no-tour" => o with { NoTour = true },
                "--lang" => o with { Lang = v },
                "--theme" => o with { Theme = v },
                "--size" when v?.Split('x') is [var w, var h] => o with { Size = (int.Parse(w), int.Parse(h)) },
                "--data" => o with { Data = v },
                "--pins" => o with { Pins = v?.Split(',', StringSplitOptions.RemoveEmptyEntries) },
                "--text-scale" => o with { TextScale = double.Parse(v ?? "1", System.Globalization.CultureInfo.InvariantCulture) },
                _ => o,
            };
        }
        return o;
    }

    /// <summary>Splits a command line the way Windows does for simple cases (quotes, spaces).</summary>
    public static string[] Split(string? commandLine)
    {
        if (string.IsNullOrWhiteSpace(commandLine)) return [];
        var list = new List<string>();
        var cur = new System.Text.StringBuilder();
        var quoted = false;
        foreach (var c in commandLine)
        {
            if (c == '"') { quoted = !quoted; continue; }
            if (char.IsWhiteSpace(c) && !quoted) { if (cur.Length > 0) { list.Add(cur.ToString()); cur.Clear(); } continue; }
            cur.Append(c);
        }
        if (cur.Length > 0) list.Add(cur.ToString());
        return [.. list];
    }
}
