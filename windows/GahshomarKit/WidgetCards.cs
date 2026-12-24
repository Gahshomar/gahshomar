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

    /// <summary>"Today": small = the day number large with weekday and month; medium adds what is
    /// coming up and New yearly event. A click opens the app.</summary>
    public static string Today(GlanceData g, string today, bool small)
    {
        var f = g.Fmt; var t = f.T;
        var p = GahshomarCore.YmdOf(today, CalendarKind.Persian);
        var body = new JsonArray();
        if (small)
        {
            body.Add(Columns(
                Column([Text(f.Num(p.Day), size: "extraLarge", weight: "bolder")], "auto", "center"),
                Column([
                    Text(f.Weekday(today), size: "small", color: "accent", weight: "bolder"),
                    Text(f.MonthName(CalendarKind.Persian, p.Month) + " " + f.Num(p.Year), size: "medium", spacing: "none"),
                ], valign: "center")));
            return Card(f, body, Execute("open")).ToJsonString();
        }
        body.Add(Text(f.Weekday(today), size: "small", color: "accent", weight: "bolder"));
        body.Add(Text(g.PersianDate(today), size: "large", weight: "bolder", spacing: "none"));
        body.Add(Text(t.ComingUp, size: "small", weight: "bolder", spacing: "medium"));
        foreach (var r in Upcoming(g, today, 3)) body.Add(r!.DeepClone());
        body.Add(new JsonObject { ["type"] = "ActionSet", ["actions"] = new JsonArray(Execute("new", "+ " + t.NewEvent)) });
        return Card(f, body, Execute("open")).ToJsonString();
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
        body.Add(Columns(
            Column([Text(title + " ⌄", weight: "bolder")], valign: "center", select: Execute("months")),
            Column([Text(rtl ? "›" : "‹", size: "large", align: "center")], "40px", "center", Execute("prev")),
            Column([Text(rtl ? "‹" : "›", size: "large", align: "center")], "40px", "center", Execute("next"))));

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
