// UI strings. To add a language: add it to LANGS and give it a block in S with the same keys as 'en'.
// Missing keys fall back to English. Month names come from the core.
// `main` is the calendar the language shows first; `week` the default first day of the week (0 = Sunday).
export type Lang = 'fa' | 'en';
export const LANGS: { code: Lang; name: string; dir: 'rtl' | 'ltr'; week: number; main: 'persian' | 'gregorian' }[] = [
  { code: 'fa', name: 'فارسی', dir: 'rtl', week: 6, main: 'persian' },
  { code: 'en', name: 'English', dir: 'ltr', week: 1, main: 'gregorian' },
];
const fa = (n: number | string) => Number(n).toLocaleString('fa', { useGrouping: false });
const en_fa = {
  en: { app: 'Gahshomar', today: 'Today', persian: 'Persian', gregorian: 'Gregorian', pin: 'Pin', unpin: 'Unpin', pins: 'Pinned dates', clear: 'Clear all', wdCol: 'Weekday', evCol: 'Events', when: 'From today', gap: 'From previous', remove: 'Remove', none: 'No pinned dates yet. Select a day and press “Pin” to compare dates and count the days between them.', span: (n: string) => 'First to last pinned date: ' + n + '.',
    lang: 'Language', week: 'Week starts on', wk: ['Saturday', 'Monday', 'Sunday'], names: 'Persian month names', nIr: 'Farvardin…', nAf: 'Hamal… (Afghan)', show: 'Show',
    noEv: 'Nothing on this day', upTitle: 'Coming up', newEv: '+ New yearly event', newOn: (d: string) => '+ New yearly event on ' + d, exp: 'Add to my calendar…',
    sample: 'These are sample events so you can try things out.', rmSample: 'Remove samples', noUp: 'Nothing coming up.', more: (n: number) => 'Show all ' + n, less: 'Show fewer',
    days: (n: number): string => n === 1 ? 'day' : 'days', ndays: (n: number) => n.toLocaleString('en') + (Math.abs(n) === 1 ? ' day' : ' days'), earlier: (s: string) => s + ' earlier', reorder: 'Drag rows to reorder. Alt+Up or Alt+Down moves the focused row.', todayW: 'Today', thisDay: 'This day', tomorrow: 'Tomorrow', next: 'Next', then: 'Then',
    kinds: { birthday: 'Birthday', anniversary: 'Anniversary', memorial: 'Memorial', other: 'Other' }, occn: 'Occasion',
    age: { birthday: (n: number) => 'turns ' + n, anniversary: (n: number) => n + (n % 100 >= 11 && n % 100 <= 13 ? 'th' : ['th', 'st', 'nd', 'rd'][n % 10] || 'th') + ' anniversary', memorial: (n: number) => n + (n === 1 ? ' year' : ' years'), other: (n: number) => n + (n === 1 ? ' year' : ' years') },
    every: (s: string) => 'Every ' + s,
    edNew: 'New yearly event', edEdit: 'Edit yearly event', title: 'Title', titleP: 'e.g. Sara’s birthday', needTitle: 'Give the event a title.', kind: 'Type', dateL: 'Repeats every year on', yearP: 'Year', yearH: 'Year is optional: add it to see ages and counts.', badYear: 'That year does not look right.', list: 'Calendar',
    remind: 'Reminder in your calendar app', rem: { '-1': 'None', 0: 'On the day, 9:00', 1: '1 day before', 3: '3 days before', 7: '1 week before' }, noteL: 'Note', del: 'Delete', cancel: 'Cancel', saveB: 'Save', saved: 'Saved', deleted: 'Deleted', clamp: 'In years without 30 Esfand, it falls on 29 Esfand.',
    xH: 'Add to Google, Apple or Outlook', xIntro: 'Your calendar app cannot repeat an event on a Persian date, so Gahshomar writes each year’s date as its own all-day event. Reminders come from your calendar app.', xEv: 'Events', xYears: 'Years ahead', xAl: 'Include reminders', xYearsN: (n: number) => n + ' years',
    xSum: (e: string, n: string, end: string) => e + ' events, ' + n + ' dates, until ' + end + '.', xNone: 'Pick at least one event.', xSave: 'Download .ics file', xClose: 'Close', xSaved: 'Saved', xFail: 'Could not save the file.',
    xSteps: ['<b>Google Calendar:</b> Settings, Import & export, Import.', '<b>Apple Calendar:</b> File, Import.', '<b>Outlook:</b> Add calendar, Upload from file.', 'Tip: import into a new calendar called Gahshomar, so a later export can replace it cleanly.'],
    bk: 'Your events', bkSave: 'Download backup', bkLoad: 'Restore…', bkNote: 'Events stay in this browser only. Download a backup to move them to another device.', bkDone: (n: number) => n + ' events added', bkBad: 'That file is not a Gahshomar backup.' },
  fa: { app: 'گاه‌شمار', today: 'امروز', persian: 'شمسی', gregorian: 'میلادی', pin: 'سنجاق', unpin: 'برداشتن سنجاق', pins: 'تاریخ‌های سنجاق‌شده', clear: 'پاک کردن همه', wdCol: 'روز هفته', evCol: 'رویدادها', when: 'از امروز', gap: 'از ردیف قبل', remove: 'برداشتن', none: 'هنوز تاریخی سنجاق نشده. روزی را برگزینید و «سنجاق» را بزنید تا تاریخ‌ها را کنار هم ببینید و روزهای میانشان را بشمارید.', span: (n: string) => 'از نخستین تا آخرین تاریخ سنجاق‌شده: ' + n + '.',
    lang: 'زبان', week: 'آغاز هفته', wk: ['شنبه', 'دوشنبه', 'یکشنبه'], names: 'نام ماه‌های شمسی', nIr: 'فروردین…', nAf: 'حمل… (افغانستان)', show: 'نمایش',
    noEv: 'رویدادی در این روز نیست', upTitle: 'پیش رو', newEv: '+ رویداد سالانهٔ تازه', newOn: (d: string) => '+ رویداد سالانهٔ تازه در ' + d, exp: 'افزودن به تقویم خودم…',
    sample: 'این‌ها رویدادهای نمونه‌اند تا برنامه را امتحان کنید.', rmSample: 'برداشتن نمونه‌ها', noUp: 'چیزی در پیش نیست.', more: (n: number) => 'نمایش همهٔ ' + fa(n), less: 'کمتر',
    days: () => 'روز', ndays: (n: number) => fa(n) + ' روز', earlier: (s: string) => s + ' پیش‌تر', reorder: 'برای جابه‌جایی، ردیف‌ها را بکشید. Alt+بالا یا Alt+پایین ردیف برگزیده را جابه‌جا می‌کند.', todayW: 'امروز', thisDay: 'همین روز', tomorrow: 'فردا', next: 'بعدی', then: 'سپس',
    kinds: { birthday: 'تولد', anniversary: 'سالگرد', memorial: 'یادبود', other: 'دیگر' }, occn: 'مناسبت',
    age: { birthday: (n: number) => fa(n) + ' ساله می‌شود', anniversary: (n: number) => fa(n) + ' سال', memorial: (n: number) => fa(n) + ' سال', other: (n: number) => fa(n) + ' سال' },
    every: (s: string) => 'هر سال ' + s,
    edNew: 'رویداد سالانهٔ تازه', edEdit: 'ویرایش رویداد سالانه', title: 'عنوان', titleP: 'مثلاً تولد سارا', needTitle: 'برای رویداد عنوانی بنویسید.', kind: 'نوع', dateL: 'تکرار هر سال در', yearP: 'سال', yearH: 'سال اختیاری است: با آن سن و شمار سال‌ها را می‌بینید.', badYear: 'این سال درست به نظر نمی‌رسد.', list: 'تقویم',
    remind: 'یادآوری در برنامهٔ تقویم شما', rem: { '-1': 'هیچ', 0: 'همان روز، ساعت ۹', 1: 'یک روز پیش', 3: 'سه روز پیش', 7: 'یک هفته پیش' }, noteL: 'یادداشت', del: 'حذف', cancel: 'انصراف', saveB: 'ذخیره', saved: 'ذخیره شد', deleted: 'حذف شد', clamp: 'در سال‌هایی که ۳۰ اسفند ندارند، در ۲۹ اسفند می‌افتد.',
    xH: 'افزودن به تقویم گوگل، اپل یا اوتلوک', xIntro: 'برنامهٔ تقویم شما نمی‌تواند رویدادی را به تاریخ شمسی تکرار کند، پس گاه‌شمار تاریخ هر سال را جداگانه به‌صورت رویداد تمام‌روز می‌نویسد. یادآوری‌ها را برنامهٔ تقویم شما نشان می‌دهد.', xEv: 'رویدادها', xYears: 'چند سال آینده', xAl: 'با یادآوری‌ها', xYearsN: (n: number) => fa(n) + ' سال',
    xSum: (e: string, n: string, end: string) => e + ' رویداد، ' + n + ' تاریخ، تا ' + end + '.', xNone: 'دست‌کم یک رویداد برگزینید.', xSave: 'دریافت فایل ‎.ics', xClose: 'بستن', xSaved: 'ذخیره شد', xFail: 'فایل ذخیره نشد.',
    xSteps: ['<b>تقویم گوگل:</b> تنظیمات، درون‌بُرد و برون‌بُرد، درون‌بُرد.', '<b>تقویم اپل:</b> File، Import.', '<b>اوتلوک:</b> Add calendar، Upload from file.', 'نکته: در تقویم تازه‌ای به نام گاه‌شمار درون‌بُرد کنید تا خروجی بعدی را بی‌دردسر جایگزینش کنید.'],
    bk: 'رویدادهای شما', bkSave: 'دریافت پشتیبان', bkLoad: 'بازگردانی…', bkNote: 'رویدادها فقط در همین مرورگر می‌مانند. برای بردن به دستگاه دیگر، پشتیبان بگیرید.', bkDone: (n: number) => fa(n) + ' رویداد افزوده شد', bkBad: 'این فایل پشتیبان گاه‌شمار نیست.' }
};

export type Strings = typeof en_fa.en;
export const S: Record<string, Partial<Strings>> = en_fa;
export function strings(lang: string): Strings {
  const o = S[lang] || S.en;
  return new Proxy(o, { get: (t, k: string) => (k in t ? (t as Record<string, unknown>)[k] : (en_fa.en as Record<string, unknown>)[k]) }) as Strings;
}
