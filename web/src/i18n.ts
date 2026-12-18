// UI strings. To add a language: add it to LANGS and give it a block in S with the same keys as 'en'.
// Missing keys fall back to English. Dates, month, weekday, calendar and occasion names, event kinds,
// ages and day counts come from the core (gahshomar-core), so every platform words them alike.
// `main` is the calendar the language shows first; `week` the default first day of the week (0 = Sunday).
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
  en: { app: 'Gahshomar', today: 'Today', pin: 'Pin', unpin: 'Unpin', pins: 'Pinned dates', clear: 'Clear all', wdCol: 'Weekday', evCol: 'Events', gap: 'From previous', remove: 'Remove', none: 'No pinned dates yet. Select a day and press “Pin” to compare dates and count the days between them.',
    lang: 'Language', week: 'Week starts on', wk: ['Saturday', 'Monday', 'Sunday'], names: 'Persian month names', nIr: 'Farvardin…', nAf: 'Hamal… (Afghan)', show: 'Show', occasions: 'Cultural occasions',
    newEv: '+ New yearly event', exp: 'Add to my calendar…',
    sample: 'This is an example event: open it to see how events work, or press “New yearly event” to add your own.', rmSample: 'Remove the example', noUp: 'Nothing coming up.',
    days: (n: number): string => n === 1 ? 'day' : 'days', earlier: (s: string) => s + ' earlier', reorder: 'Drag rows to reorder. Alt+Up or Alt+Down moves the focused row.', todayW: 'Today', thisDay: 'This day', tomorrow: 'Tomorrow', next: 'Next', then: 'Then',
    occn: 'Occasion',
    edNew: 'New yearly event', edEdit: 'Edit yearly event', title: 'Title', titleP: 'e.g. Sara’s birthday', needTitle: 'Give the event a title.', dateL: 'Repeats every year on', yearP: 'Year', yearH: 'Year is optional: add it to see ages and counts.', badYear: 'That year does not look right.', badEvent: 'This event could not be saved.',
    remind: 'Reminder in your calendar app', rem: { '-1': 'None', 0: 'On the day, 9:00', 1: '1 day before', 3: '3 days before', 7: '1 week before' }, noteL: 'Note', del: 'Delete', cancel: 'Cancel', saveB: 'Save', saved: 'Saved', deleted: 'Deleted', clamp: 'In years without 30 Esfand, it falls on 29 Esfand.',
    xH: 'Add to Google, Apple or Outlook', xIntro: 'Your calendar app cannot repeat an event on a Persian date, so Gahshomar writes each year’s date as its own all-day event. Reminders come from your calendar app.', xEv: 'Events', xYears: 'Years ahead', xAl: 'Include reminders', xYearsN: (n: number) => n + ' years',
    xSum: (e: string, n: string, end: string) => e + ' events, ' + n + ' dates, until ' + end + '.', xNone: 'Pick at least one event.', xSave: 'Download .ics file', xClose: 'Close', xSaved: 'Saved', xFail: 'Could not save the file.',
    xSteps: ['<b>Google Calendar:</b> Settings, Import & export, Import.', '<b>Apple Calendar:</b> File, Import.', '<b>Outlook:</b> Add calendar, Upload from file.', 'Tip: import into a new calendar called Gahshomar, so a later export can replace it cleanly.'],
    bk: 'Your events', bkSave: 'Download backup', bkLoad: 'Restore…', bkNote: 'Events stay in this browser only. Download a backup to move them to another device.', bkDone: (n: number) => n + ' events added', bkBad: 'That file is not a Gahshomar backup.',
    help: 'Help', tourAgain: 'Show the tour again', tourNext: 'Next', tourPrev: 'Back', tourDone: 'Done', tourSkip: 'Skip the tour',
    tour: [
      ['Two calendars', 'Show the month in Persian or Gregorian. “Today” brings you back to today.'],
      ['Pick any day', 'Tap a day to see it in both calendars, with what happens on it and after it.'],
      ['Your year at a glance', 'This day’s events, then what comes next: your yearly events and cultural occasions, counted in days. Tap one of your events to change it.'],
      ['Yearly events on Persian dates', 'Add birthdays, anniversaries and memorials. They repeat every year on the same Persian date, even when the Gregorian date moves.'],
      ['Into your own calendar', 'Download your events for Google, Apple or Outlook calendar, with reminders. There is no account: everything stays in this browser.'],
      ['Pin a date', 'Pin the selected day to keep it in the table below.'],
      ['Pinned dates', 'Keep several dates side by side in both calendars. The table counts the days from each date to the one before it. Drag rows to change the order.'],
      ['Settings', 'Language, first day of the week, Afghan month names, cultural occasions, backups, and this tour again.'],
    ] as [string, string][],
  },
  fa: { app: 'گاه‌شمار', today: 'امروز', pin: 'سنجاق', unpin: 'برداشتن سنجاق', pins: 'تاریخ‌های سنجاق‌شده', clear: 'پاک کردن همه', wdCol: 'روز هفته', evCol: 'رویدادها', gap: 'از ردیف قبل', remove: 'برداشتن', none: 'هنوز تاریخی سنجاق نشده. روزی را برگزینید و «سنجاق» را بزنید تا تاریخ‌ها را کنار هم ببینید و روزهای میانشان را بشمارید.',
    lang: 'زبان', week: 'آغاز هفته', wk: ['شنبه', 'دوشنبه', 'یکشنبه'], names: 'نام ماه‌های شمسی', nIr: 'فروردین…', nAf: 'حمل… (افغانستان)', show: 'نمایش', occasions: 'مناسبت‌های فرهنگی',
    newEv: '+ رویداد سالانهٔ تازه', exp: 'افزودن به تقویم خودم…',
    sample: 'این یک رویداد نمونه است: بازش کنید تا ببینید رویدادها چگونه کار می‌کنند، یا با «رویداد سالانهٔ تازه» رویداد خودتان را بیفزایید.', rmSample: 'برداشتن نمونه', noUp: 'چیزی در پیش نیست.',
    days: () => 'روز', earlier: (s: string) => s + ' پیش‌تر', reorder: 'برای جابه‌جایی، ردیف‌ها را بکشید. Alt+بالا یا Alt+پایین ردیف برگزیده را جابه‌جا می‌کند.', todayW: 'امروز', thisDay: 'همین روز', tomorrow: 'فردا', next: 'بعدی', then: 'سپس',
    occn: 'مناسبت',
    edNew: 'رویداد سالانهٔ تازه', edEdit: 'ویرایش رویداد سالانه', title: 'عنوان', titleP: 'مثلاً تولد سارا', needTitle: 'برای رویداد عنوانی بنویسید.', dateL: 'تکرار هر سال در', yearP: 'سال', yearH: 'سال اختیاری است: با آن سن و شمار سال‌ها را می‌بینید.', badYear: 'این سال درست به نظر نمی‌رسد.', badEvent: 'این رویداد ذخیره نشد.',
    remind: 'یادآوری در برنامهٔ تقویم شما', rem: { '-1': 'هیچ', 0: 'همان روز، ساعت ۹', 1: 'یک روز پیش', 3: 'سه روز پیش', 7: 'یک هفته پیش' }, noteL: 'یادداشت', del: 'حذف', cancel: 'انصراف', saveB: 'ذخیره', saved: 'ذخیره شد', deleted: 'حذف شد', clamp: 'در سال‌هایی که ۳۰ اسفند ندارند، در ۲۹ اسفند می‌افتد.',
    xH: 'افزودن به تقویم گوگل، اپل یا اوتلوک', xIntro: 'برنامهٔ تقویم شما نمی‌تواند رویدادی را به تاریخ شمسی تکرار کند، پس گاه‌شمار تاریخ هر سال را جداگانه به‌صورت رویداد تمام‌روز می‌نویسد. یادآوری‌ها را برنامهٔ تقویم شما نشان می‌دهد.', xEv: 'رویدادها', xYears: 'چند سال آینده', xAl: 'با یادآوری‌ها', xYearsN: (n: number) => fa(n) + ' سال',
    xSum: (e: string, n: string, end: string) => e + ' رویداد، ' + n + ' تاریخ، تا ' + end + '.', xNone: 'دست‌کم یک رویداد برگزینید.', xSave: 'دریافت فایل ‎.ics', xClose: 'بستن', xSaved: 'ذخیره شد', xFail: 'فایل ذخیره نشد.',
    xSteps: ['<b>تقویم گوگل:</b> تنظیمات، درون‌بُرد و برون‌بُرد، درون‌بُرد.', '<b>تقویم اپل:</b> File، Import.', '<b>اوتلوک:</b> Add calendar، Upload from file.', 'نکته: در تقویم تازه‌ای به نام گاه‌شمار درون‌بُرد کنید تا خروجی بعدی را بی‌دردسر جایگزینش کنید.'],
    bk: 'رویدادهای شما', bkSave: 'دریافت پشتیبان', bkLoad: 'بازگردانی…', bkNote: 'رویدادها فقط در همین مرورگر می‌مانند. برای بردن به دستگاه دیگر، پشتیبان بگیرید.', bkDone: (n: number) => fa(n) + ' رویداد افزوده شد', bkBad: 'این فایل پشتیبان گاه‌شمار نیست.',
    help: 'راهنما', tourAgain: 'دیدن دوبارهٔ راهنما', tourNext: 'بعدی', tourPrev: 'قبلی', tourDone: 'تمام', tourSkip: 'رد کردن راهنما',
    tour: [
      ['دو تقویم', 'ماه را به شمسی یا میلادی ببینید. «امروز» شما را به امروز برمی‌گرداند.'],
      ['هر روزی را برگزینید', 'روزی را بزنید تا آن را در هر دو تقویم ببینید، با رویدادهای همان روز و روزهای پس از آن.'],
      ['سال شما در یک نگاه', 'رویدادهای همین روز و سپس آنچه در پیش است: رویدادهای سالانهٔ شما و مناسبت‌ها، با شمار روزها تا هر کدام. برای ویرایش، رویداد خودتان را بزنید.'],
      ['رویدادهای سالانه به تاریخ شمسی', 'تولد، سالگرد ازدواج یا سالگرد درگذشت را بیفزایید. هر سال در همان روز شمسی تکرار می‌شوند، حتی وقتی روز میلادی جابه‌جا می‌شود.'],
      ['به تقویم خودتان', 'رویدادهایتان را با یادآوری برای تقویم گوگل، اپل یا اوتلوک بگیرید. حسابی در کار نیست: همه چیز در همین مرورگر می‌ماند.'],
      ['سنجاق کردن تاریخ', 'روز برگزیده را سنجاق کنید تا در جدول پایین بماند.'],
      ['تاریخ‌های سنجاق‌شده', 'چند تاریخ را در هر دو تقویم کنار هم نگه دارید. جدول روزهای میان هر تاریخ و تاریخ پیش از آن را می‌شمارد. برای جابه‌جایی، ردیف‌ها را بکشید.'],
      ['تنظیمات', 'زبان، آغاز هفته، نام ماه‌های افغانستان، مناسبت‌ها، پشتیبان‌گیری و دیدن دوبارهٔ همین راهنما.'],
    ] as [string, string][],
  }
};

export type Strings = typeof en_fa.en;
export const S: Record<string, Partial<Strings>> = en_fa;
export function strings(lang: string): Strings {
  const o = S[lang] || S.en;
  return new Proxy(o, { get: (t, k: string) => (k in t ? (t as Record<string, unknown>)[k] : (en_fa.en as Record<string, unknown>)[k]) }) as Strings;
}
