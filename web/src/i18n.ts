// UI strings. To add a language: add it to LANGS and give it a block in S with the same keys as 'en'.
// Missing keys fall back to English. Dates, month, weekday, calendar and occasion names, event kinds,
// ages and day counts come from the core (gahshomar-core), so every platform words them alike.
// `main` is the calendar the language shows first; `week` the default first day of the week (0 = Sunday).
import type { TourStep } from './tourSpec';

export type Lang = 'fa' | 'en';
export const LANGS: { code: Lang; name: string; dir: 'rtl' | 'ltr'; week: number; main: 'persian' | 'gregorian' }[] = [
  { code: 'fa', name: 'فارسی', dir: 'rtl', week: 6, main: 'persian' },
  { code: 'en', name: 'English', dir: 'ltr', week: 1, main: 'gregorian' },
];

// The language a first visit opens in: the first of the browser's preferred languages that the app
// has (Persian for fa and prs/Dari, Afghan month names for Dari and fa-AF), else English.
// After that, the language the user picks in Settings is kept.
export function detectLang(tags: readonly string[]): { lang: Lang; afghan: boolean } {
  for (const tag of tags) {
    // base language, then the region (skipping a script subtag such as fa-Arab-AF)
    const [base, ...rest] = tag.toLowerCase().split(/[-_]/);
    const region = rest.find((x) => /^([a-z]{2}|\d{3})$/.test(x));
    if (base === 'prs') return { lang: 'fa', afghan: true };
    if (base === 'fa' || base === 'per') return { lang: 'fa', afghan: region === 'af' };
    if (LANGS.some((l) => l.code === base)) return { lang: base as Lang, afghan: false };
  }
  return { lang: 'en', afghan: false };
}
const fa = (n: number | string) => Number(n).toLocaleString('fa', { useGrouping: false });
const en_fa = {
  en: { app: 'Gahshomar', full: 'Gahshomar Persian Calendar', today: 'Today', tabCal: 'Calendar', tabPin: 'Pinned', pinHint: 'To reorder, drag the grip or press and hold a row.', resize: 'Width of the side column', resizeMonth: 'Width of the month column', pin: 'Pin', unpin: 'Unpin', pins: 'Pinned Dates', clear: 'Clear All', coming: 'Coming up', inN: (s: string) => 'in ' + s, one: 'Pin another date to see the days between them.', tapPin: 'Tap a day above to pin it, and tap it again to unpin it.', grab: 'Show the whole month', wdCol: 'Weekday', evCol: 'Events', gap: 'From previous', remove: 'Remove', none: 'No pinned dates yet. Select a day and press “Pin” to compare dates and count the days between them.',
    lang: 'Language', week: 'Week starts on', wk: ['Saturday', 'Sunday', 'Monday'], names: 'Persian month names', nIr: 'Farvardin…', nAf: 'Hamal… (Afghan)', show: 'Show', occasions: 'Cultural occasions',
    newEv: 'New Yearly Event', exp: 'Add to My Calendar…', more: 'Settings', add: 'New yearly event',
    sample: 'This is an example event: open it to see how events work, or press “New Yearly Event” to add your own.', rmSample: 'Remove the example', noUp: 'Nothing coming up.',
    days: (n: number): string => n === 1 ? 'day' : 'days', earlier: (s: string) => s + ' earlier', reorder: 'Drag rows to reorder. Alt+Up or Alt+Down moves the focused row.', todayW: 'Today', thisDay: 'This day', tomorrow: 'Tomorrow', next: 'Next', then: 'Then',
    occn: 'Occasion',
    prevMonth: 'Previous month', nextMonth: 'Next month', month: 'Month', day: 'Day', yEarlier: 'Earlier years', yLater: 'Later years', yType: 'Type a year',
    edNew: 'New yearly event', edEdit: 'Edit yearly event', title: 'Title', titleP: 'e.g. Sara’s birthday', needTitle: 'Give the event a title.', dateL: 'Repeats every year on', yearP: 'Year', yearH: 'Year is optional: add it to see ages and counts.', badYear: 'That year does not look right.', badEvent: 'This event could not be saved.',
    remind: 'Reminder in your calendar app', rem: { '-1': 'None', 0: 'On the day, 9:00', 1: '1 day before', 3: '3 days before', 7: '1 week before' }, noteL: 'Note', del: 'Delete', cancel: 'Cancel', saveB: 'Save', saved: 'Saved', deleted: 'Deleted', clamp: 'In years without 30 Esfand, it falls on 29 Esfand.',
    xH: 'Add to Google, Apple or Outlook', xIntro: 'Your calendar app cannot repeat an event on a Persian date, so Gahshomar writes each year’s date as its own all-day event. Reminders come from your calendar app.', xEv: 'Events', xYears: 'Years ahead', xAl: 'Include reminders', xYearsN: (n: number) => n + ' years',
    xSum: (e: string, n: string, end: string) => e + ' events, ' + n + ' dates, until ' + end + '.', xNone: 'Pick at least one event.', xSave: 'Download .ics file', xClose: 'Close', xSaved: 'Saved', xFail: 'Could not save the file.',
    xSteps: ['<b>Google Calendar:</b> Settings, Import & export, Import.', '<b>Apple Calendar:</b> File, Import.', '<b>Outlook:</b> Add calendar, Upload from file.', 'Tip: import into a new calendar called Gahshomar, so a later export can replace it cleanly.'],
    bk: 'Your events', bkSave: 'Download backup', bkLoad: 'Restore…', bkNote: 'Events stay in this browser only. Download a backup to move them to another device.', bkDone: (n: number) => n + ' events added', bkBad: 'That file is not a Gahshomar backup.',
    help: 'Help', tourAgain: 'Show the tour again', tourNext: 'Next', tourPrev: 'Back', tourDone: 'Done', tourSkip: 'Skip the tour',
    tour: {
      calendar: ['Persian or Gregorian', 'Show the month in the Persian or the Gregorian calendar.'],
      today: ['Today', 'Go back to today, wherever you are in the calendar.'],
      month: ['Month and year', 'Tap the month or the year to jump to any month and year.'],
      arrows: ['Next and previous month', 'Use the arrows, or swipe the month sideways.'],
      grid: ['Pick a day', 'Tap any day to select it.'],
      day: ['The selected day', 'The day you picked, in the calendar you are viewing.'],
      other: ['The other calendar', 'The same day in the other calendar. Tap it to switch the month to that calendar.'],
      events: ['What’s coming', 'This day’s events, then what comes next: your yearly events and cultural occasions, counted in days. Tap one of your events to change it.'],
      new: ['New yearly event', 'Add a birthday, anniversary or memorial. It repeats every year on the same Persian date, even when the Gregorian date moves.'],
      export: ['Into your own calendar', 'Download your events for Google, Apple or Outlook calendar, with reminders. There is no account: everything stays in this browser.'],
      pin: ['Pin', 'Pin the selected day to keep it in the table of pinned dates. In the Pinned view, tap days in the month to pin them.'],
      pins: ['Pinned Dates', 'Your pinned dates side by side in both calendars, with the days from each one to the one before it. Drag rows to change the order.'],
      settings: ['Settings', 'Language, first day of the week, Afghan month names, cultural occasions, backups, and this tour again.'],
    } as Record<TourStep, [string, string]>,
  },
  fa: { app: 'گاه‌شمار', full: 'گاه‌شمار، تقویم شمسی', today: 'امروز', tabCal: 'تقویم', tabPin: 'سنجاق‌شده', pinHint: 'برای جابه‌جایی، دستگیره را بکشید یا ردیفی را لمس کنید و نگه دارید.', resize: 'پهنای ستون کناری', resizeMonth: 'پهنای ستون ماه', pin: 'سنجاق', unpin: 'برداشتن سنجاق', pins: 'تاریخ‌های سنجاق‌شده', clear: 'پاک کردن همه', coming: 'پیش رو', inN: (s: string) => s + ' دیگر', one: 'تاریخ دیگری سنجاق کنید تا فاصلهٔ روزها را ببینید.', tapPin: 'روزی را در بالا بزنید تا سنجاق شود؛ دوباره بزنید تا سنجاقش برداشته شود.', grab: 'نمایش همهٔ ماه', wdCol: 'روز هفته', evCol: 'رویدادها', gap: 'از ردیف قبل', remove: 'برداشتن', none: 'هنوز تاریخی سنجاق نشده. روزی را برگزینید و «سنجاق» را بزنید تا تاریخ‌ها را کنار هم ببینید و روزهای میانشان را بشمارید.',
    lang: 'زبان', week: 'آغاز هفته', wk: ['شنبه', 'یکشنبه', 'دوشنبه'], names: 'نام ماه‌های شمسی', nIr: 'فروردین…', nAf: 'حمل… (افغانستان)', show: 'نمایش', occasions: 'مناسبت‌های فرهنگی',
    newEv: 'رویداد سالانهٔ تازه', exp: 'افزودن به تقویم خودم…', more: 'تنظیمات', add: 'رویداد سالانهٔ تازه',
    sample: 'این یک رویداد نمونه است: بازش کنید تا ببینید رویدادها چگونه کار می‌کنند، یا با «رویداد سالانهٔ تازه» رویداد خودتان را بیفزایید.', rmSample: 'برداشتن نمونه', noUp: 'چیزی در پیش نیست.',
    days: () => 'روز', earlier: (s: string) => s + ' پیش‌تر', reorder: 'برای جابه‌جایی، ردیف‌ها را بکشید. Alt+بالا یا Alt+پایین ردیف برگزیده را جابه‌جا می‌کند.', todayW: 'امروز', thisDay: 'همین روز', tomorrow: 'فردا', next: 'بعدی', then: 'سپس',
    occn: 'مناسبت',
    prevMonth: 'ماه قبل', nextMonth: 'ماه بعد', month: 'ماه', day: 'روز', yEarlier: 'سال‌های پیش‌تر', yLater: 'سال‌های بعدتر', yType: 'سال را بنویسید',
    edNew: 'رویداد سالانهٔ تازه', edEdit: 'ویرایش رویداد سالانه', title: 'عنوان', titleP: 'مثلاً تولد سارا', needTitle: 'برای رویداد عنوانی بنویسید.', dateL: 'تکرار هر سال در', yearP: 'سال', yearH: 'سال اختیاری است: با آن سن و شمار سال‌ها را می‌بینید.', badYear: 'این سال درست به نظر نمی‌رسد.', badEvent: 'این رویداد ذخیره نشد.',
    remind: 'یادآوری در برنامهٔ تقویم شما', rem: { '-1': 'هیچ', 0: 'همان روز، ساعت ۹', 1: 'یک روز پیش', 3: 'سه روز پیش', 7: 'یک هفته پیش' }, noteL: 'یادداشت', del: 'حذف', cancel: 'انصراف', saveB: 'ذخیره', saved: 'ذخیره شد', deleted: 'حذف شد', clamp: 'در سال‌هایی که ۳۰ اسفند ندارند، در ۲۹ اسفند می‌افتد.',
    xH: 'افزودن به تقویم گوگل، اپل یا اوتلوک', xIntro: 'برنامهٔ تقویم شما نمی‌تواند رویدادی را به تاریخ شمسی تکرار کند، پس گاه‌شمار تاریخ هر سال را جداگانه به‌صورت رویداد تمام‌روز می‌نویسد. یادآوری‌ها را برنامهٔ تقویم شما نشان می‌دهد.', xEv: 'رویدادها', xYears: 'چند سال آینده', xAl: 'با یادآوری‌ها', xYearsN: (n: number) => fa(n) + ' سال',
    xSum: (e: string, n: string, end: string) => e + ' رویداد، ' + n + ' تاریخ، تا ' + end + '.', xNone: 'دست‌کم یک رویداد برگزینید.', xSave: 'دریافت فایل ‎.ics', xClose: 'بستن', xSaved: 'ذخیره شد', xFail: 'فایل ذخیره نشد.',
    xSteps: ['<b>تقویم گوگل:</b> تنظیمات، درون‌بُرد و برون‌بُرد، درون‌بُرد.', '<b>تقویم اپل:</b> File، Import.', '<b>اوتلوک:</b> Add calendar، Upload from file.', 'نکته: در تقویم تازه‌ای به نام گاه‌شمار درون‌بُرد کنید تا خروجی بعدی را بی‌دردسر جایگزینش کنید.'],
    bk: 'رویدادهای شما', bkSave: 'دریافت پشتیبان', bkLoad: 'بازگردانی…', bkNote: 'رویدادها فقط در همین مرورگر می‌مانند. برای بردن به دستگاه دیگر، پشتیبان بگیرید.', bkDone: (n: number) => fa(n) + ' رویداد افزوده شد', bkBad: 'این فایل پشتیبان گاه‌شمار نیست.',
    help: 'راهنما', tourAgain: 'دیدن دوبارهٔ راهنما', tourNext: 'بعدی', tourPrev: 'قبلی', tourDone: 'تمام', tourSkip: 'رد کردن راهنما',
    tour: {
      calendar: ['شمسی یا میلادی', 'ماه را به تقویم شمسی یا میلادی ببینید.'],
      today: ['امروز', 'از هر جای تقویم به امروز برگردید.'],
      month: ['ماه و سال', 'برای رفتن به هر ماه و سالی، ماه یا سال را بزنید.'],
      arrows: ['ماه بعد و قبل', 'با پیکان‌ها، یا با کشیدن ماه به پهلو.'],
      grid: ['برگزیدن روز', 'هر روزی را بزنید تا برگزیده شود.'],
      day: ['روز برگزیده', 'روزی که برگزیده‌اید، در تقویمی که می‌بینید.'],
      other: ['تقویم دیگر', 'همین روز در تقویم دیگر. آن را بزنید تا ماه به همان تقویم نشان داده شود.'],
      events: ['آنچه در پیش است', 'رویدادهای همین روز و سپس آنچه در پیش است: رویدادهای سالانهٔ شما و مناسبت‌ها، با شمار روزها تا هر کدام. برای ویرایش، رویداد خودتان را بزنید.'],
      new: ['رویداد سالانهٔ تازه', 'تولد، سالگرد ازدواج یا سالگرد درگذشت را بیفزایید. هر سال در همان روز شمسی تکرار می‌شود، حتی وقتی روز میلادی جابه‌جا می‌شود.'],
      export: ['به تقویم خودتان', 'رویدادهایتان را با یادآوری برای تقویم گوگل، اپل یا اوتلوک بگیرید. حسابی در کار نیست: همه چیز در همین مرورگر می‌ماند.'],
      pin: ['سنجاق', 'روز برگزیده را سنجاق کنید تا در جدول تاریخ‌های سنجاق‌شده بماند. در نمای سنجاق‌شده، روزهای ماه را بزنید تا سنجاق شوند.'],
      pins: ['تاریخ‌های سنجاق‌شده', 'تاریخ‌های سنجاق‌شده کنار هم در هر دو تقویم، با شمار روزها از هر کدام تا تاریخ پیش از آن. برای جابه‌جایی، ردیف‌ها را بکشید.'],
      settings: ['تنظیمات', 'زبان، آغاز هفته، نام ماه‌های افغانستان، مناسبت‌ها، پشتیبان‌گیری و دیدن دوبارهٔ همین راهنما.'],
    } as Record<TourStep, [string, string]>,
  }
};

export type Strings = typeof en_fa.en;
export const S: Record<string, Partial<Strings>> = en_fa;
export function strings(lang: string): Strings {
  const o = S[lang] || S.en;
  return new Proxy(o, { get: (t, k: string) => (k in t ? (t as Record<string, unknown>)[k] : (en_fa.en as Record<string, unknown>)[k]) }) as Strings;
}
