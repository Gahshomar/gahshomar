using System.Text.Json;
using Gahshomar.Core;

namespace Gahshomar.Kit;

/// <summary>Example events for screenshots and UI tests (launch option --demo): the same people as
/// the design mockups. Never used for real users.</summary>
public static class Demo
{
    public static YearlyEvent[] Events(AppLang lang)
    {
        YearlyEvent Ev(string id, string fa, string en, byte m, byte d, int? y) =>
            new(id, lang == AppLang.Fa ? fa : en, null, CalendarKind.Persian, m, d, y, 1, "", false);
        return
        [
            Ev("demo-sara", "تولد سارا", "Sara’s birthday", 9, 28, 1371),
            Ev("demo-baba", "سالگرد پدربزرگ", "Baba Bozorg’s memorial", 11, 3, 1380),
            Ev("demo-maman", "تولد مامان", "Maman’s birthday", 12, 5, 1338),
        ];
    }

    public static void Seed(IAppStore store, AppLang lang)
    {
        var list = Events(lang).Select(e => new Dictionary<string, object?>
        {
            ["id"] = e.Id, ["title"] = e.Title, ["cal"] = "persian", ["m"] = (int)e.Month, ["d"] = (int)e.Day,
            ["y"] = e.Year, ["alarm"] = (int)e.Alarm, ["note"] = e.Note,
        });
        store.Set(AppModel.Keys.Events, JsonSerializer.Serialize(list));
    }
}
