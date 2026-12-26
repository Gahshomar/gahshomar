using Gahshomar.Core;

namespace Gahshomar.Kit;

/// <summary>The app's languages. To add one: a value here and a <see cref="Strings"/> for it.</summary>
public enum AppLang { Fa, En }

public static class AppLangs
{
    public static readonly AppLang[] All = [AppLang.Fa, AppLang.En];

    public static Lang Core(this AppLang l) => l == AppLang.Fa ? Lang.Fa : Lang.En;
    public static bool IsRtl(this AppLang l) => l == AppLang.Fa;
    public static string Code(this AppLang l) => l == AppLang.Fa ? "fa" : "en";
    public static AppLang Parse(string? s) => s == "fa" ? AppLang.Fa : AppLang.En;
    /// <summary>The language's own name, for the language picker.</summary>
    public static string Name(this AppLang l) => l == AppLang.Fa ? "فارسی" : "English";
    /// <summary>The calendar the language shows first.</summary>
    public static CalendarKind MainCalendar(this AppLang l) => l == AppLang.Fa ? CalendarKind.Persian : CalendarKind.Gregorian;
    /// <summary>First day of the week people of this language expect (0 Sunday, 1 Monday, 6 Saturday).</summary>
    public static int WeekStart(this AppLang l) => l == AppLang.Fa ? 6 : 1;
    public static Strings Strings(this AppLang l) => l == AppLang.Fa ? Kit.Strings.Fa : Kit.Strings.En;

    /// <summary>The language a first launch opens in: the first of the system's preferred languages
    /// that the app has (Persian for fa and prs/Dari; Afghan month names for Dari and fa-AF), else English.</summary>
    public static (AppLang Lang, bool Afghan) Detect(IEnumerable<string> tags)
    {
        foreach (var tag in tags)
        {
            var parts = tag.ToLowerInvariant().Split('-', '_');
            if (parts.Length == 0 || parts[0].Length == 0) continue;
            var b = parts[0];
            // the region, skipping a script subtag such as fa-Arab-AF
            var region = parts.Skip(1).FirstOrDefault(p => p.Length == 2 || (p.Length == 3 && p.All(char.IsDigit)));
            if (b == "prs") return (AppLang.Fa, true);
            if (b is "fa" or "per") return (AppLang.Fa, region == "af");
            if (b == "en") return (AppLang.En, false);
        }
        return (AppLang.En, false);
    }
}

public sealed record TourText(string Title, string Body);

/// <summary>One step of the first-run tour: one control or idea per step, and each step points at
/// exactly the control its text names (the same steps as the other apps, web/src/tourSpec.ts).</summary>
public enum TourStep { Calendar, Today, Month, Grid, Day, Other, Events, New, Export, Pin, Pins, Settings }

/// <summary>The app's own words. Dates, month, weekday, calendar and occasion names, day and year
/// counts come from the core (<see cref="Fmt"/>), so every platform words them alike.</summary>
public sealed class Strings
{
    public required string App, Calendar, Persian, Gregorian, Today, Pin, Unpin;
    public required string PinnedTitle, ClearAll, FromPrevious, NoPins, OnePin, WeekdayColumn, Events, ComingUp;
    public required string TodayW, ThisDay, Tomorrow;
    public required Func<string, string> InDays, More;
    public required string Occasion, NoUpcoming;
    public required string NewEvent, NewEventTitle, EditEvent, AddToCalendar, Settings;
    public required string Sample, RemoveSample;
    public required string TitleLabel, TitlePlaceholder, NeedTitle;
    public required string RepeatsOn, DayLabel, MonthLabel, YearLabel, YearHint;
    public required string BadYear, BadDay, BadEvent;
    public required string Reminder;
    public required Dictionary<sbyte, string> Alarms;
    public required string Note, Delete, Cancel, Save, Close;
    public required string Next, Then, Clamp;
    public required string ExportTitle, ExportIntro, YearsAhead;
    public required Func<string, string> YearsN;
    public required string IncludeReminders;
    public required Func<string, string, string, string> ExportSummary;
    public required string PickOne, SaveIcs, IcsFileType, Steps;
    public required (string Label, string Text)[] ExportSteps;
    public required string Language, WeekStartsOn;
    public required Dictionary<int, string> Weekdays;
    public required string MonthNames, NamesIranian, NamesAfghan;
    public required string Show, Occasions, StartWithWindows, StartWithWindowsNote, On, Off;
    public required string YourEvents, DownloadBackup, Restore, BackupNote, BackupFileType;
    public required Func<string, string> Restored;
    public required string NotBackup, Help, TourAgain;
    public required string TourNext, TourDone, TourSkip;
    public required Func<string, string, string> TourCount;
    public required Dictionary<TourStep, TourText> Tour;
    public required string PreviousMonth, NextMonth, MonthPicker, YearPicker, Divider;
    public required string OpenApp, Quit, PinnedJump, Tasks, Every;
    // the PowerToys Command Palette page
    public required string OpenIn, SearchHint, NothingFound, DateLabel, KindLabel, YearlyEvent;
    public required Func<string, string> DaysAgo;

    public static readonly Strings En = new()
    {
        App = "Gahshomar", Calendar = "Calendar",
        Persian = "Persian", Gregorian = "Gregorian",
        Today = "Today", Pin = "Pin", Unpin = "Unpin",
        PinnedTitle = "Pinned dates", ClearAll = "Clear all", FromPrevious = "From previous",
        OnePin = "Pin another date to see the days between them.",
        NoPins = "No pinned dates yet. Select a day and press “Pin” to compare dates and count the days between them.",
        WeekdayColumn = "Weekday", Events = "Events", ComingUp = "Coming up",
        TodayW = "Today", ThisDay = "This day", Tomorrow = "Tomorrow",
        InDays = s => $"in {s}", More = n => $"{n} more",
        Occasion = "Occasion", NoUpcoming = "Nothing coming up.",
        NewEvent = "New yearly event", NewEventTitle = "New yearly event", EditEvent = "Edit yearly event",
        AddToCalendar = "Add to my calendar…", Settings = "Settings",
        Sample = "This is an example event: open it to see how events work, or press “New yearly event” to add your own.",
        RemoveSample = "Remove the example",
        TitleLabel = "Title", TitlePlaceholder = "e.g. Sara’s birthday", NeedTitle = "Give the event a title.",
        RepeatsOn = "Repeats every year on", DayLabel = "Day", MonthLabel = "Month", YearLabel = "Year",
        YearHint = "Year is optional: add it to see ages and counts.",
        BadYear = "That year does not look right.", BadDay = "That month does not have this day.",
        BadEvent = "This event could not be saved.",
        Reminder = "Reminder in your calendar app",
        Alarms = new() { [-1] = "None", [0] = "On the day, 9:00", [1] = "1 day before", [3] = "3 days before", [7] = "1 week before" },
        Note = "Note", Delete = "Delete", Cancel = "Cancel", Save = "Save", Close = "Close",
        Next = "Next", Then = "Then", Clamp = "In years without 30 Esfand, it falls on 29 Esfand.",
        ExportTitle = "Add to Google, Apple or Outlook",
        ExportIntro = "Your calendar app cannot repeat an event on a Persian date, so Gahshomar writes each year’s date as its own all-day event. Reminders come from your calendar app.",
        YearsAhead = "Years ahead", YearsN = s => $"{s} years",
        IncludeReminders = "Include reminders",
        ExportSummary = (e, d, u) => $"{e} {(e == "1" ? "event" : "events")}, {d} {(d == "1" ? "date" : "dates")}, until {u}.",
        PickOne = "Pick at least one event.", SaveIcs = "Save .ics file…", IcsFileType = "iCalendar file", Steps = "Steps",
        ExportSteps =
        [
            ("Google Calendar:", "Settings, Import & export, Import."),
            ("Apple Calendar:", "File, Import."),
            ("Outlook:", "Add calendar, Upload from file."),
            ("Tip:", "import into a new calendar called Gahshomar, so a later export can replace it cleanly."),
        ],
        Language = "Language", WeekStartsOn = "Week starts on",
        Weekdays = new() { [6] = "Saturday", [0] = "Sunday", [1] = "Monday" },
        MonthNames = "Persian month names", NamesIranian = "Farvardin…", NamesAfghan = "Hamal… (Afghan)",
        Show = "Show", Occasions = "Cultural occasions",
        StartWithWindows = "Start with Windows",
        StartWithWindowsNote = "Keeps today’s Persian date in the notification area.",
        On = "On", Off = "Off",
        YourEvents = "Your events", DownloadBackup = "Download backup", Restore = "Restore…",
        BackupNote = "Events stay on this PC only. Download a backup to move them to another device.",
        BackupFileType = "Gahshomar backup",
        Restored = s => $"{s} events added",
        NotBackup = "That file is not a Gahshomar backup.", Help = "Help", TourAgain = "Show the tour again",
        TourNext = "Next", TourDone = "Done", TourSkip = "Skip the tour",
        TourCount = (i, n) => $"{i} of {n}",
        Tour = new()
        {
            [TourStep.Calendar] = new("Persian or Gregorian", "Show the month in the Persian or the Gregorian calendar."),
            [TourStep.Today] = new("Today", "Go back to today, wherever you are in the calendar."),
            [TourStep.Month] = new("Other months", "Use the arrows, or pick a month or a year to jump straight to it."),
            [TourStep.Grid] = new("Pick a day", "Click any day to select it."),
            [TourStep.Day] = new("The selected day", "The day you picked, with its weekday."),
            [TourStep.Other] = new("The other calendar", "The same day in the other calendar. Click it to switch the month to that calendar."),
            [TourStep.Events] = new("What’s coming", "This day’s events, then what comes next: your yearly events and cultural occasions, counted in days. Click one of your events to change it."),
            [TourStep.New] = new("New yearly event", "Add a birthday, anniversary or memorial. It repeats every year on the same Persian date, even when the Gregorian date moves."),
            [TourStep.Export] = new("Into your own calendar", "Add your events to Google, Apple or Outlook calendar, with reminders. There is no account: everything stays on this PC."),
            [TourStep.Pin] = new("Pin", "Pin the selected day to keep it in your pinned dates. Today is pinned already."),
            [TourStep.Pins] = new("Pinned dates", "Your pinned dates side by side in both calendars, with the days from each one to the one before it."),
            [TourStep.Settings] = new("Settings", "Language, first day of the week, Afghan month names, cultural occasions, backups, and this tour again."),
        },
        PreviousMonth = "Previous month", NextMonth = "Next month", MonthPicker = "Month", YearPicker = "Year", Divider = "Column width",
        OpenApp = "Open Gahshomar", Quit = "Quit", PinnedJump = "Pinned dates", Tasks = "Tasks", Every = "every year on",
        OpenIn = "Open in Gahshomar", SearchHint = "Search events, occasions or a date", NothingFound = "Nothing found",
        DateLabel = "Date", KindLabel = "Kind", YearlyEvent = "Yearly event", DaysAgo = s => $"{s} ago",
    };

    public static readonly Strings Fa = new()
    {
        App = "گاه‌شمار", Calendar = "تقویم",
        Persian = "شمسی", Gregorian = "میلادی",
        Today = "امروز", Pin = "سنجاق", Unpin = "برداشتن سنجاق",
        PinnedTitle = "تاریخ‌های سنجاق‌شده", ClearAll = "پاک کردن همه", FromPrevious = "از ردیف قبل",
        OnePin = "تاریخ دیگری سنجاق کنید تا فاصلهٔ روزها را ببینید.",
        NoPins = "هنوز تاریخی سنجاق نشده. روزی را برگزینید و «سنجاق» را بزنید تا تاریخ‌ها را کنار هم ببینید و روزهای میانشان را بشمارید.",
        WeekdayColumn = "روز هفته", Events = "رویدادها", ComingUp = "پیش رو",
        TodayW = "امروز", ThisDay = "همین روز", Tomorrow = "فردا",
        InDays = s => $"{s} دیگر", More = n => $"{n} رویداد دیگر",
        Occasion = "مناسبت", NoUpcoming = "چیزی در پیش نیست.",
        NewEvent = "رویداد سالانهٔ تازه", NewEventTitle = "رویداد سالانهٔ تازه", EditEvent = "ویرایش رویداد سالانه",
        AddToCalendar = "افزودن به تقویم خودم…", Settings = "تنظیمات",
        Sample = "این یک رویداد نمونه است: بازش کنید تا ببینید رویدادها چگونه کار می‌کنند، یا با «رویداد سالانهٔ تازه» رویداد خودتان را بیفزایید.",
        RemoveSample = "برداشتن نمونه",
        TitleLabel = "عنوان", TitlePlaceholder = "مثلاً تولد سارا", NeedTitle = "برای رویداد عنوانی بنویسید.",
        RepeatsOn = "تکرار هر سال در", DayLabel = "روز", MonthLabel = "ماه", YearLabel = "سال",
        YearHint = "سال اختیاری است: با آن سن و شمار سال‌ها را می‌بینید.",
        BadYear = "این سال درست به نظر نمی‌رسد.", BadDay = "این ماه چنین روزی ندارد.",
        BadEvent = "این رویداد ذخیره نشد.",
        Reminder = "یادآوری در برنامهٔ تقویم شما",
        Alarms = new() { [-1] = "هیچ", [0] = "همان روز، ساعت ۹", [1] = "یک روز پیش", [3] = "سه روز پیش", [7] = "یک هفته پیش" },
        Note = "یادداشت", Delete = "حذف", Cancel = "انصراف", Save = "ذخیره", Close = "بستن",
        Next = "بعدی", Then = "سپس", Clamp = "در سال‌هایی که ۳۰ اسفند ندارند، در ۲۹ اسفند می‌افتد.",
        ExportTitle = "افزودن به گوگل، اپل یا اوتلوک",
        ExportIntro = "برنامهٔ تقویم شما نمی‌تواند رویدادی را به تاریخ شمسی تکرار کند، پس گاه‌شمار تاریخ هر سال را جداگانه به‌صورت رویداد تمام‌روز می‌نویسد. یادآوری‌ها را برنامهٔ تقویم شما نشان می‌دهد.",
        YearsAhead = "چند سال آینده", YearsN = s => $"{s} سال",
        IncludeReminders = "با یادآوری‌ها",
        ExportSummary = (e, d, u) => $"{e} رویداد، {d} تاریخ، تا {u}.",
        PickOne = "دست‌کم یک رویداد برگزینید.", SaveIcs = "ذخیرهٔ فایل ics…", IcsFileType = "فایل تقویم", Steps = "گام‌ها",
        ExportSteps =
        [
            ("تقویم گوگل:", "تنظیمات، درون‌بُرد و برون‌بُرد، درون‌بُرد."),
            ("تقویم اپل:", "File، Import."),
            ("اوتلوک:", "Add calendar، Upload from file."),
            ("نکته:", "در تقویم تازه‌ای به نام گاه‌شمار درون‌بُرد کنید تا خروجی بعدی را بی‌دردسر جایگزینش کنید."),
        ],
        Language = "زبان", WeekStartsOn = "آغاز هفته",
        Weekdays = new() { [6] = "شنبه", [0] = "یکشنبه", [1] = "دوشنبه" },
        MonthNames = "نام ماه‌های شمسی", NamesIranian = "فروردین…", NamesAfghan = "حمل… (افغانستان)",
        Show = "نمایش", Occasions = "مناسبت‌های فرهنگی",
        StartWithWindows = "اجرا با آغاز ویندوز",
        StartWithWindowsNote = "تاریخ شمسی امروز را در ناحیهٔ اعلان‌ها نگه می‌دارد.",
        On = "روشن", Off = "خاموش",
        YourEvents = "رویدادهای شما", DownloadBackup = "دریافت پشتیبان", Restore = "بازگردانی…",
        BackupNote = "رویدادها فقط در همین رایانه می‌مانند. برای بردن به دستگاه دیگر، پشتیبان بگیرید.",
        BackupFileType = "پشتیبان گاه‌شمار",
        Restored = s => $"{s} رویداد افزوده شد",
        NotBackup = "این فایل پشتیبان گاه‌شمار نیست.", Help = "راهنما", TourAgain = "دیدن دوبارهٔ راهنما",
        TourNext = "بعدی", TourDone = "تمام", TourSkip = "رد کردن راهنما",
        TourCount = (i, n) => $"{i} از {n}",
        Tour = new()
        {
            [TourStep.Calendar] = new("شمسی یا میلادی", "ماه را به تقویم شمسی یا میلادی ببینید."),
            [TourStep.Today] = new("امروز", "از هر جای تقویم به امروز برگردید."),
            [TourStep.Month] = new("ماه‌های دیگر", "با پیکان‌ها، یا با برگزیدن ماه یا سال برای رفتن یک‌راست به آن."),
            [TourStep.Grid] = new("برگزیدن روز", "روی هر روزی کلیک کنید تا برگزیده شود."),
            [TourStep.Day] = new("روز برگزیده", "روزی که برگزیده‌اید، با نام روز هفته."),
            [TourStep.Other] = new("تقویم دیگر", "همین روز در تقویم دیگر. روی آن کلیک کنید تا ماه به همان تقویم نشان داده شود."),
            [TourStep.Events] = new("آنچه در پیش است", "رویدادهای همین روز و سپس آنچه در پیش است: رویدادهای سالانهٔ شما و مناسبت‌ها، با شمار روزها تا هر کدام. برای ویرایش، روی رویداد خودتان کلیک کنید."),
            [TourStep.New] = new("رویداد سالانهٔ تازه", "تولد، سالگرد ازدواج یا سالگرد درگذشت را بیفزایید. هر سال در همان روز شمسی تکرار می‌شود، حتی وقتی روز میلادی جابه‌جا می‌شود."),
            [TourStep.Export] = new("به تقویم خودتان", "رویدادهایتان را با یادآوری به تقویم گوگل، اپل یا اوتلوک بیفزایید. حسابی در کار نیست: همه چیز در همین رایانه می‌ماند."),
            [TourStep.Pin] = new("سنجاق", "روز برگزیده را سنجاق کنید تا در تاریخ‌های سنجاق‌شده بماند. امروز از پیش سنجاق شده است."),
            [TourStep.Pins] = new("تاریخ‌های سنجاق‌شده", "تاریخ‌های سنجاق‌شده کنار هم در هر دو تقویم، با شمار روزها از هر کدام تا تاریخ پیش از آن."),
            [TourStep.Settings] = new("تنظیمات", "زبان، آغاز هفته، نام ماه‌های افغانستان، مناسبت‌ها، پشتیبان‌گیری و دیدن دوبارهٔ همین راهنما."),
        },
        PreviousMonth = "ماه قبل", NextMonth = "ماه بعد", MonthPicker = "ماه", YearPicker = "سال", Divider = "پهنای ستون",
        OpenApp = "باز کردن گاه‌شمار", Quit = "خروج", PinnedJump = "تاریخ‌های سنجاق‌شده", Tasks = "کارها", Every = "هر سال در",
        OpenIn = "باز کردن در گاه‌شمار", SearchHint = "جست‌وجوی رویداد، مناسبت یا تاریخ", NothingFound = "چیزی پیدا نشد",
        DateLabel = "تاریخ", KindLabel = "نوع", YearlyEvent = "رویداد سالانه", DaysAgo = s => $"{s} پیش",
    };
}
