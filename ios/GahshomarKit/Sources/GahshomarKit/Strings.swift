import Foundation
import GahshomarCore

/// The app's own words, in each language it has. Dates, month, weekday, calendar and occasion
/// names, day and year counts come from the core (`Fmt`), so every platform words them alike.
/// To add a language: add a case to `AppLang` and a `Strings` value for it.
public enum AppLang: String, CaseIterable, Codable, Sendable {
    case fa, en

    public var core: Lang { self == .fa ? .fa : .en }
    public var isRTL: Bool { self == .fa }
    /// The language's own name, for the language picker.
    public var name: String { self == .fa ? "فارسی" : "English" }
    /// The calendar the language shows first.
    public var mainCalendar: CalendarKind { self == .fa ? .persian : .gregorian }
    /// The first day of the week people of this language expect (0 Sunday, 1 Monday, 6 Saturday).
    public var weekStart: Int { self == .fa ? 6 : 1 }
    public var strings: Strings { self == .fa ? .fa : .en }
    public var locale: Locale { Locale(identifier: self == .fa ? "fa_IR" : "en_US") }

    /// The language a first launch opens in: the first of the device's preferred languages that
    /// the app has (Persian for fa and prs/Dari; Afghan month names for Dari and fa-AF), else English.
    public static func detect(_ tags: [String]) -> (lang: AppLang, afghan: Bool) {
        for tag in tags {
            let parts = tag.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)
            guard let base = parts.first else { continue }
            // the region, skipping a script subtag such as fa-Arab-AF
            let region = parts.dropFirst().first { $0.count == 2 || ($0.count == 3 && $0.allSatisfy(\.isNumber)) }
            if base == "prs" { return (.fa, true) }
            if base == "fa" || base == "per" { return (.fa, region == "af") }
            if let l = AppLang(rawValue: base) { return (l, false) }
        }
        return (.en, false)
    }
}

public struct TourText: Sendable {
    public let title: String
    public let body: String
}

/// One step of the first-run tour: one control or idea per step, and each step points at exactly
/// the control its text names (same steps and words as the web app's tour, web/src/tourSpec.ts).
public enum TourStep: Int, CaseIterable, Sendable {
    case calendar, today, month, grid, day, other, events, new, export, pin, pins, settings
}

public struct Strings: Sendable {
    public let app: String
    /// The app's full name; `app` is the short one, for labels under icons.
    public let fullName: String
    public let persian: String, gregorian: String
    public let today: String, pin: String, unpin: String
    /// The iPhone's two tabs are `calendarTab` and `pinned`.
    public let calendarTab: String, more: String, tapToPin: String, showMonth: String
    public let pinned: String, pinnedTitle: String, done: String, clearAll: String
    public let fromPrevious: String, noPins: String, onePin: String, reorderHint: String
    public let weekdayColumn: String, comingUp: String
    public let todayW: String, thisDay: String, tomorrow: String
    public let inDays: @Sendable (String) -> String
    /// "3 more", the events that the 2 x 2 widget has no room for.
    public let moreEvents: @Sendable (String) -> String
    public let occasion: String, yearlyEvent: String, noUpcoming: String
    public let newEvent: String, editEvent: String, addToCalendar: String, settings: String
    public let sample: String, removeSample: String
    public let titleLabel: String, titlePlaceholder: String, needTitle: String
    public let repeatsOn: String, dayLabel: String, monthLabel: String, yearLabel: String, yearHint: String
    public let badYear: String, badEvent: String
    public let reminder: String, reminderFooter: String
    public let alarms: [Int8: String]
    public let note: String, delete: String, cancel: String, save: String, close: String
    public let next: String, then: String, clamp: String
    public let exportTitle: String, exportIntro: String, events: String, yearsAhead: String
    public let yearsN: @Sendable (String) -> String
    public let includeReminders: String
    public let exportSummary: @Sendable (_ events: String, _ dates: String, _ until: String) -> String
    public let pickOne: String, shareIcs: String, steps: String
    /// Adding the dates to a calendar on this device.
    public let toCalendar: String, chooseCalendar: String, newCalendar: String, googleNote: String
    public let added: String, addedNote: @Sendable (_ dates: String, _ calendar: String) -> String
    public let noAccess: String, noAccessNote: String, openSettings: String, notAdded: String
    /// The .ics file, for a computer.
    public let fileNote: String
    public let exportSteps: [(String, String)]
    public let language: String, weekStartsOn: String, weekdays: [Int: String]
    public let monthNames: String, namesIranian: String, namesAfghan: String
    public let show: String, occasions: String
    public let yourEvents: String, downloadBackup: String, restore: String, backupNote: String
    public let restored: @Sendable (String) -> String
    public let notBackup: String, help: String, tourAgain: String
    public let tourNext: String, tourDone: String, tourSkip: String
    public let tour: [TourStep: TourText]
    /// The iPhone's text for the export step: there it is in the ⋯ menu.
    public let tourExportInMenu: String
    public let tourSettingsInMenu: String
    public let saved: String, deleted: String
    public let previousMonth: String, nextMonth: String

    /// `inMenu`: on the iPhone's layout "Add to My Calendar" and Settings are in the ⋯ menu, and
    /// their steps say so.
    public func tour(_ s: TourStep, inMenu: Bool = false) -> TourText {
        switch s {
        case .export where inMenu: TourText(title: tour[s]!.title, body: tourExportInMenu)
        case .settings where inMenu: TourText(title: tour[s]!.title, body: tourSettingsInMenu)
        default: tour[s]!
        }
    }
}

extension Strings {
    public static let en = Strings(
        app: "Gahshomar", fullName: "Gahshomar Persian Calendar",
        persian: "Persian", gregorian: "Gregorian",
        today: "Today", pin: "Pin", unpin: "Unpin",
        calendarTab: "Calendar", more: "More", tapToPin: "Tap a day above to pin it, and tap it again to unpin it.", showMonth: "Show the whole month",
        pinned: "Pinned", pinnedTitle: "Pinned Dates", done: "Done", clearAll: "Clear All",
        fromPrevious: "From previous",
        noPins: "No pinned dates yet. Select a day and press “Pin” to compare dates and count the days between them.",
        onePin: "Pin another date to see the days between them.",
        reorderHint: "Drag ≡ to reorder.",
        weekdayColumn: "Weekday", comingUp: "Coming up",
        todayW: "Today", thisDay: "This day", tomorrow: "Tomorrow",
        inDays: { "in \($0)" },
        moreEvents: { "\($0) more" },
        occasion: "Occasion", yearlyEvent: "Yearly event", noUpcoming: "Nothing coming up.",
        newEvent: "New Yearly Event", editEvent: "Edit Yearly Event", addToCalendar: "Add to My Calendar", settings: "Settings",
        sample: "This is an example event: open it to see how events work, or press “+” to add your own.",
        removeSample: "Remove the example",
        titleLabel: "Title", titlePlaceholder: "e.g. Sara’s birthday", needTitle: "Give the event a title.",
        repeatsOn: "Repeats every year on", dayLabel: "Day", monthLabel: "Month", yearLabel: "Year",
        yearHint: "Year is optional: add it to see ages and counts.",
        badYear: "That year does not look right.", badEvent: "This event could not be saved.",
        reminder: "Reminder", reminderFooter: "The reminder comes from your calendar app, after you add your events to it.",
        alarms: [-1: "None", 0: "On the day, 9:00", 1: "1 day before", 3: "3 days before", 7: "1 week before"],
        note: "Note", delete: "Delete Event", cancel: "Cancel", save: "Save", close: "Close",
        next: "Next", then: "Then", clamp: "In years without 30 Esfand, it falls on 29 Esfand.",
        exportTitle: "Add to My Calendar",
        exportIntro: "Your calendar app cannot repeat an event on a Persian date, so Gahshomar writes each year’s date as its own all-day event. Reminders come from your calendar app.",
        events: "Events", yearsAhead: "Years ahead",
        yearsN: { "\($0) years" },
        includeReminders: "Include reminders",
        exportSummary: { "\($0) events, \($1) dates, until \($2)." },
        pickOne: "Pick at least one event.", shareIcs: "Share .ics File…", steps: "Steps",
        toCalendar: "Add to Calendar…", chooseCalendar: "Choose a Calendar", newCalendar: "New calendar",
        googleNote: "For Google Calendar, choose a calendar of your Google account. If it is not in the list, add the account in Settings, under the Calendar app’s accounts.",
        added: "Added to your calendar",
        addedNote: { "\($0) dates are in “\($1)”. If you change your events, add them again: the dates are updated, not doubled." },
        noAccess: "Gahshomar cannot use your calendars",
        noAccessNote: "Allow full access to Calendars in Settings. Gahshomar uses it to list your calendars and to update the dates it added.",
        openSettings: "Open Settings", notAdded: "The dates were not added",
        fileNote: "The .ics file is for a computer",
        exportSteps: [
            ("Apple Calendar:", "Open the file on a Mac and choose a calendar."),
            ("Google Calendar:", "Settings, Import & export, Import (on a computer)."),
            ("Outlook:", "Add calendar, Upload from file."),
            ("Tip:", "Import into a new calendar called Gahshomar, so a later export can replace it cleanly."),
        ],
        language: "Language", weekStartsOn: "Week starts on",
        weekdays: [6: "Saturday", 0: "Sunday", 1: "Monday"],
        monthNames: "Persian month names", namesIranian: "Farvardin…", namesAfghan: "Hamal… (Afghan)",
        show: "Show", occasions: "Cultural occasions",
        yourEvents: "Your events", downloadBackup: "Download backup", restore: "Restore…",
        backupNote: "Events are saved on this device; its own backup can include them. Download a backup to move them to another device.",
        restored: { "\($0) events added" },
        notBackup: "That file is not a Gahshomar backup.", help: "Help", tourAgain: "Show the tour again",
        tourNext: "Next", tourDone: "Done", tourSkip: "Skip the tour",
        tour: [
            .calendar: TourText(title: "Persian or Gregorian", body: "Show the month in the Persian or the Gregorian calendar."),
            .today: TourText(title: "Today", body: "Go back to today, wherever you are in the calendar."),
            .month: TourText(title: "Other months", body: "Use the arrows, or swipe the month sideways. Tap the month or the year to jump straight to it."),
            .grid: TourText(title: "Pick a day", body: "Tap any day to select it."),
            .day: TourText(title: "The selected day", body: "The day you picked."),
            .other: TourText(title: "The other calendar", body: "The same day in the other calendar. Tap it to switch the month to that calendar."),
            .events: TourText(title: "What’s coming", body: "This day’s events, then what comes next: your yearly events and cultural occasions, counted in days. Tap one of your events to change it."),
            .new: TourText(title: "New yearly event", body: "Add a birthday, anniversary or memorial. It repeats every year on the same Persian date, even when the Gregorian date moves."),
            .export: TourText(title: "Into your own calendar", body: "Add your events to Apple, Google or Outlook calendar, with reminders. There is no account: everything is saved on this device."),
            .pin: TourText(title: "Pin", body: "Pin the selected day to keep it in your pinned dates. Today is pinned already."),
            .pins: TourText(title: "Pinned dates", body: "Your pinned dates side by side in both calendars, with the days from each one to the one before it."),
            .settings: TourText(title: "Settings", body: "Language, first day of the week, Afghan month names, cultural occasions, backups, and this tour again."),
        ],
        tourExportInMenu: "Open this menu to add your events to Apple, Google or Outlook calendar, with reminders. There is no account: everything is saved on this device.",
        tourSettingsInMenu: "In this menu: language, first day of the week, Afghan month names, cultural occasions, backups, and this tour again.",
        saved: "Saved", deleted: "Deleted",
        previousMonth: "Previous month", nextMonth: "Next month"
    )

    public static let fa = Strings(
        app: "گاه‌شمار", fullName: "گاه‌شمار، تقویم شمسی",
        persian: "شمسی", gregorian: "میلادی",
        today: "امروز", pin: "سنجاق", unpin: "برداشتن سنجاق",
        calendarTab: "تقویم", more: "بیشتر", tapToPin: "روزی را در بالا بزنید تا سنجاق شود؛ دوباره بزنید تا سنجاقش برداشته شود.", showMonth: "نمایش همهٔ ماه",
        pinned: "سنجاق‌شده", pinnedTitle: "تاریخ‌های سنجاق‌شده", done: "تمام", clearAll: "پاک کردن همه",
        fromPrevious: "از ردیف قبل",
        noPins: "هنوز تاریخی سنجاق نشده. روزی را برگزینید و «سنجاق» را بزنید تا تاریخ‌ها را کنار هم ببینید و روزهای میانشان را بشمارید.",
        onePin: "تاریخ دیگری سنجاق کنید تا فاصلهٔ روزها را ببینید.",
        reorderHint: "برای جابه‌جایی، ≡ را بکشید.",
        weekdayColumn: "روز هفته", comingUp: "پیش رو",
        todayW: "امروز", thisDay: "همین روز", tomorrow: "فردا",
        inDays: { "\($0) دیگر" },
        moreEvents: { "\($0) رویداد دیگر" },
        occasion: "مناسبت", yearlyEvent: "رویداد سالانه", noUpcoming: "چیزی در پیش نیست.",
        newEvent: "رویداد سالانهٔ تازه", editEvent: "ویرایش رویداد سالانه", addToCalendar: "افزودن به تقویم خودم", settings: "تنظیمات",
        sample: "این یک رویداد نمونه است: بازش کنید تا ببینید رویدادها چگونه کار می‌کنند، یا با «+» رویداد خودتان را بیفزایید.",
        removeSample: "برداشتن نمونه",
        titleLabel: "عنوان", titlePlaceholder: "مثلاً تولد سارا", needTitle: "برای رویداد عنوانی بنویسید.",
        repeatsOn: "تکرار هر سال در", dayLabel: "روز", monthLabel: "ماه", yearLabel: "سال",
        yearHint: "سال اختیاری است: با آن سن و شمار سال‌ها را می‌بینید.",
        badYear: "این سال درست به نظر نمی‌رسد.", badEvent: "این رویداد ذخیره نشد.",
        reminder: "یادآوری", reminderFooter: "یادآوری را برنامهٔ تقویم شما نشان می‌دهد، پس از افزودن رویدادها به آن.",
        alarms: [-1: "هیچ", 0: "همان روز، ساعت ۹", 1: "یک روز پیش", 3: "سه روز پیش", 7: "یک هفته پیش"],
        note: "یادداشت", delete: "حذف رویداد", cancel: "انصراف", save: "ذخیره", close: "بستن",
        next: "بعدی", then: "سپس", clamp: "در سال‌هایی که ۳۰ اسفند ندارند، در ۲۹ اسفند می‌افتد.",
        exportTitle: "افزودن به تقویم خودم",
        exportIntro: "برنامهٔ تقویم شما نمی‌تواند رویدادی را به تاریخ شمسی تکرار کند، پس گاه‌شمار تاریخ هر سال را جداگانه به‌صورت رویداد تمام‌روز می‌نویسد. یادآوری‌ها را برنامهٔ تقویم شما نشان می‌دهد.",
        events: "رویدادها", yearsAhead: "چند سال آینده",
        yearsN: { "\($0) سال" },
        includeReminders: "با یادآوری‌ها",
        exportSummary: { "\($0) رویداد، \($1) تاریخ، تا \($2)." },
        pickOne: "دست‌کم یک رویداد برگزینید.", shareIcs: "اشتراک‌گذاری فایل ‎.ics", steps: "گام‌ها",
        toCalendar: "افزودن به تقویم…", chooseCalendar: "انتخاب تقویم", newCalendar: "تقویم تازه",
        googleNote: "برای تقویم گوگل، یکی از تقویم‌های حساب گوگل خود را برگزینید. اگر در فهرست نیست، حساب را در تنظیمات دستگاه، در بخش حساب‌های برنامهٔ تقویم بیفزایید.",
        added: "به تقویمتان افزوده شد",
        addedNote: { "\($0) تاریخ در «\($1)» است. اگر رویدادهایتان را تغییر دادید، دوباره بیفزایید: تاریخ‌ها به‌روز می‌شوند و تکراری نمی‌شوند." },
        noAccess: "گاه‌شمار به تقویم‌های شما دسترسی ندارد",
        noAccessNote: "در تنظیمات، دسترسی کامل به تقویم‌ها را روشن کنید. گاه‌شمار با آن تقویم‌هایتان را فهرست می‌کند و تاریخ‌هایی را که افزوده به‌روز می‌کند.",
        openSettings: "باز کردن تنظیمات", notAdded: "تاریخ‌ها افزوده نشد",
        fileNote: "فایل ‎.ics برای رایانه است",
        exportSteps: [
            ("تقویم اپل:", "فایل را در مک باز کنید و تقویمی برگزینید."),
            ("تقویم گوگل:", "تنظیمات، درون‌بُرد و برون‌بُرد، درون‌بُرد (در رایانه)."),
            ("اوتلوک:", "Add calendar، Upload from file."),
            ("نکته:", "در تقویم تازه‌ای به نام گاه‌شمار درون‌بُرد کنید تا خروجی بعدی را بی‌دردسر جایگزینش کنید."),
        ],
        language: "زبان", weekStartsOn: "آغاز هفته",
        weekdays: [6: "شنبه", 0: "یکشنبه", 1: "دوشنبه"],
        monthNames: "نام ماه‌های شمسی", namesIranian: "فروردین…", namesAfghan: "حمل… (افغانستان)",
        show: "نمایش", occasions: "مناسبت‌های فرهنگی",
        yourEvents: "رویدادهای شما", downloadBackup: "دریافت پشتیبان", restore: "بازگردانی…",
        backupNote: "رویدادها روی همین دستگاه ذخیره می‌شوند و شاید در پشتیبان خود دستگاه هم باشند. برای بردن به دستگاه دیگر، پشتیبان بگیرید.",
        restored: { "\($0) رویداد افزوده شد" },
        notBackup: "این فایل پشتیبان گاه‌شمار نیست.", help: "راهنما", tourAgain: "دیدن دوبارهٔ راهنما",
        tourNext: "بعدی", tourDone: "تمام", tourSkip: "رد کردن راهنما",
        tour: [
            .calendar: TourText(title: "شمسی یا میلادی", body: "ماه را به تقویم شمسی یا میلادی ببینید."),
            .today: TourText(title: "امروز", body: "از هر جای تقویم به امروز برگردید."),
            .month: TourText(title: "ماه‌های دیگر", body: "با پیکان‌ها، یا با کشیدن ماه به پهلو. برای رفتن یک‌راست به هر ماه یا سالی، نام ماه یا سال را بزنید."),
            .grid: TourText(title: "برگزیدن روز", body: "هر روزی را بزنید تا برگزیده شود."),
            .day: TourText(title: "روز برگزیده", body: "روزی که برگزیده‌اید."),
            .other: TourText(title: "تقویم دیگر", body: "همین روز در تقویم دیگر. آن را بزنید تا ماه به همان تقویم نشان داده شود."),
            .events: TourText(title: "آنچه در پیش است", body: "رویدادهای همین روز و سپس آنچه در پیش است: رویدادهای سالانهٔ شما و مناسبت‌ها، با شمار روزها تا هر کدام. برای ویرایش، رویداد خودتان را بزنید."),
            .new: TourText(title: "رویداد سالانهٔ تازه", body: "تولد، سالگرد ازدواج یا سالگرد درگذشت را بیفزایید. هر سال در همان روز شمسی تکرار می‌شود، حتی وقتی روز میلادی جابه‌جا می‌شود."),
            .export: TourText(title: "به تقویم خودتان", body: "رویدادهایتان را با یادآوری به تقویم اپل، گوگل یا اوتلوک بیفزایید. حسابی در کار نیست: همه چیز روی همین دستگاه ذخیره می‌شود."),
            .pin: TourText(title: "سنجاق", body: "روز برگزیده را سنجاق کنید تا در تاریخ‌های سنجاق‌شده بماند. امروز از پیش سنجاق شده است."),
            .pins: TourText(title: "تاریخ‌های سنجاق‌شده", body: "تاریخ‌های سنجاق‌شده کنار هم در هر دو تقویم، با شمار روزها از هر کدام تا تاریخ پیش از آن."),
            .settings: TourText(title: "تنظیمات", body: "زبان، آغاز هفته، نام ماه‌های افغانستان، مناسبت‌ها، پشتیبان‌گیری و دیدن دوبارهٔ همین راهنما."),
        ],
        tourExportInMenu: "این فهرست را باز کنید تا رویدادهایتان را با یادآوری به تقویم اپل، گوگل یا اوتلوک بیفزایید. حسابی در کار نیست: همه چیز روی همین دستگاه ذخیره می‌شود.",
        tourSettingsInMenu: "در این فهرست: زبان، آغاز هفته، نام ماه‌های افغانستان، مناسبت‌ها، پشتیبان‌گیری و دیدن دوبارهٔ همین راهنما.",
        saved: "ذخیره شد", deleted: "حذف شد",
        previousMonth: "ماه قبل", nextMonth: "ماه بعد"
    )
}
