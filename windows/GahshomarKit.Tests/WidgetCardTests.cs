using System.Text.Json.Nodes;
using Gahshomar.Kit;
using Xunit;

namespace Gahshomar.Kit.Tests;

public class WidgetCardTests
{
    static GlanceData Glance(string lang)
    {
        var store = new MemoryStore();
        Demo.Seed(store, lang == "fa" ? AppLang.Fa : AppLang.En);
        _ = new AppModel(store, [lang], () => "2026-12-18");
        return new GlanceData(store, [lang]);
    }

    static IEnumerable<string> Texts(JsonNode? n)
    {
        if (n is JsonObject o)
        {
            if (o["type"]?.GetValue<string>() == "TextBlock") yield return o["text"]!.GetValue<string>();
            foreach (var p in o) foreach (var s in Texts(p.Value)) yield return s;
        }
        else if (n is JsonArray a)
        {
            foreach (var x in a) foreach (var s in Texts(x)) yield return s;
        }
    }

    [Fact]
    public void TodayShowsThePersianDateOnly()
    {
        var small = JsonNode.Parse(WidgetCards.Today(Glance("en"), "2026-12-18", small: true))!;
        Assert.Equal("1.5", small["version"]!.GetValue<string>());
        var texts = Texts(small).ToList();
        Assert.Contains("27", texts);
        Assert.Contains("Azar 1405", texts);
        Assert.DoesNotContain(texts, s => s.Contains("December"));
        var medium = Texts(JsonNode.Parse(WidgetCards.Today(Glance("en"), "2026-12-18", small: false))!).ToList();
        Assert.Contains("27 Azar 1405", medium);
        Assert.Contains("Sara’s birthday", medium);
        Assert.Contains("Tomorrow", medium);
    }

    [Fact]
    public void PersianCardsAreRightToLeftWithPersianDigits()
    {
        var card = JsonNode.Parse(WidgetCards.Today(Glance("fa"), "2026-12-18", small: true))!;
        Assert.True(card["rtl"]!.GetValue<bool>());
        Assert.Contains("۲۷", Texts(card));
    }

    [Fact]
    public void MonthHasControlsGridAndMonthPicker()
    {
        var g = Glance("en");
        var w = WidgetMonth.Start("2026-12-18");
        var card = WidgetCards.Month(g, "2026-12-18", w, "2026-12-18");
        foreach (var verb in new[] { "\"persian\"", "\"gregorian\"", "\"today\"", "\"prev\"", "\"next\"", "\"months\"", "\"day\"" })
            Assert.Contains(verb, card);
        var texts = Texts(JsonNode.Parse(card)!).ToList();
        Assert.Contains("Azar 1405 ⌄", texts);
        Assert.Contains("30", texts);
        var months = Texts(JsonNode.Parse(WidgetCards.Month(g, "2026-12-18", w.ShowMonths(), "2026-12-18"))!).ToList();
        Assert.Contains("Farvardin", months);
        Assert.Contains("Esfand", months);
        Assert.Equal("2026-12-21", WidgetCards.Arg("{\"date\":\"2026-12-21\"}", "date"));
        Assert.Equal("3", WidgetCards.Arg("{\"month\":3}", "month"));
        Assert.Null(WidgetCards.Arg("nope", "month"));
    }

    /// <summary>A month of six weeks fills the widget, and the board drops what does not fit: no
    /// "Coming up" heading then, as nothing would stand under it.</summary>
    [Theory]
    [InlineData("en", false)] // Azar 1405 from Monday: six weeks
    [InlineData("fa", true)] // from Saturday: five
    public void ComingUpOnlyWhereItFits(string lang, bool fits)
    {
        var g = Glance(lang);
        var texts = Texts(JsonNode.Parse(WidgetCards.Month(g, "2026-12-18", WidgetMonth.Start("2026-12-18"), "2026-12-18"))!).ToList();
        Assert.Equal(fits, texts.Contains(lang == "fa" ? Strings.Fa.ComingUp : Strings.En.ComingUp));
    }

    /// <summary>Writes every widget card (fa/en; Today small and medium, Month days and months) to
    /// GAHSHOMAR_CARDS, for windows/scripts/render-widgets.mjs to draw for the visual review: the
    /// Widgets board itself is missing on the CI's Windows Server.</summary>
    [Fact]
    public void WriteCardsForPictures()
    {
        var dir = Environment.GetEnvironmentVariable("GAHSHOMAR_CARDS");
        if (dir is null) return;
        Directory.CreateDirectory(dir);
        foreach (var lang in new[] { "fa", "en" })
        {
            var g = Glance(lang);
            File.WriteAllText(Path.Combine(dir, $"today-small-{lang}.json"), WidgetCards.Today(g, "2026-12-18", small: true));
            File.WriteAllText(Path.Combine(dir, $"today-medium-{lang}.json"), WidgetCards.Today(g, "2026-12-18", small: false));
            var w = WidgetMonth.Start("2026-12-18");
            File.WriteAllText(Path.Combine(dir, $"month-{lang}.json"), WidgetCards.Month(g, "2026-12-18", w, "2026-12-18"));
            File.WriteAllText(Path.Combine(dir, $"months-{lang}.json"), WidgetCards.Month(g, "2026-12-18", w.ShowMonths(), "2026-12-18"));
        }
    }
}
