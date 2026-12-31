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

    /// <summary>The card's text elements themselves, in its order.</summary>
    static IEnumerable<JsonObject> Blocks(JsonNode? n)
    {
        if (n is JsonObject o)
        {
            if (o["type"]?.GetValue<string>() == "TextBlock") yield return o;
            foreach (var p in o) foreach (var b in Blocks(p.Value)) yield return b;
        }
        else if (n is JsonArray a)
        {
            foreach (var x in a) foreach (var b in Blocks(x)) yield return b;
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

    /// <summary>The app's data with these yearly events, each on a Gregorian day, and the cultural occasions or not.</summary>
    static GlanceData With(string lang, string today, bool occasions, params (string Title, string Date)[] events)
    {
        var store = new MemoryStore();
        var m = new AppModel(store, [lang], () => today);
        foreach (var e in m.Events.ToList()) m.DeleteEvent(e.Id);
        m.SetOccasions(occasions);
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
        { "occasion", "en", ["Tirgan", "13 Tir · in 2 days"] },
        { "mixed", "en", ["Sara’s birthday", "12 Tir · tomorrow", "Tirgan", "13 Tir · in 2 days"] },
        { "two", "en", ["Sara’s birthday", "28 Azar · tomorrow", "Yalda night", "30 Azar · in 3 days"] },
        { "more", "en", ["2 more", "Sara’s birthday", "28 Azar · tomorrow", "Yalda night", "30 Azar · in 3 days"] },
        // The longest date, where a name of two lines costs an event.
        { "four", "en", ["3 more", "Sara’s birthday", "1 Khordad · tomorrow"] },
        { "long", "en", ["Mum and Dad’s wedding anniversary", "28 Azar · tomorrow", "Yalda night", "30 Azar · in 3 days"] },
        { "long-more", "en", ["2 more", "Mum and Dad’s wedding anniversary", "28 Azar · tomorrow"] },
        { "longest", "en", ["Maman’s birthday", "21 Khordad", "in 22 days"] },
        // Names of 73 letters: the count goes under the date, before the event.
        { "party", "en", ["Grandmother and Grandfather’s golden wedding anniversary party in Isfahan", "28 Azar · tomorrow"] },
        { "party-more", "en", ["1 more", "Grandmother and Grandfather’s golden wedding anniversary party in Isfahan", "28 Azar · tomorrow"] },
        { "party-longest", "en", ["Grandmother and Grandfather’s golden wedding anniversary party in Isfahan", "21 Khordad", "in 22 days"] },
        { "party-longest-more", "en", ["1 more", "Grandmother and Grandfather’s golden wedding anniversary party in Isfahan", "21 Khordad", "in 22 days"] },
        { "party", "fa", ["جشن پنجاهمین سالگرد ازدواج مادربزرگ و پدربزرگ در باغ خانوادگی اصفهان", "۲۸ آذر، فردا"] },
        { "party-more", "fa", ["۱ رویداد دیگر", "جشن پنجاهمین سالگرد ازدواج مادربزرگ و پدربزرگ در باغ خانوادگی اصفهان", "۲۸ آذر، فردا"] },
        { "party-longest", "fa", ["جشن پنجاهمین سالگرد ازدواج مادربزرگ و پدربزرگ در باغ خانوادگی اصفهان", "۲۱ خرداد، ۲۲ روز دیگر"] },
        { "party-longest-more", "fa", ["۱ رویداد دیگر", "جشن پنجاهمین سالگرد ازدواج مادربزرگ و پدربزرگ در باغ خانوادگی اصفهان", "۲۱ خرداد، ۲۲ روز دیگر"] },
        // About 80 letters, the most the app keeps: where the date is widest too, the end can become "…".
        { "longname-longest-more", "en", ["1 more", "Grandmother and Grandfather’s golden wedding anniversary party in Isfahan, Iran", "21 Khordad", "in 22 days"] },
        { "longname-longest-more", "fa", ["۱ رویداد دیگر", "جشن پنجاهمین سالگرد ازدواج مادربزرگ و پدربزرگ در باغ خانوادگی اصفهان با فامیل", "۲۱ خرداد، ۲۲ روز دیگر"] },
        { "none", "fa", [] },
        { "one", "fa", ["تولد سارا", "۲۸ آذر، فردا"] },
        { "occasion", "fa", ["جشن تیرگان", "۱۳ تیر، ۲ روز دیگر"] },
        { "mixed", "fa", ["تولد سارا", "۱۲ تیر، فردا", "جشن تیرگان", "۱۳ تیر، ۲ روز دیگر"] },
        { "two", "fa", ["تولد سارا", "۲۸ آذر، فردا", "شب یلدا", "۳۰ آذر، ۳ روز دیگر"] },
        { "more", "fa", ["۲ رویداد دیگر", "تولد سارا", "۲۸ آذر، فردا", "شب یلدا", "۳۰ آذر، ۳ روز دیگر"] },
        { "four", "fa", ["۲ رویداد دیگر", "تولد سارا", "۱ خرداد، فردا", "سالگرد پدربزرگ", "۱۴ خرداد، ۱۴ روز دیگر"] },
        { "long", "fa", ["سالگرد ازدواج مامان و بابا در اصفهان و شیراز", "۲۸ آذر، فردا", "شب یلدا", "۳۰ آذر، ۳ روز دیگر"] },
        { "long-more", "fa", ["۲ رویداد دیگر", "سالگرد ازدواج مامان و بابا در اصفهان و شیراز", "۲۸ آذر، فردا"] },
        { "longest", "fa", ["تولد مامان", "۲۱ خرداد، ۲۲ روز دیگر"] },
    };

    static string Party(string lang) => lang == "fa" ? "جشن پنجاهمین سالگرد ازدواج مادربزرگ و پدربزرگ در باغ خانوادگی اصفهان" : "Grandmother and Grandfather’s golden wedding anniversary party in Isfahan";

    static (string, string)[] Four(string lang) => lang == "fa"
        ? [("تولد سارا", "2026-05-22"), ("سالگرد پدربزرگ", "2026-06-04"), ("تولد مینا", "2026-06-18"), ("جشن تیرگان", "2026-07-04")]
        : [("Sara’s birthday", "2026-05-22"), ("Baba Bozorg’s memorial", "2026-06-04"), ("Mina’s birthday", "2026-06-18"), ("Tirgan", "2026-07-04")];

    static string SmallCard(string state, string lang)
    {
        var fa = lang == "fa";
        var today = state switch { _ when state.Contains("longest") => "2026-05-20", "occasion" or "mixed" => "2026-07-02", "four" => "2026-05-21", _ => "2026-12-18" }; // Wednesday 30 Ordibehesht, 11 Tir
        (string, string) sara = (fa ? "تولد سارا" : "Sara’s birthday", "2026-12-19"), yalda = (fa ? "شب یلدا" : "Yalda night", "2026-12-21"),
            anniversary = (fa ? "سالگرد ازدواج مامان و بابا در اصفهان و شیراز" : "Mum and Dad’s wedding anniversary", "2026-12-19"),
            maman = (fa ? "تولد مامان" : "Maman’s birthday", state.Contains("longest") ? "2026-06-11" : "2026-12-28");
        var party = Party(lang);
        var g = With(lang, today, state is "occasion" or "mixed", state switch
        {
            "none" or "occasion" => [],
            "one" => [sara],
            "mixed" => [(sara.Item1, "2026-07-03")],
            "longname-longest-more" => [(party + (fa ? " با فامیل" : ", Iran"), "2026-06-11"), (sara.Item1, "2026-06-13")],
            "party" => [(party, "2026-12-19")],
            "party-more" => [(party, "2026-12-19"), yalda],
            "party-longest" => [(party, "2026-06-11")],
            "party-longest-more" => [(party, "2026-06-11"), (sara.Item1, "2026-06-13")],
            "two" => [sara, yalda],
            "more" => [sara, yalda, maman, (maman.Item1 + " 2", "2027-01-11")],
            "long" => [anniversary, yalda],
            "long-more" => [anniversary, yalda, maman],
            // The size guide's example: Thursday 31 Ordibehesht 1405.
            "four" => Four(lang),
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

    /// <summary>Both languages: the right-to-left card mirrors the arrows by itself, so that they point outward.</summary>
    [Theory, InlineData("en"), InlineData("fa")]
    public void MonthArrowsAreMirroredByTheCard(string lang)
    {
        var card = WidgetCards.Month(Glance(lang), "2026-12-18", WidgetMonth.Start("2026-12-18"), "2026-12-18");
        Assert.Equal(["‹", "›"], Texts(JsonNode.Parse(card)!).Where(s => s is "‹" or "›"));
    }

    static JsonNode Months(GlanceData g, string today, WidgetMonth w, string picked) => JsonNode.Parse(WidgetCards.Month(g, today, w, picked))!;

    /// <summary>Whole events only, soonest first: the board drops what does not fit.</summary>
    [Theory]
    [InlineData("en", "days", 1)] // Azar 1405 from Monday: six weeks
    [InlineData("fa", "days", 2)] // from Saturday: five
    [InlineData("en", "months", 4)]
    [InlineData("fa", "months", 4)]
    public void MonthHasTheEventsThatFit(string lang, string mode, int events)
    {
        var w = WidgetMonth.Start("2026-12-18");
        var g = Glance(lang);
        var texts = Texts(Months(g, "2026-12-18", mode == "months" ? w.ShowMonths() : w, "2026-12-18")).ToList();
        Assert.Equal(g.UpcomingFrom("2026-12-18", events).Select(u => u.Title), texts.SkipWhile(s => s != g.Fmt.T.ComingUp).Where((_, i) => i % 4 == 2));
    }

    /// <summary>Six weeks leave room for a name of one line: a longer one is left out, not cut.</summary>
    [Fact]
    public void MonthCutsNoName()
    {
        var g = With("en", "2026-12-18", false, (Party("en"), "2026-12-19"));
        var texts = Texts(Months(g, "2026-12-18", WidgetMonth.Start("2026-12-18"), "2026-12-18")).ToList();
        Assert.DoesNotContain(Party("en"), texts);
        Assert.DoesNotContain(Strings.En.ComingUp, texts);
        Assert.Contains(Party("en"), Texts(Months(g, "2026-12-18", WidgetMonth.Start("2026-12-18").ShowMonths(), "2026-12-18")));
    }

    /// <summary>Today until another day is tapped, in both calendars, without their names.</summary>
    [Theory]
    [InlineData("en", "Friday 27 Azar 1405", "December 18, 2026", "Monday 30 Azar 1405", "December 21, 2026")]
    [InlineData("fa", "جمعه ۲۷ آذر ۱۴۰۵", "۱۸ دسامبر ۲۰۲۶", "دوشنبه ۳۰ آذر ۱۴۰۵", "۲۱ دسامبر ۲۰۲۶")]
    public void MonthShowsTheChosenDayInBothCalendars(string lang, string persian, string gregorian, string tapped, string tappedGregorian)
    {
        var w = WidgetMonth.Start("2026-12-18");
        Assert.Equal([persian, gregorian], Texts(Months(Glance(lang), "2026-12-18", w, "2026-12-18")).Take(2));
        Assert.Equal([tapped, tappedGregorian], Texts(Months(Glance(lang), "2026-12-18", w, "2026-12-21")).Take(2));
    }

    /// <summary>The board's "…" menu is on the right in both directions: a right-to-left card's dates begin beside it.</summary>
    [Theory, InlineData("en", 0), InlineData("fa", 1)]
    public void TheDatesStandClearOfTheMenu(string lang, int dates)
    {
        var g = Glance(lang);
        foreach (var card in new[] { Months(g, "2026-12-18", WidgetMonth.Start("2026-12-18"), "2026-12-18"), JsonNode.Parse(WidgetCards.Today(g, "2026-12-18", small: false))! })
        {
            var columns = card["body"]![0]!["columns"]!.AsArray();
            Assert.Equal(2, Texts(columns[dates]!).Count());
            Assert.Equal("30px", (string?)columns[1 - dates]!["width"]);
        }
    }

    /// <summary>A long name wraps and costs the last event; it is not cut.</summary>
    [Theory, InlineData(false, 3), InlineData(true, 2)]
    public void MediumHasThreeEventsOrFewerWithLongNames(bool longNames, int events)
    {
        var name = longNames ? "Mum and Dad’s wedding anniversary" : "Sara’s birthday";
        var card = JsonNode.Parse(WidgetCards.Today(With("en", "2026-12-18", false, [.. Enumerable.Range(1, 4).Select(i => ($"{name} {i}", $"2026-12-{18 + i}"))]), "2026-12-18", small: false))!;
        Assert.Equal(Enumerable.Range(1, events).Select(i => $"{name} {i}"), Texts(card).Where(s => s.StartsWith(name)));
    }

    static string[] Names(string lang, string events) => [.. events.Split(',').Select(e => e switch
    {
        "party" => Party(lang),
        "anniversary" => lang == "fa" ? "سالگرد ازدواج مامان و بابا در اصفهان و شیراز" : "Mum and Dad’s wedding anniversary",
        _ => lang == "fa" ? "تولد سارا" : "Sara’s birthday",
    })];

    /// <summary>The app's data with events of these names on the days after today, one a day.</summary>
    static GlanceData Coming(string lang, string today, string[] names) =>
        With(lang, today, false, [.. names.Select((n, i) => (n, $"{today[..8]}{int.Parse(today[8..]) + i + 1}"))]);

    /// <summary>Those of these names that the card shows, in its order. Each is whole, the name as it was
    /// typed, and the board may take the lines it needs for it: the text wraps and no number of lines is set.</summary>
    static List<string> WholeNames(JsonNode card, string[] names)
    {
        var shown = Blocks(card).Where(b => names.Contains(b["text"]!.GetValue<string>())).ToList();
        foreach (var b in shown)
        {
            Assert.True(b["wrap"]?.GetValue<bool>() == true, $"{b["text"]} does not wrap");
            Assert.Null(b["maxLines"]);
        }
        return [.. shown.Select(b => b["text"]!.GetValue<string>())];
    }

    /// <summary>Long names in Persian and English: an event is there with its whole name or not at all, soonest
    /// first, and nothing ends in "…". The longest name leaves room for one more event with a short name.</summary>
    [Theory]
    [InlineData("en", "party,party,party", 1)]
    [InlineData("fa", "party,party,party", 1)]
    [InlineData("en", "party,sara,sara", 2)]
    [InlineData("fa", "party,sara,sara", 2)]
    [InlineData("fa", "anniversary,anniversary,anniversary", 2)]
    public void MediumShowsLongNamesWhole(string lang, string events, int shown)
    {
        var names = Names(lang, events);
        var card = JsonNode.Parse(WidgetCards.Today(Coming(lang, "2026-12-18", names), "2026-12-18", small: false))!;
        Assert.Equal(names.Take(shown), WholeNames(card, names));
        Assert.DoesNotContain(Texts(card), s => s.Contains('…'));
    }

    /// <summary>The same under the month, in a month of five weeks and one of six, in both languages: six weeks
    /// leave room for a name of one line, five for one of two lines. The 12 months leave room for them all.</summary>
    [Theory]
    [InlineData("en", "2026-12-18", 6, "sara,party", 1)] // Azar 1405 from Monday
    [InlineData("fa", "2026-05-22", 6, "sara,party", 1)] // Khordad 1405 from Saturday
    [InlineData("fa", "2026-05-22", 6, "party,sara", 0)]
    [InlineData("en", "2026-05-22", 5, "anniversary,sara", 1)] // Khordad 1405 from Monday
    [InlineData("fa", "2026-12-18", 5, "anniversary,sara", 1)] // Azar 1405 from Saturday
    public void MonthShowsLongNamesWhole(string lang, string today, int weeks, string events, int shown)
    {
        var names = Names(lang, events);
        var g = Coming(lang, today, names);
        var w = WidgetMonth.Start(today);
        Assert.Equal(weeks * 7, g.Book.MonthGrid(w.Value, g.WeekStart, today, g.Prefs.Occasions).Days.Length);
        var card = Months(g, today, w, today);
        Assert.Equal(names.Take(shown), WholeNames(card, names));
        Assert.DoesNotContain(Texts(card), s => s.Contains('…'));
        // No heading over no events.
        Assert.Equal(shown > 0, Texts(card).Contains(g.Fmt.T.ComingUp));
        Assert.Equal(names, WholeNames(Months(g, today, w.ShowMonths(), today), names));
    }

    /// <summary>The board draws a widget's name on top unless the card says that there is none.</summary>
    [Fact]
    public void NoNameOnTop()
    {
        foreach (var card in new[] { WidgetCards.Today(Glance("en"), "2026-12-18", true), WidgetCards.Today(Glance("en"), "2026-12-18", false), WidgetCards.Month(Glance("en"), "2026-12-18", WidgetMonth.Start("2026-12-18"), "2026-12-18") })
            Assert.Contains("\"header\":null", card);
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
            // The size guide's example, its longest date, and a tapped day.
            const string thursday = "2026-05-21";
            var guide = With(lang, thursday, false, Four(lang));
            File.WriteAllText(Path.Combine(dir, $"medium-guide-{lang}.json"), WidgetCards.Today(guide, thursday, small: false));
            File.WriteAllText(Path.Combine(dir, $"month-guide-{lang}.json"), WidgetCards.Month(guide, thursday, WidgetMonth.Start(thursday), thursday));
            File.WriteAllText(Path.Combine(dir, $"months-guide-{lang}.json"), WidgetCards.Month(guide, thursday, WidgetMonth.Start(thursday).ShowMonths(), thursday));
            File.WriteAllText(Path.Combine(dir, $"month-tapped-{lang}.json"), WidgetCards.Month(guide, thursday, WidgetMonth.Start(thursday), "2026-05-15"));
            var longNames = With(lang, "2026-12-18", false, [(Party(lang), "2026-12-19"), (Party(lang), "2026-12-20"), (Party(lang), "2026-12-21")]);
            File.WriteAllText(Path.Combine(dir, $"medium-long-{lang}.json"), WidgetCards.Today(longNames, "2026-12-18", small: false));
            File.WriteAllText(Path.Combine(dir, $"month-long-{lang}.json"), WidgetCards.Month(longNames, "2026-12-18", w, "2026-12-18"));
            File.WriteAllText(Path.Combine(dir, $"months-long-{lang}.json"), WidgetCards.Month(longNames, "2026-12-18", w.ShowMonths(), "2026-12-18"));
            // Khordad 1405 has the other number of weeks: six from Saturday, five from Monday.
            const string khordad = "2026-05-22";
            var otherWeeks = Coming(lang, khordad, Names(lang, "anniversary,party"));
            File.WriteAllText(Path.Combine(dir, $"month-long-khordad-{lang}.json"), WidgetCards.Month(otherWeeks, khordad, WidgetMonth.Start(khordad), khordad));
        }
    }
}
