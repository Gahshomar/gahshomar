//! What each surface shows, as plain data. The same structs are the JSON the
//! D-Bus service returns (`org.gahshomar.Gahshomar.Service1`), so the GNOME
//! Shell extension and the Plasma applet show exactly what the app shows.

use gahshomar_core::format::{self, calendar_name, days_text, format_date, month_name, weekday_name, years_text};
use gahshomar_core::{
    CalendarKind, DateStyle, Day, EventBook, Filter, Item, ItemKind, Lang, Month, MonthGrid, MonthNames, Weekday, Ymd,
};
use serde::Serialize;

use crate::i18n::strings;
use crate::prefs::Prefs;
use crate::{EVENT_COLOR, OCCASION_COLOR};

/// The settings a view depends on.
#[derive(Clone, Copy, Debug)]
pub struct Ctx {
    pub lang: Lang,
    pub names: MonthNames,
    pub week_start: Weekday,
    pub filter_occasions: bool,
    pub panel_style: crate::panel::PanelStyle,
}

impl Ctx {
    pub fn new(p: &Prefs) -> Self {
        Ctx {
            lang: p.lang,
            names: p.month_names,
            week_start: p.week_start_day(),
            filter_occasions: p.occasions,
            panel_style: p.panel_style,
        }
    }
    pub fn with_lang(mut self, lang: Option<Lang>) -> Self {
        if let Some(l) = lang {
            self.lang = l;
        }
        self
    }
    pub fn filter(&self) -> Filter {
        Filter { occasions: self.filter_occasions }
    }
    /// "27 Azar 1405", "December 18, 2026".
    pub fn long(&self, d: Day, cal: CalendarKind) -> String {
        format_date(d, cal, DateStyle::Long, self.lang, self.names)
    }
    /// "27 Azar", "December 18".
    pub fn day_month(&self, d: Day, cal: CalendarKind) -> String {
        format_date(d, cal, DateStyle::DayMonth, self.lang, self.names)
    }
    pub fn weekday(&self, d: Day) -> &'static str {
        weekday_name(d.weekday(), self.lang, false)
    }
    pub fn weekday_short(&self, d: Day) -> &'static str {
        weekday_name(d.weekday(), self.lang, true)
    }
    pub fn num(&self, n: i64) -> String {
        format::number(n, self.lang)
    }
    pub fn month_title(&self, m: &Month) -> String {
        format_date(m.first_day, m.calendar, DateStyle::MonthYear, self.lang, self.names)
    }
    pub fn month_name(&self, cal: CalendarKind, m: u8) -> &'static str {
        month_name(cal, m, self.lang, self.names)
    }
    pub fn cal_name(&self, cal: CalendarKind) -> &'static str {
        calendar_name(cal, self.lang)
    }
    /// The title of an item: the user's event (sample events in English when the
    /// language is English) or the occasion's name.
    pub fn item_title(&self, it: &Item, book: &EventBook) -> String {
        match it.kind {
            ItemKind::Event => book.get(&it.id).map(|e| e.display_title(self.lang).to_string()).unwrap_or_default(),
            ItemKind::Occasion => {
                gahshomar_core::occasions::occasion_name(&it.id, self.lang).unwrap_or(&it.id).to_string()
            }
        }
    }
    /// How far away a day is: "Today", "Tomorrow", "in 3 days" (relative to today),
    /// or "This day", "in 3 days" (relative to another selected day).
    pub fn countdown(&self, n: i32, relative_to_today: bool) -> String {
        let t = strings(self.lang);
        match (n, relative_to_today) {
            (0, true) => t.today_w.into(),
            (0, false) => t.this_day.into(),
            (1, true) => t.tomorrow.into(),
            _ => t.in_n(&days_text(n as i64, self.lang)),
        }
    }
}

/// Narrow weekday letters for small grids (GNOME Shell, applets): Persian initials
/// (ش ی د س چ پ ج) and two English letters.
pub fn weekday_narrow(w: Weekday, lang: Lang) -> &'static str {
    const FA: [&str; 7] = ["ی", "د", "س", "چ", "پ", "ج", "ش"];
    const EN: [&str; 7] = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"];
    match lang {
        Lang::Fa => FA[w.index() as usize],
        Lang::En => EN[w.index() as usize],
    }
}

#[derive(Clone, Debug, Serialize, PartialEq, Eq)]
pub struct YmdJson {
    pub y: i32,
    pub m: u8,
    pub d: u8,
}
impl From<Ymd> for YmdJson {
    fn from(v: Ymd) -> Self {
        YmdJson { y: v.year, m: v.month, d: v.day }
    }
}

/// Today, for panels and the top bar.
#[derive(Clone, Debug, Serialize)]
pub struct TodayView {
    pub iso: String,
    pub persian: YmdJson,
    pub gregorian: YmdJson,
    /// The panel label: the Persian date only, in the chosen panel style
    /// ("27 Azar", "۲۷ آذر").
    pub text: String,
    /// Its parts for a panel that puts the month over the day: "Azar", "27".
    pub month: &'static str,
    pub day: String,
    pub weekday: String,
    /// "Friday 27 Azar 1405" / "جمعه ۲۷ آذر ۱۴۰۵".
    pub long: String,
    /// The Gregorian date ("December 18, 2026").
    pub other: String,
}

pub fn today_view(ctx: &Ctx, today: Day) -> TodayView {
    let date = ctx.long(today, CalendarKind::Persian);
    let weekday = ctx.weekday(today).to_string();
    TodayView {
        iso: today.to_iso(),
        persian: today.persian().into(),
        gregorian: today.gregorian().into(),
        long: format!("{weekday} {date}"),
        text: crate::panel::panel_text(ctx, today, ctx.panel_style),
        month: ctx.month_name(CalendarKind::Persian, today.persian().month),
        day: ctx.num(today.persian().day as i64),
        weekday,
        other: ctx.long(today, CalendarKind::Gregorian),
    }
}

/// The words around the data, for the panel applets.
#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LabelsView {
    pub lang: Lang,
    /// Right to left.
    pub rtl: bool,
    pub app: &'static str,
    pub today: &'static str,
    pub persian: &'static str,
    pub gregorian: &'static str,
    pub month: &'static str,
    pub year: &'static str,
    pub previous_month: &'static str,
    pub next_month: &'static str,
    pub coming_up: &'static str,
    pub nothing_coming_up: &'static str,
    pub open_app: &'static str,
    /// With "…": it asks for the event's name and date.
    pub new_event: String,
    pub settings: &'static str,
    /// Between a date and a countdown (" · ", "، ").
    pub separator: &'static str,
}

pub fn labels_view(ctx: &Ctx) -> LabelsView {
    let t = strings(ctx.lang);
    LabelsView {
        lang: ctx.lang,
        rtl: ctx.lang == Lang::Fa,
        app: t.app,
        today: t.today,
        persian: ctx.cal_name(CalendarKind::Persian),
        gregorian: ctx.cal_name(CalendarKind::Gregorian),
        month: t.month,
        year: t.year,
        previous_month: t.prev_month,
        next_month: t.next_month,
        coming_up: t.coming,
        nothing_coming_up: t.no_up,
        open_app: t.open_app,
        new_event: format!("{}…", t.new_ev),
        settings: t.settings,
        separator: t.sep(),
    }
}

/// The settings a top bar or panel follows, as `prefs.json` names them. The GNOME Shell
/// extension asks for these: it cannot read the file of an app that is a Flatpak.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SettingsView {
    pub lang: Lang,
    pub calendar: CalendarKind,
    pub week_start: Weekday,
    pub month_names: MonthNames,
    pub occasions: bool,
    pub panel_style: crate::panel::PanelStyle,
}

pub fn settings_view(p: &Prefs) -> SettingsView {
    SettingsView {
        lang: p.lang,
        calendar: p.cal,
        week_start: p.week_start,
        month_names: p.month_names,
        occasions: p.occasions,
        panel_style: p.panel_style,
    }
}

/// One cell of a month.
#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CellView {
    pub iso: String,
    /// The day number, in the language's digits.
    pub label: String,
    pub in_month: bool,
    pub today: bool,
    /// How many of the user's events fall on it.
    pub events: u32,
    /// How many cultural occasions fall on it (0 when they are hidden).
    pub occasions: u32,
    /// The same day in the other calendar ("28 Azar").
    pub other: String,
}

/// A month laid out in weeks.
#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MonthView {
    pub calendar: CalendarKind,
    pub year: i32,
    pub month: u8,
    /// "Azar 1405".
    pub title: String,
    /// The month's name alone ("Azar").
    pub month_name: String,
    /// The year alone, in the language's digits.
    pub year_label: String,
    /// The twelve month names of this calendar, for a 3x4 month picker.
    pub months: Vec<String>,
    /// Column headings (short names) and their narrow forms.
    pub weekdays: Vec<String>,
    pub weekdays_narrow: Vec<String>,
    pub days: Vec<CellView>,
}

pub fn month_view(ctx: &Ctx, book: &EventBook, month: Month, today: Day) -> MonthView {
    // Every month the core makes has a grid of days inside its range. A `Month` put together
    // by hand at the edge of the range has none: it is shown without days, never with made-up ones.
    let grid = MonthGrid::new(month, ctx.week_start, today, None).unwrap_or_else(|_| MonthGrid {
        month,
        weekdays: (0..7).map(|i| Weekday::from_index(ctx.week_start.index() + i)).collect(),
        days: Vec::new(),
    });
    let items = match (grid.days.first(), grid.days.last()) {
        (Some(from), Some(to)) => book.items_between(from.date, to.date, &ctx.filter()),
        _ => Vec::new(),
    };
    let other = month.calendar.other();
    MonthView {
        calendar: month.calendar,
        year: month.year,
        month: month.month,
        title: ctx.month_title(&month),
        month_name: ctx.month_name(month.calendar, month.month).into(),
        year_label: ctx.num(month.year as i64),
        months: (1..=12).map(|m| ctx.month_name(month.calendar, m).to_string()).collect(),
        weekdays: grid.weekdays.iter().map(|w| weekday_name(*w, ctx.lang, true).to_string()).collect(),
        weekdays_narrow: grid.weekdays.iter().map(|w| weekday_narrow(*w, ctx.lang).to_string()).collect(),
        days: grid
            .days
            .iter()
            .map(|g| {
                let count = |k: ItemKind| items.iter().filter(|i| i.date == g.date && i.kind == k).count() as u32;
                CellView {
                    iso: g.date.to_iso(),
                    label: ctx.num(g.day_of_month as i64),
                    in_month: g.in_month,
                    today: g.is_today,
                    events: count(ItemKind::Event),
                    occasions: count(ItemKind::Occasion),
                    other: ctx.day_month(g.date, other),
                }
            })
            .collect(),
    }
}

/// A day's or a coming item, ready to show.
#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ItemView {
    pub iso: String,
    pub kind: ItemKind,
    /// The event id or the occasion key.
    pub id: String,
    pub title: String,
    pub color: &'static str,
    /// "27 Azar" in the calendar being viewed.
    pub date: String,
    /// "34 years" for an event with a start year; "" otherwise.
    pub years_text: String,
    /// Days from the reference day (today, or the selected day).
    pub in_days: i32,
    /// "Today", "Tomorrow", "in 3 days".
    pub in_text: String,
    /// The second line in the app's list: "3 Bahman · Sat 23 January · 25 years".
    pub sub: String,
}

fn item_view(
    ctx: &Ctx,
    book: &EventBook,
    it: &Item,
    from: Day,
    cal: CalendarKind,
    relative_to_today: bool,
) -> ItemView {
    let n = from.days_until(it.date);
    let years = match (it.kind, it.ordinal) {
        (ItemKind::Event, Some(o)) => years_text(o, ctx.lang),
        _ => String::new(),
    };
    let t = strings(ctx.lang);
    let mut parts = Vec::new();
    if n != 0 {
        parts.push(format!(
            "{}{}{} {}",
            ctx.day_month(it.date, cal),
            t.sep(),
            ctx.weekday_short(it.date),
            ctx.day_month(it.date, cal.other())
        ));
    }
    match it.kind {
        ItemKind::Event if !years.is_empty() => parts.push(years.clone()),
        ItemKind::Occasion => parts.push(t.occn.into()),
        _ => {}
    }
    ItemView {
        iso: it.date.to_iso(),
        kind: it.kind,
        id: it.id.clone(),
        title: ctx.item_title(it, book),
        color: match it.kind {
            ItemKind::Event => EVENT_COLOR,
            ItemKind::Occasion => OCCASION_COLOR,
        },
        date: ctx.day_month(it.date, cal),
        years_text: years,
        in_days: n,
        in_text: ctx.countdown(n, relative_to_today),
        sub: parts.join(t.sep()),
    }
}

/// What comes from `from` within `days` days, each event or occasion once
/// (a 365-day window can hold the same date a year later), in date order.
pub fn coming_up(ctx: &Ctx, book: &EventBook, from: Day, days: u32, cal: CalendarKind, today: Day) -> Vec<ItemView> {
    let mut seen = std::collections::HashSet::new();
    book.upcoming(from, days, &ctx.filter())
        .iter()
        .filter(|it| seen.insert((it.kind, it.id.clone())))
        .map(|it| item_view(ctx, book, it, from, cal, from == today))
        .collect()
}

/// A selected day.
#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DayView {
    pub iso: String,
    pub persian: YmdJson,
    pub gregorian: YmdJson,
    pub weekday: String,
    /// The date in the calendar being viewed.
    pub long: String,
    /// The other calendar's name and the date in it.
    pub other_calendar: String,
    pub other: String,
    /// This day's items only.
    pub items: Vec<ItemView>,
}

pub fn day_view(ctx: &Ctx, book: &EventBook, day: Day, cal: CalendarKind, today: Day) -> DayView {
    DayView {
        iso: day.to_iso(),
        persian: day.persian().into(),
        gregorian: day.gregorian().into(),
        weekday: ctx.weekday(day).into(),
        long: ctx.long(day, cal),
        other_calendar: ctx.cal_name(cal.other()).into(),
        other: ctx.long(day, cal.other()),
        items: book
            .items_on(day, &ctx.filter())
            .iter()
            .map(|it| item_view(ctx, book, it, day, cal, day == today))
            .collect(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(s: &str) -> Day {
        Day::parse_iso(s).unwrap()
    }

    fn ctx(lang: Lang) -> Ctx {
        Ctx::new(&Prefs::for_lang(lang, false))
    }

    /// The same names and values as `prefs.json`, so that one reader serves both.
    #[test]
    fn settings_as_the_file_names_them() {
        let mut p = Prefs::for_lang(Lang::Fa, true);
        p.occasions = false;
        p.panel_style = crate::panel::PanelStyle::Weekday;
        let sent: serde_json::Value = serde_json::to_value(settings_view(&p)).unwrap();
        let file: serde_json::Value = serde_json::from_str(&p.to_json()).unwrap();
        let keys = ["lang", "calendar", "weekStart", "monthNames", "occasions", "panelStyle"];
        assert_eq!(sent.as_object().unwrap().len(), keys.len());
        for k in keys {
            assert_eq!(sent[k], file[k], "{k}");
        }
        assert_eq!(sent["lang"], "fa");
        assert_eq!(sent["monthNames"], "afghan");
        assert_eq!(sent["panelStyle"], "weekday");
        assert_eq!(sent["occasions"], false);
    }

    #[test]
    fn today_texts() {
        let t = today_view(&ctx(Lang::En), d("2026-12-18"));
        assert_eq!(t.text, "27 Azar");
        assert_eq!(t.long, "Friday 27 Azar 1405");
        assert_eq!(t.other, "December 18, 2026");
        let f = today_view(&ctx(Lang::Fa), d("2026-12-18"));
        assert_eq!(f.text, "۲۷ آذر");
        assert_eq!(f.long, "جمعه ۲۷ آذر ۱۴۰۵");
    }

    #[test]
    fn month_and_coming() {
        let today = d("2026-12-18");
        let c = ctx(Lang::Fa);
        let book = EventBook::with_welcome(today);
        let m = Month::containing(CalendarKind::Persian, today).unwrap();
        let v = month_view(&c, &book, m, today);
        assert_eq!(v.title, "آذر ۱۴۰۵");
        assert_eq!(v.weekdays_narrow[0], "ش");
        assert_eq!(v.days.len() % 7, 0);
        let t = v.days.iter().find(|x| x.today).unwrap();
        assert_eq!(t.label, "۲۷");
        assert_eq!(t.events, 1);
        let yalda = v.days.iter().find(|x| x.iso == "2026-12-21").unwrap();
        assert_eq!(yalda.occasions, 1);
        let up = coming_up(&c, &book, today, 365, CalendarKind::Persian, today);
        assert_eq!(up[0].in_text, "امروز");
        assert_eq!(up[1].title, "شب یلدا");
        assert_eq!(up[1].in_text, "۳ روز دیگر");
        // Each item once, though 365 days can reach the sample again next year.
        assert_eq!(up.iter().filter(|i| i.id == "welcome").count(), 1);
        let e = ctx(Lang::En);
        let day = day_view(&e, &book, d("2026-12-21"), CalendarKind::Gregorian, today);
        assert_eq!(day.long, "December 21, 2026");
        assert_eq!(day.other, "30 Azar 1405");
        assert_eq!(day.items[0].in_text, "This day");
        let tomorrow = coming_up(&e, &book, d("2026-12-20"), 3, CalendarKind::Gregorian, d("2026-12-19"));
        assert_eq!(tomorrow[0].in_text, "in 1 day");
    }
}
