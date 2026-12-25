using System.Runtime.InteropServices;
using Gahshomar.Core;
using Gahshomar.Kit;
using Microsoft.CommandPalette.Extensions;
using Microsoft.CommandPalette.Extensions.Toolkit;
using Microsoft.UI.Dispatching;
using Color = System.Drawing.Color;
using Windows.UI.ViewManagement;

namespace Gahshomar.Glance;

/// <summary>The PowerToys Command Palette extension: "Gahshomar" with today's Persian date in the
/// palette, its page (today, what is coming up, search with the details beside it), and one result
/// among everything else for a name or a date typed on the palette's first page. The palette finds it
/// by the manifest's com.microsoft.commandpalette entry and starts the app without a window; what is
/// found and how it is worded is in <see cref="Palette"/>.</summary>
public static class PaletteServer
{
    public const string ClassId = "7014cd1a-5451-4fee-bd7e-b476a65f91e4";
    static uint cookie;

    public static void Start(AppHost host)
    {
        try { cookie = ComClass.Register<IExtension>(ClassId, new PaletteExtension(new PaletteCommands(host))); }
        catch (Exception e) { Crash.Log(e); }
    }

    public static void Stop()
    {
        if (cookie != 0) ComClass.Revoke(cookie);
        cookie = 0;
    }
}

[Guid(PaletteServer.ClassId)]
sealed partial class PaletteExtension(PaletteCommands commands) : IExtension
{
    public object? GetProvider(ProviderType type) => type == ProviderType.Commands ? commands : null;

    /// <summary>The palette closed or reloads its extensions; the app itself goes on.</summary>
    public void Dispose() { }
}

/// <summary>The entry on the palette's first page and the result for what is typed there. Calls come
/// from the palette on any thread.</summary>
sealed partial class PaletteCommands : CommandProvider
{
    readonly AppHost host;
    readonly PalettePage page;
    readonly CommandItem entry;
    readonly PaletteResult result;
    readonly Lock gate = new();
    string shown = "";

    public PaletteCommands(AppHost host)
    {
        this.host = host;
        Id = "gahshomar";
        // Shows today's date: the palette must ask for it, not keep yesterday's.
        Frozen = false;
        page = new PalettePage(host);
        entry = new CommandItem(page);
        result = new PaletteResult(host);
        Update();
        // Each new text is told to the palette's process, for which the app's window must not wait.
        host.Changed += () => Task.Run(Update);
        PaletteIcons.OnAccentChanged(Update);
    }

    /// <summary>A new day, language or event; the app also calls this for each click on a day.</summary>
    void Update()
    {
        lock (gate)
        try
        {
            var today = host.Clock();
            var now = string.Join('\n', today, host.Store.Get(AppModel.Keys.Prefs), host.Store.Get(AppModel.Keys.Events),
                PaletteIcons.Accent(true), PaletteIcons.Accent(false));
            if (now == shown) return;
            shown = now;
            var g = host.Glance();
            var icon = PaletteIcons.For(g, today, null);
            DisplayName = g.Fmt.T.App;
            Icon = icon;
            page.Update(g, icon);
            entry.Icon = icon;
            entry.Title = g.Fmt.T.App;
            entry.Subtitle = PaletteText.Line(g, Palette.Find(g, today, "")[0].Subtitle);
        }
        catch (Exception e) { Crash.Log(e); }
    }

    public override ICommandItem[] TopLevelCommands() => [entry];
    public override IFallbackCommandItem[] FallbackCommands() => [result];
}

/// <summary>Gahshomar's page: the list, and beside it the details of the chosen row.</summary>
sealed partial class PalettePage : DynamicListPage
{
    readonly AppHost host;

    public PalettePage(AppHost host)
    {
        this.host = host;
        Id = "gahshomar.page";
        ShowDetails = true;
    }

    public void Update(GlanceData g, IconInfo icon)
    {
        var t = g.Fmt.T;
        Icon = icon;
        Title = Name = t.App;
        PlaceholderText = t.SearchHint;
        EmptyContent = new CommandItem(new NoOpCommand()) { Title = t.NothingFound, Icon = icon };
        RaiseItemsChanged();
    }

    public override void UpdateSearchText(string oldSearch, string newSearch) => RaiseItemsChanged();

    public override IListItem[] GetItems()
    {
        try
        {
            var g = host.Glance();
            var rows = Palette.Find(g, host.Clock(), SearchText).Select(r => (IListItem)Item(g, r)).ToArray();
            return new Section(g.Fmt.T.App, rows).Items;
        }
        catch (Exception e) { Crash.Log(e); return []; }
    }

    static ListItem Item(GlanceData g, PaletteRow r)
    {
        string L(string s) => PaletteText.Line(g, s);
        return new ListItem(new OpenDayCommand(r.Date, g.Fmt.T.OpenIn))
        {
            Title = L(r.Title),
            Subtitle = L(r.Subtitle),
            Icon = PaletteIcons.For(g, r.Date, r.Kind),
            Tags = r.Tag.Length > 0 ? [new Tag(L(r.Tag))] : [],
            Details = new Details
            {
                Title = L(r.Heading),
                Body = "## " + L(r.Large),
                Metadata = r.Details.Select(d => (IDetailsElement)new DetailsElement { Key = L(d.Key), Data = new DetailsLink { Text = L(d.Value) } }).ToArray(),
            },
        };
    }
}

/// <summary>The result on the palette's first page; without a title the palette leaves it out.</summary>
sealed partial class PaletteResult(AppHost host) : FallbackCommandItem(new OpenDayCommand("", ""), "Gahshomar", "gahshomar.result")
{
    public override void UpdateQuery(string query)
    {
        try
        {
            var g = host.Glance();
            var row = Palette.Best(g, host.Clock(), query);
            // Without a title of its own the row would take its command's name.
            Command = row is null ? new OpenDayCommand("", "") : new OpenDayCommand(row.Date, g.Fmt.T.OpenIn);
            if (row is not null)
            {
                Icon = PaletteIcons.For(g, row.Date, row.Kind);
                Subtitle = PaletteText.Line(g, row.Tag.Length > 0 ? row.Subtitle + g.Fmt.Sep + row.Tag : row.Subtitle);
            }
            Title = row is null ? "" : PaletteText.Line(g, row.Title);
        }
        catch (Exception e) { Crash.Log(e); }
    }
}

/// <summary>Opens the app's window on a day and closes the palette.</summary>
sealed partial class OpenDayCommand : InvokableCommand
{
    readonly string date;
    static readonly DispatcherQueue Queue = App.Current!.Queue;

    public OpenDayCommand(string date, string name)
    {
        this.date = date;
        Id = "gahshomar.open." + date;
        Name = name;
    }

    public override ICommandResult Invoke()
    {
        Queue.TryEnqueue(() => App.Current!.Show(new Options { Select = date }));
        return CommandResult.Dismiss();
    }
}

static class PaletteText
{
    const char Rlm = '\u200F';

    /// <summary>The palette sets every line from left to right; a Persian line that starts or ends in a
    /// digit keeps its order between two right-to-left marks.</summary>
    public static string Line(GlanceData g, string s) => g.Fmt.Lang.IsRtl() ? Rlm + s + Rlm : s;
}

/// <summary>Each row's icon: the page of its Persian day, in Windows' accent colour for today and
/// in the app's two marker colours (App.xaml) for events and occasions. Each is drawn once.</summary>
static class PaletteIcons
{
    const int Size = 64;
    static readonly Lock gate = new();
    static readonly UISettings settings = new();
    static string Dir => Path.Combine(Windows.Storage.ApplicationData.Current.LocalFolder.Path, "palette");

    /// <summary>Someone chose another accent colour in Windows.</summary>
    public static void OnAccentChanged(Action then) => settings.ColorValuesChanged += (_, _) => then();

    /// <summary>The shades Windows itself uses for accent-coloured text and lines.</summary>
    public static Color Accent(bool light)
    {
        var c = settings.GetColorValue(light ? UIColorType.AccentDark1 : UIColorType.AccentLight2);
        return Color.FromArgb(c.R, c.G, c.B);
    }

    public static IconInfo For(GlanceData g, string date, ItemKind? kind)
    {
        var day = DayGlyph.For(date, g.Prefs.Lang, g.Prefs.Names);
        IconData One(bool light) => new(Draw(day, g.Prefs.Lang, kind, light));
        return new IconInfo(One(true), One(false));
    }

    static string Draw(DayGlyph day, AppLang lang, ItemKind? kind, bool light)
    {
        var color = kind switch
        {
            ItemKind.Event => Color.FromArgb(0xF7, 0x63, 0x0C),
            ItemKind.Occasion => Color.FromArgb(0x9B, 0x4F, 0xD0),
            _ => Accent(light),
        };
        var number = string.Concat(day.Day.Select(c => (int)char.GetNumericValue(c)));
        var path = Path.Combine(Dir, $"{color.ToArgb():x8}-{lang.Code()}-{number}.png");
        lock (gate)
        {
            if (!File.Exists(path))
                using (var b = DateIcon.Draw(day, Size, color, withMonth: false)) DateIcon.SavePng(b, path);
        }
        return path;
    }
}
