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
        Assert.Contains("Azar", texts);
        Assert.Contains("1405", texts);
        Assert.DoesNotContain(texts, s => s.Contains("December"));
        var medium = Texts(JsonNode.Parse(WidgetCards.Today(Glance("en"), "2026-12-18", small: false))!).ToList();
        Assert.Contains("27 Azar 1405", medium);
        Assert.Contains("Sara’s birthday", medium);
        Assert.Contains("Tomorrow", medium);
    }

    /// <summary>The app's data with these yearly events, each on a Gregorian day, and no occasions.</summary>
    static GlanceData With(string lang, string today, params (string Title, string Date)[] events)
    {
        var store = new MemoryStore();
        var m = new AppModel(store, [lang], () => today);
        foreach (var e in m.Events.ToList()) m.DeleteEvent(e.Id);
        m.SetOccasions(false);
        foreach (var (title, date) in events)
        {
            m.Select(date);
            Assert.Null(m.SaveEvent(m.DraftEvent() with { Id = $"e{m.Events.Length}", Title = title }, null));
        }
        return new GlanceData(store, [lang]);
    }

    /// <summary>Every state of the small widget, with what it shows beside the date.</summary>
    public static TheoryData<string, string, string[]> SmallStates => new()
    {
        { "none", "en", [] },
        { "one", "en", ["Sara’s birthday", "28 Azar · tomorrow"] },
        { "two", "en", ["Sara’s birthday", "28 Azar · tomorrow", "Yalda night", "30 Azar · in 3 days"] },
        { "more", "en", ["3 more", "Sara’s birthday", "28 Azar · tomorrow"] },
        { "long", "en", ["1 more", "Mum and Dad’s wedding anniversary", "28 Azar · tomorrow"] },
        { "longest", "en", ["Maman’s birthday", "in 22 days"] },
        { "none", "fa", [] },
        { "one", "fa", ["تولد سارا", "۲۸ آذر، فردا"] },
        { "two", "fa", ["تولد سارا", "۲۸ آذر، فردا", "شب یلدا", "۳۰ آذر، ۳ روز دیگر"] },
        { "more", "fa", ["۳ رویداد دیگر", "تولد سارا", "۲۸ آذر، فردا"] },
        { "long", "fa", ["۱ رویداد دیگر", "سالگرد ازدواج مامان و بابا در اصفهان و شیراز", "۲۸ آذر، فردا"] },
        { "longest", "fa", ["تولد مامان", "۲۱ خرداد، ۲۲ روز دیگر"] },
    };

    static string SmallCard(string state, string lang)
    {
        var fa = lang == "fa";
        var today = state == "longest" ? "2026-05-20" : "2026-12-18"; // Wednesday 30 Ordibehesht
        (string, string) sara = (fa ? "تولد سارا" : "Sara’s birthday", "2026-12-19"), yalda = (fa ? "شب یلدا" : "Yalda night", "2026-12-21"),
            anniversary = (fa ? "سالگرد ازدواج مامان و بابا در اصفهان و شیراز" : "Mum and Dad’s wedding anniversary", "2026-12-19"),
            maman = (fa ? "تولد مامان" : "Maman’s birthday", state == "longest" ? "2026-06-11" : "2026-12-28");
        var g = With(lang, today, state switch
        {
            "none" => [],
            "one" => [sara],
            "two" => [sara, yalda],
            "more" => [sara, yalda, maman, (maman.Item1 + " 2", "2027-01-11")],
            "long" => [anniversary, yalda],
            _ => [maman],
        });
        return WidgetCards.Today(g, today, small: true);
    }

    [Theory, MemberData(nameof(SmallStates))]
    public void SmallShowsWhatFits(string state, string lang, string[] beside) =>
        Assert.Equal(beside, Texts(JsonNode.Parse(SmallCard(state, lang))!).Skip(4)); // weekday, day, month, year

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
    /// GAHSHOMAR_CARDS, for windows/scripts/render-widgets.mjs to draw for the website and the
    /// visual review.</summary>
    [Fact]
    public void WriteCardsForPictures()
    {
        var dir = Environment.GetEnvironmentVariable("GAHSHOMAR_CARDS");
        if (dir is null) return;
        Directory.CreateDirectory(dir);
        foreach (var row in SmallStates)
            File.WriteAllText(Path.Combine(dir, $"small-{row.Data.Item1}-{row.Data.Item2}.json"), SmallCard(row.Data.Item1, row.Data.Item2));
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
