//! The words of the KDE app and its applet, in English and Persian.
//!
//! The keys and wording follow the web app (web/src/i18n.ts), which is the spec, with the
//! desktop's verbs ("Save" for files instead of "Download"). Dates, month, weekday, calendar and
//! occasion names, ages and day counts come from the core, so every platform words them alike.
//! A key missing in Persian falls back to English.

use gahshomar_core::Lang;
use serde_json::{Map, Value};

/// `(key, English, Persian)`. `{}` marks where a value goes (see [`fill`]).
const TABLE: &[(&str, &str, &str)] = &[
    ("app", "Gahshomar Persian Calendar", "گاه‌شمار، تقویم شمسی"),
    ("today", "Today", "امروز"),
    ("pin", "Pin", "سنجاق"),
    ("unpin", "Unpin", "برداشتن سنجاق"),
    ("pins", "Pinned Dates", "تاریخ‌های سنجاق‌شده"),
    ("clear", "Clear All", "پاک کردن همه"),
    ("coming", "Coming up", "پیش رو"),
    ("selDay", "Selected day", "روز برگزیده"),
    ("wdCol", "Weekday", "روز هفته"),
    ("evCol", "Events", "رویدادها"),
    ("gap", "From previous", "از ردیف قبل"),
    ("remove", "Remove", "برداشتن"),
    ("none", "No pinned dates yet. Select a day and press “Pin” to compare dates and count the days between them.", "هنوز تاریخی سنجاق نشده. روزی را برگزینید و «سنجاق» را بزنید تا تاریخ‌ها را کنار هم ببینید و روزهای میانشان را بشمارید."),
    ("grip", "Move row", "جابه‌جا کردن ردیف"),
    ("gripSpace", "Press Space to start moving this row.", "برای جابه‌جا کردن این ردیف، کلید فاصله را بزنید."),
    ("gripKeys", "Move with the Up and Down arrow keys", "با کلیدهای بالا و پایین جابه‌جا کنید"),
    ("reorder", "Drag rows to reorder. Alt+Up or Alt+Down moves the focused row.", "برای جابه‌جایی، ردیف‌ها را بکشید. Alt+بالا یا Alt+پایین ردیف برگزیده را جابه‌جا می‌کند."),
    ("moveUp", "Move up", "بالا بردن"),
    ("moveDown", "Move down", "پایین بردن"),
    ("month", "Month", "ماه"),
    ("year", "Year", "سال"),
    ("prevMonth", "Previous month", "ماه قبل"),
    ("nextMonth", "Next month", "ماه بعد"),
    ("lang", "Language", "زبان"),
    ("week", "Week starts on", "آغاز هفته"),
    ("names", "Persian month names", "نام ماه‌های شمسی"),
    ("nIr", "Farvardin…", "فروردین…"),
    ("nAf", "Hamal… (Afghan)", "حمل… (افغانستان)"),
    ("show", "Show", "نمایش"),
    ("occasions", "Cultural occasions", "مناسبت‌های فرهنگی"),
    ("general", "General", "عمومی"),
    ("newEv", "New Yearly Event", "رویداد سالانهٔ تازه"),
    ("exp", "Add to My Calendar…", "افزودن به تقویم خودم…"),
    ("settings", "Settings", "تنظیمات"),
    ("configure", "Configure Gahshomar…", "پیکربندی گاه‌شمار…"),
    ("menu", "Main menu", "منوی اصلی"),
    ("sample", "This is an example event: open it to see how events work, or press “New Yearly Event” to add your own.", "این یک رویداد نمونه است: بازش کنید تا ببینید رویدادها چگونه کار می‌کنند، یا با «رویداد سالانهٔ تازه» رویداد خودتان را بیفزایید."),
    ("rmSample", "Remove the Example", "برداشتن نمونه"),
    ("noUp", "Nothing coming up.", "چیزی در پیش نیست."),
    ("earlier", "{} earlier", "{} پیش‌تر"),
    ("todayW", "Today", "امروز"),
    ("thisDay", "This day", "همین روز"),
    ("tomorrow", "Tomorrow", "فردا"),
    ("inN", "in {}", "{} دیگر"),
    ("next", "Next", "بعدی"),
    ("then", "Then", "سپس"),
    ("occn", "Occasion", "مناسبت"),
    ("edNew", "New Yearly Event", "رویداد سالانهٔ تازه"),
    ("edEdit", "Edit Yearly Event", "ویرایش رویداد سالانه"),
    ("title", "Title:", "عنوان:"),
    ("titleP", "e.g. Sara’s birthday", "مثلاً تولد سارا"),
    ("needTitle", "Give the event a title.", "برای رویداد عنوانی بنویسید."),
    ("dateL", "Repeats every year on:", "تکرار هر سال در:"),
    ("yearP", "Year", "سال"),
    ("yearH", "Year is optional: add it to see ages and counts.", "سال اختیاری است: با آن سن و شمار سال‌ها را می‌بینید."),
    ("badYear", "That year does not look right.", "این سال درست به نظر نمی‌رسد."),
    ("badEvent", "This event could not be saved.", "این رویداد ذخیره نشد."),
    ("remind", "Reminder in your calendar app:", "یادآوری در برنامهٔ تقویم شما:"),
    ("rem-1", "None", "هیچ"),
    ("rem0", "On the day, 9:00", "همان روز، ساعت ۹"),
    ("rem1", "1 day before", "یک روز پیش"),
    ("rem3", "3 days before", "سه روز پیش"),
    ("rem7", "1 week before", "یک هفته پیش"),
    ("noteL", "Note:", "یادداشت:"),
    ("del", "Delete", "حذف"),
    ("cancel", "Cancel", "انصراف"),
    ("saveB", "Save", "ذخیره"),
    ("saved", "Saved", "ذخیره شد"),
    ("deleted", "Deleted", "حذف شد"),
    ("clamp", "In years without 30 Esfand, it falls on 29 Esfand.", "در سال‌هایی که ۳۰ اسفند ندارند، در ۲۹ اسفند می‌افتد."),
    ("xH", "Add to Google, Apple or Outlook", "افزودن به تقویم گوگل، اپل یا اوتلوک"),
    ("xIntro", "Your calendar app cannot repeat an event on a Persian date, so Gahshomar writes each year’s date as its own all-day event. Reminders come from your calendar app.", "برنامهٔ تقویم شما نمی‌تواند رویدادی را به تاریخ شمسی تکرار کند، پس گاه‌شمار تاریخ هر سال را جداگانه به‌صورت رویداد تمام‌روز می‌نویسد. یادآوری‌ها را برنامهٔ تقویم شما نشان می‌دهد."),
    ("xEv", "Events", "رویدادها"),
    ("xYears", "Years ahead", "چند سال آینده"),
    ("xAl", "Include reminders", "با یادآوری‌ها"),
    ("xNone", "Pick at least one event.", "دست‌کم یک رویداد برگزینید."),
    ("xSave", "Save .ics File…", "ذخیرهٔ فایل ICS…"),
    ("xClose", "Close", "بستن"),
    ("xFail", "Could not save the file.", "فایل ذخیره نشد."),
    ("xStep1", "<b>Google Calendar:</b> Settings, Import & export, Import.", "<b>تقویم گوگل:</b> تنظیمات، درون‌بُرد و برون‌بُرد، درون‌بُرد."),
    ("xStep2", "<b>Apple Calendar:</b> File, Import.", "<b>تقویم اپل:</b> File، Import."),
    ("xStep3", "<b>Outlook:</b> Add calendar, Upload from file.", "<b>اوتلوک:</b> Add calendar، Upload from file."),
    ("xStep4", "Tip: import into a new calendar called Gahshomar, so a later export can replace it cleanly.", "نکته: در تقویم تازه‌ای به نام گاه‌شمار درون‌بُرد کنید تا خروجی بعدی را بی‌دردسر جایگزینش کنید."),
    ("icsFilter", "iCalendar (*.ics)", "iCalendar (*.ics)"),
    ("jsonFilter", "Gahshomar backup (*.json)", "پشتیبان گاه‌شمار (*.json)"),
    ("bk", "Your Events", "رویدادهای شما"),
    ("bkL", "Backup:", "پشتیبان:"),
    ("bkSave", "Save Backup…", "ذخیرهٔ پشتیبان…"),
    ("bkLoad", "Restore…", "بازگردانی…"),
    ("bkNote", "Events are kept on this computer only. Save a backup to move them to another device.", "رویدادها فقط روی همین رایانه می‌مانند. برای بردن به دستگاه دیگر، پشتیبان بگیرید."),
    ("bkBad", "That file is not a Gahshomar backup.", "این فایل پشتیبان گاه‌شمار نیست."),
    ("help", "Help:", "راهنما:"),
    ("about", "About", "درباره"),
    ("version", "Version {}", "نسخهٔ {}"),
    ("aboutB", "Persian and Gregorian dates, your yearly events and cultural occasions", "تاریخ‌های شمسی و میلادی، رویدادهای سالانهٔ شما و مناسبت‌های فرهنگی"),
    ("aboutCode", "Free software under the MIT licence", "نرم‌افزار آزاد با پروانهٔ MIT"),
    // what data/icons/LICENSE says
    ("aboutIcon", "The app icon is not under that licence: © 2026 Gahshomar, all rights reserved", "نماد برنامه زیر این پروانه نیست: © ۲۰۲۶ گاه‌شمار، همهٔ حقوق محفوظ است"),
    ("tourAgain", "Show the Tour Again", "دیدن دوبارهٔ راهنما"),
    ("tourNext", "Next", "بعدی"),
    ("tourPrev", "Back", "قبلی"),
    ("tourDone", "Done", "تمام"),
    ("tourSkip", "Skip the Tour", "رد کردن راهنما"),
    ("tourCount", "{} of {}", "{} از {}"),
    ("calendarT", "Persian or Gregorian", "شمسی یا میلادی"),
    ("calendarB", "Show the month in the Persian or the Gregorian calendar.", "ماه را به تقویم شمسی یا میلادی ببینید."),
    ("todayT", "Today", "امروز"),
    ("todayB", "Go back to today, wherever you are in the calendar.", "از هر جای تقویم به امروز برگردید."),
    ("monthT", "Month and year", "ماه و سال"),
    ("monthB", "Click the month or the year to jump to any month and year.", "برای رفتن به هر ماه و سالی، ماه یا سال را بزنید."),
    ("arrowsT", "Next and previous month", "ماه بعد و قبل"),
    ("arrowsB", "Use the arrows, Page Up and Page Down, or scroll over the month.", "با پیکان‌ها، کلیدهای Page Up و Page Down، یا با چرخاندن روی ماه."),
    ("gridT", "Pick a day", "برگزیدن روز"),
    ("gridB", "Click any day to select it.", "هر روزی را بزنید تا برگزیده شود."),
    ("dayT", "The selected day", "روز برگزیده"),
    ("dayB", "The day you picked, in the calendar you are viewing.", "روزی که برگزیده‌اید، در تقویمی که می‌بینید."),
    ("otherT", "The other calendar", "تقویم دیگر"),
    ("otherB", "The same day in the other calendar. Click it to switch the month to that calendar.", "همین روز در تقویم دیگر. آن را بزنید تا ماه به همان تقویم نشان داده شود."),
    ("eventsT", "What’s coming", "آنچه در پیش است"),
    ("eventsB", "This day’s events, then what comes next: your yearly events and cultural occasions, counted in days. Click one of your events to change it.", "رویدادهای همین روز و سپس آنچه در پیش است: رویدادهای سالانهٔ شما و مناسبت‌ها، با شمار روزها تا هر کدام. برای ویرایش، رویداد خودتان را بزنید."),
    ("newT", "New yearly event", "رویداد سالانهٔ تازه"),
    ("newB", "Add a birthday, anniversary or memorial. It repeats every year on the same Persian date, even when the Gregorian date moves.", "تولد، سالگرد ازدواج یا سالگرد درگذشت را بیفزایید. هر سال در همان روز شمسی تکرار می‌شود، حتی وقتی روز میلادی جابه‌جا می‌شود."),
    ("exportT", "Into your own calendar", "به تقویم خودتان"),
    ("exportB", "Save your events for Google, Apple or Outlook calendar, with reminders. There is no account: everything stays on this computer.", "رویدادهایتان را با یادآوری برای تقویم گوگل، اپل یا اوتلوک ذخیره کنید. حسابی در کار نیست: همه چیز روی همین رایانه می‌ماند."),
    ("pinT", "Pin", "سنجاق"),
    ("pinB", "Pin the selected day to keep it in the table of pinned dates.", "روز برگزیده را سنجاق کنید تا در جدول تاریخ‌های سنجاق‌شده بماند."),
    ("pinsT", "Pinned Dates", "تاریخ‌های سنجاق‌شده"),
    ("pinsB", "Your pinned dates side by side in both calendars, with the days from each one to the one before it. Drag rows to change the order.", "تاریخ‌های سنجاق‌شده کنار هم در هر دو تقویم، با شمار روزها از هر کدام تا تاریخ پیش از آن. برای جابه‌جایی، ردیف‌ها را بکشید."),
    ("settingsT", "Settings", "تنظیمات"),
    ("settingsB", "Language, first day of the week, Afghan month names, cultural occasions, backups, and this tour again.", "زبان، آغاز هفته، نام ماه‌های افغانستان، مناسبت‌ها، پشتیبان‌گیری و دیدن دوبارهٔ همین راهنما."),
    ("openApp", "Open Gahshomar", "باز کردن گاه‌شمار"),
    ("noService", "Gahshomar’s background service is not installed.", "سرویس پس‌زمینهٔ گاه‌شمار نصب نیست."),
];

/// The tour, one control or idea per step; each step spotlights exactly what its text names.
/// The ids match the `objectName` of the item the step points at (`tour-<id>`).
pub const TOUR: [&str; 13] = [
    "calendar", "today", "month", "arrows", "grid", "day", "other", "events", "new", "export", "pin", "pins",
    "settings",
];

/// One string in a language, English when the language has none.
pub fn t(lang: Lang, key: &str) -> String {
    let row = TABLE.iter().find(|r| r.0 == key);
    match (row, lang) {
        (Some(r), Lang::Fa) if !r.2.is_empty() => r.2.to_string(),
        (Some(r), _) => r.1.to_string(),
        (None, _) => key.to_string(),
    }
}

/// Puts the values in place of each `{}`, in order.
pub fn fill(pattern: &str, values: &[&str]) -> String {
    let mut out = String::new();
    let mut rest = pattern;
    for v in values {
        match rest.find("{}") {
            Some(i) => {
                out.push_str(&rest[..i]);
                out.push_str(v);
                rest = &rest[i + 2..];
            }
            None => break,
        }
    }
    out.push_str(rest);
    out
}

/// All strings of a language, for QML.
pub fn all(lang: Lang) -> Map<String, Value> {
    TABLE.iter().map(|r| (r.0.to_string(), Value::String(t(lang, r.0)))).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keys_unique_and_filled() {
        let mut keys: Vec<_> = TABLE.iter().map(|r| r.0).collect();
        keys.sort();
        let n = keys.len();
        keys.dedup();
        assert_eq!(n, keys.len(), "duplicate string key");
        for r in TABLE {
            assert!(!r.1.is_empty() && !r.2.is_empty(), "{} needs both languages", r.0);
            assert_eq!(r.1.matches("{}").count(), r.2.matches("{}").count(), "{}: placeholders differ", r.0);
        }
        for id in TOUR {
            assert!(TABLE.iter().any(|r| r.0 == format!("{id}T")) && TABLE.iter().any(|r| r.0 == format!("{id}B")));
        }
    }

    #[test]
    fn filling() {
        assert_eq!(fill("{} of {}", &["3", "13"]), "3 of 13");
        assert_eq!(t(Lang::Fa, "inN"), "{} دیگر");
        assert_eq!(t(Lang::En, "nope"), "nope");
    }
}
