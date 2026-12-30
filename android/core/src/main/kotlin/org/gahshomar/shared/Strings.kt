package org.gahshomar.shared

import org.gahshomar.core.Lang

// The words of the apps. To add a language: add it to Lang in the core, then give it an object
// here that overrides what it translates; anything it leaves out falls back to English.
// Dates, month, weekday, calendar and occasion names, ages and day counts come from the core,
// so every platform words them alike.
open class Strings {
    open val app = "Gahshomar"
    open val today = "Today"
    open val calendarTab = "Calendar"
    open val pinnedTab = "Pinned"
    open val pin = "Pin"
    open val unpin = "Unpin"
    open val pins = "Pinned dates"
    open val clearAll = "Clear all"
    open val events = "Events"
    open val fromPrevious = "From previous"
    open val remove = "Remove"
    open val onePin = "Pin another date to see the days between them."
    open val noPins = "No pinned dates yet. Select a day and press “Pin” to compare dates and count the days between them."
    open val moveUp = "Move up"
    open val moveDown = "Move down"
    open fun earlier(s: String) = "$s earlier"
    open val language = "Language"
    open val weekStart = "Week starts on"
    open val weekDays = listOf("Saturday", "Sunday", "Monday")
    open val monthNames = "Persian month names"
    open val namesIranian = "Farvardin…"
    open val namesAfghan = "Hamal… (Afghan)"
    open val show = "Show"
    open val occasions = "Cultural occasions"
    open val newEvent = "Yearly event"
    open val addToCalendar = "Add to my calendar…"
    open val sample = "This is an example event: open it to see how events work, or press “Yearly event” to add your own."
    open val removeSample = "Remove the example"
    open val nothingComingUp = "Nothing coming up."
    open val comingUp = "Coming up"
    open val onThisDay = "On this day"
    open val thisDay = "This day"
    open val tomorrow = "Tomorrow"
    open fun inDays(n: String) = "in $n"
    open fun moreEvents(n: String) = "$n more"
    open val next = "Next"
    open val then = "Then"
    open val occasion = "Occasion"
    open val month = "Month"
    open val year = "Year"
    open val previousMonth = "Previous month"
    open val nextMonth = "Next month"
    open val previousYear = "Previous year"
    open val nextYear = "Next year"
    open val settings = "Settings"
    open val more = "More options"
    open val back = "Back"
    open val close = "Close"
    open val open = "Open"
    open val appName = "Gahshomar"
    /** The full name, in About and the stores; labels under icons stay [appName]. */
    open val fullName = "Gahshomar Persian Calendar"
    open val months = "Months"
    // event editor
    open val editorNew = "New yearly event"
    open val editorEdit = "Edit yearly event"
    open val title = "Title"
    open val titleHint = "e.g. Sara’s birthday"
    open val needTitle = "Give the event a title."
    open val repeatsOn = "Repeats every year on"
    open val day = "Day"
    open val yearHint = "Year is optional: add it to see ages and counts."
    open val badYear = "That year does not look right."
    open val badEvent = "This event could not be saved."
    open val reminder = "Reminder in your calendar app"
    open fun alarm(a: Int) = when (a) { -1 -> "None"; 0 -> "On the day, 9:00"; 1 -> "1 day before"; 3 -> "3 days before"; else -> "1 week before" }
    open val note = "Note"
    open val delete = "Delete"
    open val cancel = "Cancel"
    open val save = "Save"
    open val saved = "Saved"
    open val deleted = "Deleted"
    open val clampNote = "In years without 30 Esfand, it falls on 29 Esfand."
    // export
    open val exportTitle = "Add to my calendar"
    open val exportIntro = "Your calendar app cannot repeat an event on a Persian date, so Gahshomar writes each year’s date as its own all-day event. Reminders come from your calendar app."
    open val yearsAhead = "Years ahead"
    open fun yearsN(n: String) = "$n years"
    open val includeReminders = "Include reminders"
    open fun exportSummary(e: String, n: String, end: String) = "$e events, $n dates, until $end."
    open val pickOne = "Pick at least one event."
    open val addDates = "Add to calendar"
    open val whichCalendar = "Which calendar?"
    open val whichCalendarNote = "Adding again later replaces what Gahshomar added before, also when you pick another calendar. Your other events stay as they are."
    open val add = "Add"
    open fun datesAdded(n: String, calendar: String) = "Dates added to $calendar: $n"
    open fun datesCurrent(calendar: String) = "$calendar already has these dates."
    open val noCalendar = "There is no calendar on this device to add to. Open your calendar app, sign in, and try again."
    open val calendarNotAllowed = "Gahshomar may not use your calendar yet. Allow it in the device’s settings."
    open val openSettings = "Open settings"
    open val addFailed = "Could not add the events. Please try again."
    open val asFile = "Or as a file"
    open val asFileNote = "For a computer, or a calendar app that opens .ics files. Google Calendar’s phone app cannot."
    open val share = "Share…"
    open val saveIcs = "Save .ics file"
    open val saveFailed = "Could not save the file."
    open val exportSteps = listOf(
        "Google Calendar:" to "on a computer, Settings, Import & export, Import.",
        "Samsung Calendar:" to "open the file, then Save.",
        "Outlook:" to "on the web, Add calendar, Upload from file.",
    )
    // backups
    open val yourEvents = "Your events"
    open val backupSave = "Save a backup"
    open val backupRestore = "Restore…"
    open val backupNote = "Events are saved on this device. Save a backup to move them to another device."
    open fun backupAdded(n: String) = "$n events added"
    open val backupBad = "That file is not a Gahshomar backup."
    // help and tour
    open val help = "Help"
    open val tourAgain = "Show the tour again"
    open val tourNext = "Next"
    open val tourBack = "Back"
    open val tourDone = "Done"
    open val tourSkip = "Skip the tour"
    open fun tourCount(i: String, n: String) = "$i of $n"
    open val tour: Map<TourStep, Pair<String, String>> = mapOf(
        TourStep.Calendar to ("Persian or Gregorian" to "Show the month in the Persian or the Gregorian calendar."),
        TourStep.Today to ("Today" to "Go back to today, wherever you are in the calendar."),
        TourStep.Month to ("Other months" to "Pick a month and a year here, use the arrows, or swipe the month sideways."),
        TourStep.Grid to ("Pick a day" to "Tap any day to select it."),
        TourStep.Day to ("The selected day" to "The day you picked, with its weekday, in the calendar you are viewing."),
        TourStep.Other to ("The other calendar" to "The same day in the other calendar. Tap it to switch the month to that calendar."),
        TourStep.Events to ("What’s coming" to "This day’s events, then what comes next: your yearly events and cultural occasions, counted in days. Tap one of your events to change it."),
        TourStep.New to ("New yearly event" to "Add a birthday, anniversary or memorial. It repeats every year on the same Persian date, even when the Gregorian date moves."),
        TourStep.Export to ("Into your own calendar" to "Add your events to a calendar on this device, such as Google or Samsung, with reminders. There is no account, and nothing is sent to us."),
        TourStep.Pin to ("Pin" to "Pin the selected day to keep it in the table of pinned dates."),
        TourStep.Pins to ("Pinned dates" to "Your pinned dates side by side in both calendars, with the days from each one to the one before it. Drag rows to change the order."),
        TourStep.Settings to ("Settings" to "Language, first day of the week, Afghan month names, cultural occasions, backups, and this tour again."),
    )
    // glance surfaces
    open val widgetToday = "Today"
    open val widgetComingUp = "Coming up"
    open val widgetMonth = "Month"
    open val convert = "Convert"
    open fun daysShort(n: String) = "${n}d"
    open val openApp = "Open Gahshomar"
}

object En : Strings()

object Fa : Strings() {
    override val app = "گاه‌شمار"
    override val today = "امروز"
    override val calendarTab = "تقویم"
    override val pinnedTab = "سنجاق‌شده"
    override val pin = "سنجاق"
    override val unpin = "برداشتن سنجاق"
    override val pins = "تاریخ‌های سنجاق‌شده"
    override val clearAll = "پاک کردن همه"
    override val events = "رویدادها"
    override val fromPrevious = "از ردیف قبل"
    override val remove = "برداشتن"
    override val onePin = "تاریخ دیگری سنجاق کنید تا فاصلهٔ روزها را ببینید."
    override val noPins = "هنوز تاریخی سنجاق نشده. روزی را برگزینید و «سنجاق» را بزنید تا تاریخ‌ها را کنار هم ببینید و روزهای میانشان را بشمارید."
    override val moveUp = "بالا بردن"
    override val moveDown = "پایین بردن"
    override fun earlier(s: String) = "$s پیش‌تر"
    override val language = "زبان"
    override val weekStart = "آغاز هفته"
    override val weekDays = listOf("شنبه", "یکشنبه", "دوشنبه")
    override val monthNames = "نام ماه‌های شمسی"
    override val namesIranian = "فروردین…"
    override val namesAfghan = "حمل… (افغانستان)"
    override val show = "نمایش"
    override val occasions = "مناسبت‌های فرهنگی"
    override val newEvent = "رویداد سالانه"
    override val addToCalendar = "افزودن به تقویم خودم…"
    override val sample = "این یک رویداد نمونه است: بازش کنید تا ببینید رویدادها چگونه کار می‌کنند، یا با «رویداد سالانه» رویداد خودتان را بیفزایید."
    override val removeSample = "برداشتن نمونه"
    override val nothingComingUp = "چیزی در پیش نیست."
    override val comingUp = "پیش رو"
    override val onThisDay = "در این روز"
    override val thisDay = "همین روز"
    override val tomorrow = "فردا"
    override fun inDays(n: String) = "$n دیگر"
    override fun moreEvents(n: String) = "$n رویداد دیگر"
    override val next = "بعدی"
    override val then = "سپس"
    override val occasion = "مناسبت"
    override val month = "ماه"
    override val year = "سال"
    override val previousMonth = "ماه قبل"
    override val nextMonth = "ماه بعد"
    override val previousYear = "سال قبل"
    override val nextYear = "سال بعد"
    override val settings = "تنظیمات"
    override val more = "گزینه‌های بیشتر"
    override val back = "بازگشت"
    override val close = "بستن"
    override val open = "باز کردن"
    override val appName = "گاه‌شمار"
    override val fullName = "گاه‌شمار، تقویم شمسی"
    override val months = "ماه‌ها"
    override val editorNew = "رویداد سالانهٔ تازه"
    override val editorEdit = "ویرایش رویداد سالانه"
    override val title = "عنوان"
    override val titleHint = "مثلاً تولد سارا"
    override val needTitle = "برای رویداد عنوانی بنویسید."
    override val repeatsOn = "تکرار هر سال در"
    override val day = "روز"
    override val yearHint = "سال اختیاری است: با آن سن و شمار سال‌ها را می‌بینید."
    override val badYear = "این سال درست به نظر نمی‌رسد."
    override val badEvent = "این رویداد ذخیره نشد."
    override val reminder = "یادآوری در برنامهٔ تقویم شما"
    override fun alarm(a: Int) = when (a) { -1 -> "هیچ"; 0 -> "همان روز، ساعت ۹"; 1 -> "یک روز پیش"; 3 -> "سه روز پیش"; else -> "یک هفته پیش" }
    override val note = "یادداشت"
    override val delete = "حذف"
    override val cancel = "انصراف"
    override val save = "ذخیره"
    override val saved = "ذخیره شد"
    override val deleted = "حذف شد"
    override val clampNote = "در سال‌هایی که ۳۰ اسفند ندارند، در ۲۹ اسفند می‌افتد."
    override val exportTitle = "افزودن به تقویم خودم"
    override val exportIntro = "برنامهٔ تقویم شما نمی‌تواند رویدادی را به تاریخ شمسی تکرار کند، پس گاه‌شمار تاریخ هر سال را جداگانه به‌صورت رویداد تمام‌روز می‌نویسد. یادآوری‌ها را برنامهٔ تقویم شما نشان می‌دهد."
    override val yearsAhead = "چند سال آینده"
    override fun yearsN(n: String) = "$n سال"
    override val includeReminders = "با یادآوری‌ها"
    override fun exportSummary(e: String, n: String, end: String) = "$e رویداد، $n تاریخ، تا $end."
    override val pickOne = "دست‌کم یک رویداد برگزینید."
    override val addDates = "افزودن به تقویم"
    override val whichCalendar = "به کدام تقویم؟"
    override val whichCalendarNote = "اگر بعداً دوباره بیفزایید، حتی به تقویمی دیگر، آنچه گاه‌شمار پیش‌تر افزوده جایگزین می‌شود. رویدادهای دیگرتان دست نمی‌خورند."
    override val add = "افزودن"
    override fun datesAdded(n: String, calendar: String) = "تاریخ‌های افزوده‌شده به \u2068$calendar\u2069: $n"
    override fun datesCurrent(calendar: String) = "این تاریخ‌ها از پیش در \u2068$calendar\u2069 هستند."
    override val noCalendar = "روی این دستگاه تقویمی برای افزودن نیست. برنامهٔ تقویم را باز کنید، وارد حسابتان شوید و دوباره امتحان کنید."
    override val calendarNotAllowed = "گاه‌شمار هنوز اجازهٔ دسترسی به تقویم را ندارد. در تنظیمات دستگاه اجازه دهید."
    override val openSettings = "باز کردن تنظیمات"
    override val addFailed = "رویدادها افزوده نشدند. دوباره امتحان کنید."
    override val asFile = "یا به‌صورت فایل"
    override val asFileNote = "برای رایانه، یا برنامهٔ تقویمی که فایل ‎.ics باز می‌کند. برنامهٔ گوشیِ تقویم گوگل نمی‌تواند."
    override val share = "هم‌رسانی…"
    override val saveIcs = "ذخیرهٔ فایل ‎.ics"
    override val saveFailed = "فایل ذخیره نشد."
    override val exportSteps = listOf(
        "تقویم گوگل:" to "در رایانه، تنظیمات، درون‌بُرد و برون‌بُرد، درون‌بُرد.",
        "تقویم سامسونگ:" to "فایل را باز کنید و ذخیره را بزنید.",
        "اوتلوک:" to "در وب، Add calendar، Upload from file.",
    )
    override val yourEvents = "رویدادهای شما"
    override val backupSave = "ذخیرهٔ پشتیبان"
    override val backupRestore = "بازگردانی…"
    override val backupNote = "رویدادها روی همین دستگاه ذخیره می‌شوند. برای بردن به دستگاه دیگر، پشتیبان بگیرید."
    override fun backupAdded(n: String) = "$n رویداد افزوده شد"
    override val backupBad = "این فایل پشتیبان گاه‌شمار نیست."
    override val help = "راهنما"
    override val tourAgain = "دیدن دوبارهٔ راهنما"
    override val tourNext = "بعدی"
    override val tourBack = "قبلی"
    override val tourDone = "تمام"
    override val tourSkip = "رد کردن راهنما"
    override fun tourCount(i: String, n: String) = "$i از $n"
    override val tour: Map<TourStep, Pair<String, String>> = mapOf(
        TourStep.Calendar to ("شمسی یا میلادی" to "ماه را به تقویم شمسی یا میلادی ببینید."),
        TourStep.Today to ("امروز" to "از هر جای تقویم به امروز برگردید."),
        TourStep.Month to ("ماه‌های دیگر" to "ماه و سال را از اینجا برگزینید، با پیکان‌ها بروید، یا ماه را به پهلو بکشید."),
        TourStep.Grid to ("برگزیدن روز" to "هر روزی را بزنید تا برگزیده شود."),
        TourStep.Day to ("روز برگزیده" to "روزی که برگزیده‌اید، با نام روز هفته، در تقویمی که می‌بینید."),
        TourStep.Other to ("تقویم دیگر" to "همین روز در تقویم دیگر. آن را بزنید تا ماه به همان تقویم نشان داده شود."),
        TourStep.Events to ("آنچه در پیش است" to "رویدادهای همین روز و سپس آنچه در پیش است: رویدادهای سالانهٔ شما و مناسبت‌ها، با شمار روزها تا هر کدام. برای ویرایش، رویداد خودتان را بزنید."),
        TourStep.New to ("رویداد سالانهٔ تازه" to "تولد، سالگرد ازدواج یا سالگرد درگذشت را بیفزایید. هر سال در همان روز شمسی تکرار می‌شود، حتی وقتی روز میلادی جابه‌جا می‌شود."),
        TourStep.Export to ("به تقویم خودتان" to "رویدادهایتان را با یادآوری به یکی از تقویم‌های همین دستگاه، مانند گوگل یا سامسونگ، بیفزایید. حسابی در کار نیست و چیزی برای ما فرستاده نمی‌شود."),
        TourStep.Pin to ("سنجاق" to "روز برگزیده را سنجاق کنید تا در جدول تاریخ‌های سنجاق‌شده بماند."),
        TourStep.Pins to ("تاریخ‌های سنجاق‌شده" to "تاریخ‌های سنجاق‌شده کنار هم در هر دو تقویم، با شمار روزها از هر کدام تا تاریخ پیش از آن. برای جابه‌جایی، ردیف‌ها را بکشید."),
        TourStep.Settings to ("تنظیمات" to "زبان، آغاز هفته، نام ماه‌های افغانستان، مناسبت‌ها، پشتیبان‌گیری و دیدن دوبارهٔ همین راهنما."),
    )
    override val widgetToday = "امروز"
    override val widgetComingUp = "پیش رو"
    override val widgetMonth = "ماه"
    override val convert = "تبدیل"
    override fun daysShort(n: String) = "$n روز"
    override val openApp = "باز کردن گاه‌شمار"
}

fun strings(lang: Lang): Strings = when (lang) {
    Lang.FA -> Fa
    Lang.EN -> En
}

/** The guided tour: one control or idea per step; each step spotlights exactly what it names. */
enum class TourStep { Calendar, Today, Month, Grid, Day, Other, Events, New, Export, Pin, Pins, Settings }
