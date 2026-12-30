using System.Text.Json;
using System.Text.Json.Nodes;
using Gahshomar.Core;

namespace Gahshomar.Kit;

/// <summary>The Widgets board cards (Adaptive Cards 1.5, the board's own look and theme). Built
/// here rather than in the app so the tests can check them and render pictures of them.
/// Glance surfaces show the Persian date only (Windows' clock already shows the Gregorian one).</summary>
public static class WidgetCards
{
    static JsonObject Card(Fmt f, JsonArray body, JsonNode? select = null)
    {
        var c = new JsonObject
        {
            ["type"] = "AdaptiveCard", ["version"] = "1.5",
            ["$schema"] = "http://adaptivecards.io/schemas/adaptive-card.json",
            ["rtl"] = f.Lang.IsRtl(), ["body"] = body,
        };
        if (select is not null) c["selectAction"] = select;
        return c;
    }

    static JsonObject Text(string s, string? size = null, string? weight = null, string? color = null, bool subtle = false,
        string? align = null, bool wrap = false, int? maxLines = null, string? spacing = null) 
    {
        var o = new JsonObject { ["type"] = "TextBlock", ["text"] = s };
        if (size is not null) o["size"] = size;
        if (weight is not null) o["weight"] = weight;
        if (color is not null) o["color"] = color;
        if (subtle) o["isSubtle"] = true;
        if (align is not null) o["horizontalAlignment"] = align;
        if (wrap) o["wrap"] = true;
        if (maxLines is not null) o["maxLines"] = maxLines;
        if (spacing is not null) o["spacing"] = spacing;
        return o;
    }

    static JsonObject Execute(string verb, string title = "", JsonObject? data = null, string? style = null, string? id = null)
    {
        var o = new JsonObject { ["type"] = "Action.Execute", ["verb"] = verb };
        if (title.Length > 0) o["title"] = title;
        if (data is not null) o["data"] = data;
        if (style is not null) o["style"] = style;
        if (id is not null) o["id"] = id;
        return o;
    }

    static JsonObject Column(JsonArray items, string width = "stretch", string? valign = null, JsonNode? select = null, string? style = null)
    {
        var o = new JsonObject { ["type"] = "Column", ["width"] = width, ["items"] = items };
        if (valign is not null) o["verticalContentAlignment"] = valign;
        if (select is not null) o["selectAction"] = select;
        if (style is not null) o["style"] = style;
        return o;
    }

    static JsonObject Columns(params JsonObject[] cols) => new() { ["type"] = "ColumnSet", ["columns"] = new JsonArray(cols) };

    /// <summary>A dot in the marker colour the board offers: orange-ish "warning" for the user's
    /// events, "accent" for occasions (the board has no purple).</summary>
    static string DotColor(ItemKind k) => k == ItemKind.Event ? "warning" : "accent";

    static JsonArray Upcoming(GlanceData g, string today, int count)
    {
        var a = new JsonArray();
        foreach (var u in g.UpcomingFrom(today, count))
        {
            a.Add(Columns(
                Column([Text("●", color: DotColor(u.Kind), size: "small")], "auto", "center"),
                Column([Text(u.Title, maxLines: 1), Text(u.When, size: "small", subtle: true, spacing: "none")]),
                Column([Text(u.Countdown, size: "small", color: u.Days <= 1 ? "accent" : null, subtle: u.Days > 1)], "auto", "center")));
        }
        return a;
    }

    /// <summary>"Today": small = the date and up to two coming events (see <see cref="Small"/>);
    /// medium = the date, what is coming up and New yearly event. A click opens the app.</summary>
    public static string Today(GlanceData g, string today, bool small)
    {
        var f = g.Fmt; var t = f.T;
        var p = GahshomarCore.YmdOf(today, CalendarKind.Persian);
        var body = new JsonArray();
        if (small)
        {
            body.Add(Small(g, today, p));
            return Card(f, body, Execute("open")).ToJsonString();
        }
        body.Add(Text(f.Weekday(today), size: "small", color: "accent", weight: "bolder"));
        body.Add(Text(g.PersianDate(today), size: "large", weight: "bolder", spacing: "none"));
        body.Add(Text(t.ComingUp, size: "small", weight: "bolder", spacing: "medium"));
        foreach (var r in Upcoming(g, today, 3)) body.Add(r!.DeepClone());
        body.Add(new JsonObject { ["type"] = "ActionSet", ["actions"] = new JsonArray(Execute("new", "+ " + t.NewEvent)) });
        return Card(f, body, Execute("open")).ToJsonString();
    }

    // One pixel high, so that the board, which keeps a picture's shape, never makes a block taller than its text.
    const string EventFill = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAZAAAAABCAYAAADw8vieAAAAGklEQVR42mM8EcDwn2EUjIJRMApGwSggEQAAGbgCGSFu+g0AAAAASUVORK5CYII=";
    const string OccasionFill = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAZAAAAABCAYAAADw8vieAAAAGklEQVR42mOc6LjmP8MoGAWjYBSMglFAIgAAlg0Cf4PKLN8AAAAASUVORK5CYII=";
    /// <summary>A see-through grey, for the light and the dark board.</summary>
    const string MoreFill = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAZAAAAABCAYAAADw8vieAAAAGUlEQVR42mMsK2vQYxgFo2AUjIJRMApIBAANmAGcOO+uLwAAAABJRU5ErkJggg==";
    const string EventDot = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAABOklEQVR42q3VwUkDURDG8d+bzcUCxA5yEyzFi0SwhqSEHFKCqUFQbMSj4C0diAV4MbteZmEIUYzJwMLOvDd/5s3s+7a9XKvWYYsz3OEGl7jI9Xe84RkP+Cw5oCWwpT9ghhWmfrcNlniq+ZFOJOwejwnr8xkKZCjxae69z3igTfJlmwtzfGUs9lTVSjUjeJ7+At0ImxVY9wNs1yL3fmXuDNvIAaxq2f5utV0rnEVOc1qAh9oInOIu8tMYHG8Dbia4OvCYfhnWVeC8BI8Bwnk4sQU+Sg+O6R98BF4zcCxwwGvkRW8nOG3Dc6RqbDLQ/wPUZ+4GD5EStCzA4cCjjsAlPsf7+IQ1Jnm3+z9Wts2cdTK6SS50qRaKevR7FKYOb1Sk9ag06GOn7AVusx+xRyxaiW9y76K2q536F/ANfRJhLTEimS8AAAAASUVORK5CYII=";
    const string OccasionDot = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAABTElEQVR42q3VS0rsUBAG4C+VTFyAXO4Geia4BSfuQBRcg70EB+5Ae+hYUHTkShqc9Q4uLsCJSe6kIkWjYttdcMhJPX7qkfrTXB89KdKixx7OcYID/En7P7zgEXd4KzEg8tnk6XGKJW5xjL/pF3k/TtsyffsSL/ISGHGDe8ww5BlLBWPRz9L3JvWBpstLn4YLvJeM1uUjkwJ8ke9ztFHKnMDaL8DWJdL3PWNP0UcO4Kqm7edS23WFvchpzgrgpjIBznAe+WmMtpcRJx0ONyzTN8M6DOwX5TaAsB92LIHX0oNt+gevkSs07gBwxDJy0ZsdVNvgMZI1VqkYfgE0ZOwKd5EUdFkAxw1LnQAv8Tbt4wMW6HK3hx9m1mfMIjHaLg1tsoXCHsMnDFOHNzHSYmIaDLGW9hxn2Y/4hCyaol+l77y2q1v7jqbyn3/7C/gPBIVh/7/YLRoAAAAASUVORK5CYII=";

    // The board's small widget is 300 wide with margins of 16 and leaves 90 under its header.
    const int SmallWidth = 268, SmallHeight = 90, Gap = 12, BlockGap = 4, BlockPadding = 8, BlockMargins = 6, MoreHeight = 24, Line = 16;

    /// <summary>The small widget (Amir approved the drawing on 2026-12-26): the weekday, the day with the
    /// month above the year, and beside them the next two events of Coming up as blocks in their colour.
    /// When there are more, or a long name leaves no room, only the next one, under a line that counts the
    /// rest; a name that needs that line's room too sends the count under the date.</summary>
    static JsonObject Small(GlanceData g, string today, Ymd p)
    {
        var f = g.Fmt;
        var month = f.MonthName(CalendarKind.Persian, p.Month);
        var all = g.UpcomingFrom(today, int.MaxValue);
        var rest = all.Skip(1).ToList();
        var left = Math.Max(TextWidth(f.Weekday(today)), 36 + TextWidth(month));
        var width = SmallWidth - left - Gap - 2 * BlockPadding;

        var blocks = all.Select(u => Block(f, u, width, (SmallHeight - BlockGap) / 2)).ToList();
        var cards = new List<JsonObject>();
        string? count = null;
        if (all.Count <= 2 && blocks.All(b => b.Whole)) cards.AddRange(blocks.Select(b => b.Card));
        else
        {
            var under = Block(f, all[0], width, SmallHeight - MoreHeight - BlockGap);
            if (rest.Count > 0 && under.Whole) cards.AddRange([More(f, rest), under.Card]);
            else
            {
                if (rest.Count > 0)
                {
                    count = f.T.More(f.Num(rest.Count));
                    width -= Math.Max(0, TextWidth(count) - left);
                }
                cards.Add(Block(f, all[0], width, SmallHeight).Card);
            }
        }
        for (var i = 0; i < cards.Count; i++) cards[i]["spacing"] = i == 0 ? "none" : "small";

        var date = new JsonArray
        {
            Text(f.Weekday(today), size: "small", subtle: true),
            Tight(
                Column([Text(f.Num(p.Day), size: "extraLarge", weight: "bolder")], "auto", "center"),
                Column([], "6px"),
                Column([Text(month, size: "small", weight: "bolder"), Text(f.Num(p.Year), size: "small", weight: "bolder", spacing: "none")], "auto", "center")),
        };
        if (count is not null) date.Add(Text(count, size: "small", subtle: true, spacing: "small"));
        var events = Column(new JsonArray([.. cards]), valign: "bottom");
        events["minHeight"] = $"{SmallHeight}px";
        return Tight(Column(date, "auto"), Column([], $"{Gap}px"), events);
    }

    /// <summary>One event in a room this high: its name on the lines it needs, then the date and the days
    /// left, on a line each when one is too short for both. Where that is too high the date goes, and a name
    /// that still does not fit ends in "…"; the block is not <c>Whole</c> then.</summary>
    static (JsonObject Card, bool Whole) Block(Fmt f, GlanceData.Upcoming u, int width, int room)
    {
        var most = (room - BlockMargins) / Line;
        var lines = Wrapped(u.Title, width);
        string[] when = [u.When + f.Sep + Fmt.LowerFirst(u.Countdown)];
        if (TextWidth(when[0]) > width) when = [u.When, u.Countdown];
        var whole = lines + when.Length <= most;
        if (!whole && when.Length > 1) when = [u.Countdown];
        lines = Math.Min(lines, most - when.Length);
        return (Filled(u.Kind == ItemKind.Event ? EventFill : OccasionFill, (lines + when.Length) * Line + BlockMargins,
            Column([Text(u.Title, size: "small", weight: "bolder", color: "light", wrap: true, maxLines: most - when.Length),
                .. when.Select(s => Text(s, size: "small", color: "light", spacing: "none"))])), whole);
    }

    static JsonObject More(Fmt f, IReadOnlyList<GlanceData.Upcoming> rest)
    {
        var parts = rest.Take(3).Select(u => Column([new JsonObject
        {
            ["type"] = "Image", ["url"] = u.Kind == ItemKind.Event ? EventDot : OccasionDot, ["width"] = "10px", ["height"] = "10px", ["altText"] = "",
        }], "12px", "center")).ToList();
        parts.Add(Column([], "4px"));
        parts.Add(Column([Text(f.T.More(f.Num(rest.Count)), size: "small", weight: "bolder")], valign: "center"));
        return Filled(MoreFill, MoreHeight, [.. parts]);
    }

    /// <summary>A block in one colour. The board pads a container only for its own styles, whose colours
    /// are not ours, so the margins are columns.</summary>
    static JsonObject Filled(string fill, int height, params JsonObject[] columns) => new()
    {
        ["type"] = "Container", ["backgroundImage"] = new JsonObject { ["url"] = fill, ["fillMode"] = "cover" },
        ["minHeight"] = $"{height}px", ["verticalContentAlignment"] = "center",
        ["items"] = new JsonArray(Tight([Column([], $"{BlockPadding}px"), .. columns, Column([], $"{BlockPadding}px")])),
    };

    /// <summary>Columns with no space between them.</summary>
    static JsonObject Tight(params JsonObject[] cols)
    {
        foreach (var c in cols) c["spacing"] = "none";
        var set = Columns(cols);
        set["spacing"] = "none";
        return set;
    }

    /// <summary>About how wide the board draws small bold text (Segoe UI at 12 px), rather too wide than too narrow.</summary>
    static int TextWidth(string s) => (int)Math.Ceiling(1.05 * s.Sum(c => c switch
    {
        '\u200c' or (>= '\u064b' and <= '\u065f') => 0,
        ' ' or 'i' or 'j' or 'l' or 'I' or '.' or ',' or '’' or '\'' or '·' or '،' or 'ا' or 'آ' => 3.4,
        'f' or 'r' or 't' or '(' or ')' or '-' or 'ر' or 'ز' or 'د' or 'ذ' or 'و' or 'ل' => 4.7,
        'a' or 'c' or 'e' or 'k' or 's' or 'v' or 'x' or 'y' or 'z' => 6.4,
        'm' or 'w' or 'M' or 'W' or 'س' or 'ش' or 'ص' or 'ض' => 10.5,
        >= 'A' and <= 'Z' => 8.0,
        _ => 7.0,
    }));

    /// <summary>The lines a name takes when it breaks between words.</summary>
    static int Wrapped(string s, int width)
    {
        var lines = 1;
        var x = 0;
        foreach (var word in s.Split(' '))
        {
            var w = TextWidth(word);
            if (x > 0 && x + 4 + w > width) { lines++; x = 0; }
            x += (x > 0 ? 4 : 0) + w;
            while (x > width) { lines++; x -= width; }
        }
        return lines;
    }

    /// <summary>"Month" (large): the tapped (or today's) Persian date, the calendar switch, ‹ ›
    /// Today, the month's name (opens the 3×4 months), the grid and the next two things.</summary>
    public static string Month(GlanceData g, string today, WidgetMonth w, string picked)
    {
        var f = g.Fmt; var t = f.T;
        var rtl = f.Lang.IsRtl();
        var mo = w.Value;
        var body = new JsonArray
        {
            Text(f.Weekday(picked), size: "small", color: "accent", weight: "bolder"),
            Text(g.PersianDate(picked), size: "large", weight: "bolder", spacing: "none"),
            new JsonObject
            {
                ["type"] = "ActionSet",
                ["actions"] = new JsonArray(
                    Execute("persian", t.Persian, style: w.Persian ? "positive" : null, id: "persian"),
                    Execute("gregorian", t.Gregorian, style: w.Persian ? null : "positive", id: "gregorian"),
                    Execute("today", t.Today, id: "today")),
            },
        };
        var room = true; // for Coming up under the calendar
        var title = w.Mode == "months" ? f.Num(mo.Year) : f.MonthTitle(mo);
        // The arrows are mirrored characters: in the right-to-left card ‹ is drawn as ›.
        body.Add(Columns(
            Column([Text(title + " ⌄", weight: "bolder")], valign: "center", select: Execute("months")),
            Column([Text("‹", size: "large", align: "center")], "40px", "center", Execute("prev")),
            Column([Text("›", size: "large", align: "center")], "40px", "center", Execute("next"))));

        if (w.Mode == "months")
        {
            for (var r = 0; r < 4; r++)
            {
                var cols = new List<JsonObject>();
                for (var c = 0; c < 3; c++)
                {
                    var n = r * 3 + c + 1;
                    // Plain text, no styled container: a container's padding left too little room
                    // and cut long names such as Ordibehesht. The open month is accent and bold.
                    var on = n == mo.Number;
                    cols.Add(Column([Text(f.MonthName(mo.Calendar, n), align: "center", weight: on ? "bolder" : null, color: on ? "accent" : null)],
                        valign: "center", select: Execute("pick", data: new JsonObject { ["month"] = n })));
                }
                body.Add(Columns([.. cols]));
            }
        }
        else
        {
            var grid = g.Book.MonthGrid(mo, g.WeekStart, today, g.Prefs.Occasions);
            // Persian short names (پنجشنبه…) don't fit a seventh of a widget: initials, as the app.
            string head(Weekday d) { var n = f.WeekdayName(d, true); return rtl ? n[..1] : n; }
            body.Add(Columns(grid.Weekdays.Select(d => Column([Text(head(d), size: "small", subtle: true, align: "center", maxLines: 1)])).ToArray()));
            // Six weeks fill the widget: the board would show the heading and drop the list.
            room = grid.Days.Length / 7 < 6;
            for (var r = 0; r < grid.Days.Length / 7; r++)
            {
                var cols = new List<JsonObject>();
                for (var c = 0; c < 7; c++)
                {
                    var d = grid.Days[r * 7 + c];
                    var dot = d.HasEvents ? Text("•", color: "warning", size: "small", align: "center", spacing: "none")
                        : d.HasOccasions ? Text("•", color: "accent", size: "small", align: "center", spacing: "none")
                        : Text(" ", size: "small", spacing: "none");
                    // Today in accent, the tapped day bold (the header names it); no styled container,
                    // whose padding wrapped two-digit days in a seventh of the widget.
                    var num = Text(f.Num(d.DayOfMonth), align: "center", subtle: !d.InMonth,
                        weight: d.IsToday || d.Date == picked ? "bolder" : null, color: d.IsToday ? "accent" : null);
                    cols.Add(Column([num, dot], select: Execute("day", data: new JsonObject { ["date"] = d.Date })));
                }
                var set = Columns([.. cols]);
                set["spacing"] = "none";
                body.Add(set);
            }
        }
        if (room)
        {
            body.Add(Text(t.ComingUp, size: "small", weight: "bolder", spacing: "medium"));
            foreach (var r in Upcoming(g, today, 2)) body.Add(r!.DeepClone());
        }
        return Card(f, body).ToJsonString();
    }

    /// <summary>A value from an Action.Execute's data (the board passes it as JSON text).</summary>
    public static string? Arg(string json, string key)
    {
        try
        {
            using var d = JsonDocument.Parse(json);
            return d.RootElement.TryGetProperty(key, out var v) ? v.ValueKind == JsonValueKind.String ? v.GetString() : v.ToString() : null;
        }
        catch (JsonException) { return null; }
    }
}
