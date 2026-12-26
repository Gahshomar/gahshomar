using Gahshomar.Core;
using Gahshomar.Kit;
using Xunit;

namespace Gahshomar.Kit.Tests;

/// <summary>The PowerToys Command Palette page, as drawn in the mockups ("yalda" and "today").</summary>
public class PaletteTests
{
    const string Friday = "2026-12-18";

    static GlanceData Glance(string lang, Action<AppModel>? change = null)
    {
        var store = new MemoryStore();
        Demo.Seed(store, lang == "fa" ? AppLang.Fa : AppLang.En);
        var m = new AppModel(store, [lang], () => Friday);
        change?.Invoke(m);
        return new GlanceData(store, [lang]);
    }

    [Theory]
    [InlineData("")]
    [InlineData("today")]
    [InlineData("امروز")]
    public void TodayAndWhatIsComingUp(string query)
    {
        var rows = Palette.Find(Glance("en"), Friday, query);
        Assert.Equal(("Today", "Friday 27 Azar 1405", ""), (rows[0].Title, rows[0].Subtitle, rows[0].Tag));
        Assert.Equal(("Friday", "27 Azar 1405"), (rows[0].Heading, rows[0].Large));
        Assert.Equal([("Next", "Sara’s birthday · tomorrow")], rows[0].Details);
        Assert.Equal(("Sara’s birthday", "28 Azar", "Tomorrow"), (rows[1].Title, rows[1].Subtitle, rows[1].Tag));
        Assert.Equal(("Yalda night", "30 Azar", "in 3 days"), (rows[2].Title, rows[2].Subtitle, rows[2].Tag));
        Assert.All(rows, r => Assert.DoesNotContain("December", r.Title + r.Subtitle + r.Large));
    }

    [Fact]
    public void OccasionsAndEventsByNameInEitherLanguage()
    {
        var en = Assert.Single(Palette.Find(Glance("en"), Friday, "yalda"));
        Assert.Equal(("Yalda night", "Monday 30 Azar 1405", "in 3 days", "2026-12-21"), (en.Title, en.Subtitle, en.Tag, en.Date));
        Assert.Equal([("Date", "Monday 30 Azar 1405"), ("Kind", "Occasion")], en.Details);
        var fa = Assert.Single(Palette.Find(Glance("fa"), Friday, "yalda"));
        Assert.Equal(("شب یلدا", "دوشنبه ۳۰ آذر ۱۴۰۵", "۳ روز دیگر"), (fa.Title, fa.Subtitle, fa.Tag));
        Assert.Equal([("تاریخ", "دوشنبه ۳۰ آذر ۱۴۰۵"), ("نوع", "مناسبت")], fa.Details);
        Assert.Equal("Yearly event", Palette.Find(Glance("en"), Friday, "SARA")[0].Details[1].Value);
        // 93 days away: past Coming up's 60 days.
        Assert.Equal("Nowruz", Palette.Find(Glance("en"), Friday, "nowruz")[0].Title);
        Assert.Empty(Palette.Find(Glance("en"), Friday, "zzz"));
        Assert.Empty(Palette.Find(Glance("en", m => m.SetOccasions(false)), Friday, "yalda"));
    }

    [Theory]
    [InlineData("مراسم ۴۰")]
    [InlineData("40")]
    [InlineData("سالگي")] // the ي of an Arabic keyboard
    public void HoweverDigitsAndLettersWereTyped(string query)
    {
        var g = Glance("fa", m => Assert.Null(m.SaveEvent(m.DraftEvent() with { Title = "مراسم ۴۰ سالگی" }, null)));
        Assert.Equal("مراسم ۴۰ سالگی", Assert.Single(Palette.Find(g, Friday, query)).Title);
    }

    [Fact]
    public void ATypedDateInTheOtherCalendar()
    {
        var p = Palette.Find(Glance("en"), Friday, "1405/9/30")[0];
        Assert.Equal(("Monday December 21, 2026", "30 Azar 1405", "in 3 days"), (p.Title, p.Subtitle, p.Tag));
        Assert.Equal([("Date", "30 Azar 1405")], p.Details);
        var g = Palette.Find(Glance("fa"), Friday, "۲۰۲۷-۰۳-۲۱")[0];
        Assert.Equal("یکشنبه ۱ فروردین ۱۴۰۶", g.Title);
        Assert.Equal("272 days ago", Palette.Find(Glance("en"), Friday, "1405.1.1")[0].Tag);
        Assert.Empty(Palette.Find(Glance("en"), Friday, "1405/13/1"));
    }

    [Fact]
    public void AmongEverythingElseOnlyWhatIsMeant()
    {
        var g = Glance("en");
        Assert.Equal("Yalda night", Palette.Best(g, Friday, "yal")!.Title);
        Assert.Equal("Today", Palette.Best(g, Friday, "tod")!.Title);
        // Not on two letters, and not on a piece inside a word: people look for their programs there.
        Assert.Null(Palette.Best(g, Friday, "to"));
        Assert.Null(Palette.Best(g, Friday, "lda"));
        Assert.Equal("2026-12-21", Palette.Best(g, Friday, "2026/12/21")!.Date);
        // A version number or an address is no date.
        Assert.Null(Palette.Best(g, Friday, "1.2.3"));
        Assert.Null(Palette.Best(g, Friday, "10/2/5"));
    }
}
