import Foundation
import Testing
@testable import GahshomarKit

/// The app's logic, without a simulator: `swift test` in ios/GahshomarKit.
/// Date maths itself is tested in the Rust core; these check how the app uses it.
@MainActor
struct AppModelTests {
    func model(_ store: MemoryStore = MemoryStore(), langs: [String] = ["en-US"], today: String = "2026-12-18") -> AppModel {
        AppModel(store: store, languages: langs, clock: { today })
    }

    @Test func languageDetection() {
        #expect(AppLang.detect(["fa-IR"]).lang == .fa)
        #expect(!(AppLang.detect(["fa-IR"]).afghan))
        #expect(AppLang.detect(["fa-AF"]).afghan)
        #expect(AppLang.detect(["fa-Arab-AF"]).afghan)
        #expect(AppLang.detect(["prs"]).lang == .fa)
        #expect(AppLang.detect(["prs-AF"]).afghan)
        #expect(AppLang.detect(["de-CH", "fa"]).lang == .fa)
        #expect(AppLang.detect(["de-CH", "en-GB"]).lang == .en)
        #expect(AppLang.detect(["ja"]).lang == .en)
        #expect(AppLang.detect([]).lang == .en)
    }

    /// The four combinations of the iPhone's and the app's language (qa/decisions.yml glance-persian-only).
    @Test func lockLineHasTheBarBesideTheSystemsDate() {
        let en = "31 Ordibehesht 1405", fa = "۳۱ اردیبهشت ۱۴۰۵"
        #expect(LockLine.text(en, rtl: false, systemRTL: false) == "\u{200E}\u{2066}| \u{2066}31 Ordibehesht 1405\u{2069}\u{2069}")
        #expect(LockLine.text(fa, rtl: true, systemRTL: false) == "\u{200E}\u{2066}| \u{2067}۳۱ اردیبهشت ۱۴۰۵\u{2069}\u{2069}")
        #expect(LockLine.text(fa, rtl: true, systemRTL: true) == "\u{200F}\u{2067}| \u{2067}۳۱ اردیبهشت ۱۴۰۵\u{2069}\u{2069}")
        #expect(LockLine.text(en, rtl: false, systemRTL: true) == "\u{200F}\u{2067}| \u{2066}31 Ordibehesht 1405\u{2069}\u{2069}")
        // What is read is the same in all four: the "|", a space and the date.
        for systemRTL in [false, true] {
            #expect(LockLine.visible(LockLine.text(en, rtl: false, systemRTL: systemRTL)) == "| " + en)
            #expect(LockLine.visible(LockLine.text(fa, rtl: true, systemRTL: systemRTL)) == "| " + fa)
        }
        #expect(LockLine.visible("\u{200E}\u{2066}\u{2067}\u{2069}\u{2069}") == "")
    }

    /// The iPhone's own screens: Arabic, Hebrew and Urdu run from right to left. iOS has none in
    /// Persian, so with Persian first the iPhone is in the next language.
    @Test func lockLineFollowsTheLanguageOfTheIPhonesScreens() {
        #expect(LockLine.isRTL(["ar"]))
        #expect(LockLine.isRTL(["ar-SA", "en"]))
        #expect(LockLine.isRTL(["he-IL"]))
        #expect(LockLine.isRTL(["ur-PK"]))
        #expect(LockLine.isRTL(["fa-IR", "ar"]))
        #expect(!LockLine.isRTL(["fa-IR", "en-US"]))
        #expect(!LockLine.isRTL(["fa"]))
        #expect(!LockLine.isRTL(["en-CH", "fa"]))
        #expect(!LockLine.isRTL(["en-US", "ar"]))
        #expect(!LockLine.isRTL([]))
    }

    @Test func firstLaunchFollowsDeviceLanguage() {
        let fa = model(langs: ["fa-IR"])
        #expect(fa.firstLaunch)
        #expect(fa.prefs.lang == .fa)
        #expect(fa.cal == .persian)
        #expect(fa.prefs.week == 6)
        #expect(fa.weekStart == .saturday)
        let en = model(langs: ["en-US"])
        #expect(en.cal == .gregorian)
        #expect(en.weekStart == .monday)
    }

    @Test func firstLaunchHasOneExampleEventToday() {
        let m = model()
        #expect(m.events.count == 1)
        #expect(m.hasSamples)
        let first = m.dayRows.first!
        #expect(first.date == "2026-12-18")
        #expect(first.kind == .event)
        #expect(first.countdown == "Today")
        #expect(first.soon)
        // The note about the example shows only with the example, which is not within 60 days of the next day.
        #expect(m.listsSample)
        m.select("2026-12-19")
        #expect(m.hasSamples && !m.listsSample)
        m.goToday()
        // Only today starts pinned.
        #expect(m.pins == ["2026-12-18"])
    }

    /// A selected day before 1304 has the core's sentence that a document of the time may differ by a
    /// day, in the app's language; a day from 1304 on has none.
    @Test func aDayBefore1304HasTheNote() {
        let m = model()
        #expect(m.dateNote == nil)
        m.select("1921-02-21") // 3 Esfand 1299, a Monday
        #expect(m.fmt.long(m.selected, .persian) == "3 Esfand 1299" && m.fmt.weekday(m.selected) == "Monday")
        #expect(m.dateNote?.contains("1290 to 1303") == true && m.dateNote?.contains("may differ by a day") == true)
        m.select("1906-08-05")
        #expect(m.dateNote?.contains("counted back") == true)
        m.select("1925-03-21") // 1 Farvardin 1304
        #expect(m.dateNote == nil)
        let fa = model(langs: ["fa-IR"])
        fa.select("1921-02-21")
        #expect(fa.dateNote?.contains("یک روز فرق کند") == true)
    }

    @Test func savedChoicesWin() {
        let store = MemoryStore()
        let a = model(store, langs: ["en"])
        a.setLanguage(.fa)
        a.setCalendar(.gregorian)
        a.setOccasions(false)
        let b = model(store, langs: ["en"])
        #expect(!(b.firstLaunch))
        #expect(b.prefs.lang == .fa)
        #expect(b.cal == .gregorian)
        #expect(!(b.prefs.occasions))
        #expect(b.events.count == 1, "the example is not added twice")
    }

    @MainActor @Test func calendarSwitchKeepsTheDay() {
        let m = model()
        m.setCalendar(.persian)
        #expect(m.month.calendar == .persian)
        #expect(m.month.year == 1405)
        #expect(m.month.month == 9)
        #expect(m.selected == "2026-12-18")
        m.setCalendar(.gregorian)
        #expect(m.month.month == 12)
    }

    @Test func monthNavigationClampsTheDay() throws {
        let m = model()
        m.setCalendar(.persian)
        m.select("2026-09-22") // 31 Shahrivar 1405
        m.nextMonth()           // Mehr has 30 days
        #expect(m.month.month == 7)
        #expect(try ymdOf(iso: m.selected, calendar: .persian) == Ymd(year: 1405, month: 7, day: 30))
        m.setMonth(1)
        #expect(m.month.month == 1)
        m.setYear(1410)
        #expect(m.month.year == 1410)
        m.previousMonth()
        #expect(m.month.year == 1409)
        #expect(m.month.month == 12)
        m.goToday()
        #expect(m.selected == "2026-12-18")
        #expect(m.month.month == 9)
    }

    @Test func gridMarksTodayAndEvents() {
        let m = model()
        m.setCalendar(.persian)
        let g = m.grid
        #expect(g.days.count % 7 == 0)
        #expect(g.weekdays.first == .monday)
        let today = g.days.first { $0.isToday }!
        #expect(today.dayOfMonth == 27)
        #expect(today.hasEvents)
        let yalda = g.days.first { $0.date == "2026-12-21" }!
        #expect(yalda.hasOccasions)
        m.setOccasions(false)
        #expect(!(m.grid.days.first { $0.date == "2026-12-21" }!.hasOccasions))
    }

    @Test func dayRowsCountDaysFromTheSelectedDay() {
        let m = model()
        m.removeSamples()
        m.select("2026-12-21")
        let rows = m.dayRows
        #expect(rows.first?.title == "Yalda night")
        #expect(rows.first?.countdown == "This day")
        #expect(Set(rows.map(\.id)).count == rows.count)
        let sadeh = rows.first { $0.title == "Sadeh" }!
        #expect(sadeh.countdown.hasPrefix("in "))
        #expect(sadeh.subtitle.contains("Occasion"))
        // Each event or occasion once, though a year can hold it twice.
        #expect(rows.filter { $0.title == "Yalda night" }.count == 1)
    }

    @Test func persianRowsUsePersianDigits() {
        let m = model(langs: ["fa"])
        m.select("2026-12-21")
        let r = m.dayRows.first { $0.kind == .occasion && !$0.soon }!
        #expect(r.countdown.rangeOfCharacter(from: CharacterSet(charactersIn: "0123456789")) == nil)
        #expect(r.countdown.hasSuffix("دیگر"))
    }

    @Test func pins() {
        let m = model()
        m.clearPins()
        m.select("2026-12-18"); m.togglePin()
        m.select("2026-12-21"); m.togglePin()
        m.select("2027-03-21"); m.togglePin()
        #expect(m.isPinned)
        let rows = m.pinnedRows
        #expect(rows.map(\.fromPrevious) == ["", "3 days", "90 days"])
        #expect(rows[1].items.contains { $0.title == "Yalda night" })
        m.movePins(from: [2], to: 0)
        #expect(m.pins == ["2027-03-21", "2026-12-18", "2026-12-21"])
        m.removePins(at: [0])
        #expect(m.pins == ["2026-12-18", "2026-12-21"])
        m.togglePin() // selected 2027-03-21 is not pinned any more: pins it again
        #expect(m.pins.last == "2027-03-21")
        m.togglePin("2026-12-20") // a day of its own, whatever is selected
        #expect(m.pins.last == "2026-12-20" && m.selected == "2027-03-21")
        m.togglePin("2026-12-20")
        #expect(!m.pins.contains("2026-12-20"))
    }

    @Test func eventEditing() {
        let m = model()
        m.select("2026-12-19") // 28 Azar 1405
        var e = m.draftEvent()
        #expect(e.month == 9)
        #expect(e.day == 28)
        #expect(m.saveEvent(e, original: nil) == .emptyTitle)
        e.title = "  Sara’s birthday "
        e.year = 1371
        #expect(m.saveEvent(e, original: nil) == nil)
        let saved = m.event(e.id)!
        #expect(saved.title == "Sara’s birthday")
        let row = m.dayRows.first { $0.eventId == e.id }!
        #expect(row.countdown == "This day")
        #expect(row.subtitle.contains("34 years"))
        #expect(m.validate(saved) == nil)
        let next = m.preview(saved)
        #expect(next.first?.date == "2026-12-19")
        e.year = 1500
        #expect(m.validate(e) == .badYear)
        m.deleteEvent(e.id)
        #expect(m.event(e.id) == nil)
    }

    @Test func editingTheExampleMakesItYourOwn() {
        let m = model()
        let sample = m.events.first!
        var e = sample
        e.title = "My own"
        #expect(m.saveEvent(e, original: sample) == nil)
        #expect(!(m.hasSamples))
        #expect(m.events.count == 1)
        #expect(m.events.first!.id != sample.id)
    }

    @Test func exportAndBackup() throws {
        let store = MemoryStore()
        Demo.seed(store, lang: .en)
        let m = model(store)
        #expect(m.events.count == 3)
        let x = try #require(m.exportICS(ids: [], years: 5, reminders: true))
        #expect(x.text.hasPrefix("BEGIN:VCALENDAR"))
        #expect(x.events == 3)
        #expect(x.text.contains("BEGIN:VALARM"))
        let one = try #require(m.exportICS(ids: ["demo-sara"], years: 5, reminders: false))
        #expect(one.events == 1)
        #expect(!(one.text.contains("VALARM")))

        let other = model(MemoryStore())
        #expect(other.restore(m.backupJSON()) == 3)
        #expect(other.restore(m.backupJSON()) == 0)
        #expect(other.restore("{\"hello\":1}") == nil)
    }

    @Test func unreadableEventsAreKept() {
        let store = MemoryStore([AppModel.Keys.events: "[{\"broken\":true}]"])
        let m = model(store)
        #expect(m.events.count == 0)
        #expect(store.values[AppModel.Keys.events + ".unreadable"] == "[{\"broken\":true}]")
    }

    /// Closing the app loses nothing (qa/decisions.yml: pinned-dates-kept, events-and-settings-kept).
    /// Each `model(store)` is the app opened again on what the last one saved.
    @Test func pinnedDatesAreKept() {
        let store = MemoryStore()
        let a = model(store)
        a.select("2027-03-21"); a.togglePin()
        a.select("2026-12-21"); a.togglePin()
        a.select("2026-12-25"); a.togglePin()
        #expect(model(store).pins == ["2026-12-18", "2027-03-21", "2026-12-21", "2026-12-25"])
        a.movePins(from: [3], to: 0)
        #expect(model(store).pins == ["2026-12-25", "2026-12-18", "2027-03-21", "2026-12-21"])
        a.removePins(at: [1])
        #expect(model(store).pins == ["2026-12-25", "2027-03-21", "2026-12-21"])
        a.select("2026-12-21"); a.togglePin()
        #expect(model(store).pins == ["2026-12-25", "2027-03-21"])
        // Another day: today is not pinned by itself again.
        #expect(model(store, today: "2027-01-02").pins == ["2026-12-25", "2027-03-21"])
        a.clearPins()
        #expect(model(store).pins == [])
        #expect(model(store, today: "2027-01-02").pins == [])
    }

    @Test func eventsAreKept() {
        let store = MemoryStore()
        let a = model(store)
        a.removeSamples()
        #expect(model(store).events.isEmpty) // the example does not come back
        var e = a.draftEvent()
        e.title = "Sara’s birthday"; e.year = 1371; e.alarm = 7; e.note = "Cake"
        #expect(a.saveEvent(e, original: nil) == nil)
        #expect(model(store).events == a.events)
        #expect(model(store).event(e.id)?.note == "Cake")
        var changed = e
        changed.title = "Sara"; changed.month = 1; changed.alarm = -1
        #expect(a.saveEvent(changed, original: e) == nil)
        #expect(model(store).events == [changed])
        a.deleteEvent(e.id)
        #expect(model(store).events.isEmpty)
    }

    @Test func everySettingIsKept() {
        let store = MemoryStore()
        let a = model(store)
        // Every setting away from the English defaults, one at a time.
        a.setLanguage(.fa); #expect(model(store).prefs == a.prefs)
        a.setWeekStart(0); #expect(model(store).prefs == a.prefs)
        a.setAfghanNames(true); #expect(model(store).prefs == a.prefs)
        a.setOccasions(false); #expect(model(store).prefs == a.prefs)
        a.setCalendar(.gregorian); #expect(model(store).prefs == a.prefs)
        #expect(model(store).prefs == Prefs(lang: .fa, calendar: "gregorian", occasions: false, week: 0, afghanNames: true))
        a.tourSeen = true
        #expect(model(store).tourSeen)
    }

    /// What another version of the app saved: a setting it did not have, or has in another form,
    /// falls back alone; a pin that is not a date, or is a day the app no longer has (pinned
    /// before it stopped at 21 March 1799), goes alone, and a copy of the saved list is kept.
    @Test func otherVersionsDataIsKept() {
        let store = MemoryStore([
            AppModel.Keys.prefs: #"{"lang":"fa","calendar":"gregorian","week":"sunday","afghanNames":true,"new":1}"#,
            AppModel.Keys.pins: #"["2027-03-21","someday","2026-12-21"]"#,
        ])
        let m = model(store)
        #expect(m.prefs == Prefs(lang: .fa, calendar: "gregorian", occasions: true, week: 1, afghanNames: true))
        #expect(m.pins == ["2027-03-21", "2026-12-21"])
        #expect(store.values[AppModel.Keys.pins + ".unreadable"] == #"["2027-03-21","someday","2026-12-21"]"#)
        let old = #"["1789-07-14","2026-12-21","3622-03-21"]"#
        let early = MemoryStore([AppModel.Keys.pins: old])
        #expect(model(early).pins == ["2026-12-21"])
        #expect(early.values[AppModel.Keys.pins] == #"["2026-12-21"]"#)
        #expect(early.values[AppModel.Keys.pins + ".unreadable"] == old)
        // Nothing left out: no copy.
        let whole = MemoryStore([AppModel.Keys.pins: #"["1799-03-21","3622-03-20"]"#])
        #expect(model(whole).pins == ["1799-03-21", "3622-03-20"])
        #expect(whole.values[AppModel.Keys.pins + ".unreadable"] == nil)
        let bad = MemoryStore([AppModel.Keys.pins: "{}"])
        #expect(model(bad).pins == ["2026-12-18"])
        #expect(bad.values[AppModel.Keys.pins + ".unreadable"] == "{}")
    }

    /// The watch gets the iPhone's last copy again at every launch: it must not undo the calendar
    /// chosen on the watch, but new data from the iPhone still arrives.
    @Test func watchKeepsItsCalendarAndThePhonesData() {
        let phoneStore = MemoryStore(), watchStore = MemoryStore()
        let phone = model(phoneStore)
        phone.clearPins()
        phone.select("2026-12-21"); phone.togglePin()
        func sent() -> [String: String] { phoneStore.values.filter { [AppModel.Keys.events, AppModel.Keys.prefs, AppModel.Keys.pins].contains($0.key) } }

        let watch = model(watchStore)
        #expect(PhoneData.receive(sent(), into: watchStore))
        watch.reload()
        #expect(watch.pins == ["2026-12-21"])
        #expect(watch.events == phone.events)
        #expect(watch.cal == .gregorian)
        watch.setCalendar(.persian)

        // Closed and opened again: the same copy arrives again.
        let reopened = model(watchStore)
        #expect(!PhoneData.receive(sent(), into: watchStore))
        reopened.reload()
        #expect(reopened.cal == .persian)
        #expect(reopened.pins == ["2026-12-21"])

        // A new pin on the iPhone arrives and leaves the watch's calendar alone.
        phone.select("2026-12-25"); phone.togglePin()
        #expect(PhoneData.receive(sent(), into: watchStore))
        reopened.reload()
        #expect(reopened.pins == ["2026-12-21", "2026-12-25"])
        #expect(reopened.cal == .persian)

        // A setting changed on the iPhone wins.
        phone.setOccasions(false)
        #expect(PhoneData.receive(sent(), into: watchStore))
        reopened.reload()
        #expect(!reopened.prefs.occasions)
        #expect(reopened.cal == .gregorian)
    }

    /// What the device's search finds: each event and occasion once, on its next date.
    @Test func searchItems() throws {
        for (lang, day, kinds) in [("en", "Monday 30 Azar 1405", ("Yearly event", "Occasion")),
                                   ("fa", "دوشنبه ۳۰ آذر ۱۴۰۵", ("رویداد سالانه", "مناسبت"))] {
            let m = model(langs: [lang])
            m.select("2026-12-21")
            var e = m.draftEvent()
            e.title = "Violin exam"
            #expect(m.saveEvent(e, original: nil) == nil)
            var found = Spotlight.items(m)
            #expect(Set(found.map(\.id)).count == found.count)
            let mine = try #require(found.first { $0.title == "Violin exam" })
            #expect(mine.detail == day + m.fmt.sep + kinds.0)
            #expect(mine.date == "2026-12-21" && Spotlight.date(ofItem: mine.id) == "2026-12-21")
            #expect(found.contains { $0.detail == day + m.fmt.sep + kinds.1 }) // Yalda night
            #expect(found.allSatisfy { $0.date >= m.today && !$0.title.isEmpty })

            m.setOccasions(false)
            #expect(Spotlight.items(m).allSatisfy { $0.id.hasPrefix("e:") })
            m.deleteEvent(e.id)
            found = Spotlight.items(m)
            #expect(!found.contains { $0.title == "Violin exam" })
        }
    }

    /// The app's record of what it has put in the device's search: what it no longer has leaves the
    /// search, and the record only once the search has confirmed it.
    @Test func searchRecord() {
        let exam = "e:exam@2026-12-21", yalda = "o:yalda@2026-12-21", sadeh = "o:sadeh@2027-01-30"
        // Nothing changed: nothing leaves.
        #expect(Spotlight.gone(from: [exam, yalda, sadeh], now: [exam, yalda, sadeh]).isEmpty)
        // The event is deleted. Until the search confirms it, it stays in the record, so the next time
        // the app is left asks again.
        var out = Spotlight.gone(from: [exam, yalda, sadeh], now: [yalda, sadeh])
        #expect(out == [exam])
        var record = out + [yalda, sadeh]
        #expect(Spotlight.gone(from: record, now: [yalda, sadeh]) == [exam])
        #expect(Spotlight.record(record, without: out, newest: [yalda, sadeh]) == [yalda, sadeh])
        // Its date passes: the item of next year's date is another one, and the old one leaves.
        #expect(Spotlight.gone(from: [exam], now: ["e:exam@2027-12-21"]) == [exam])

        // The occasions are switched off, and on again before the search has confirmed that they left.
        out = Spotlight.gone(from: [exam, yalda, sadeh], now: [exam])
        #expect(out == [yalda, sadeh])
        record = out + [exam]
        let back = [exam, yalda, sadeh]
        #expect(Spotlight.gone(from: record, now: back).isEmpty)
        // They are in the search again, so the late answer does not take them from the record,
        record = Spotlight.record(back, without: out, newest: back)
        #expect(record == back)
        // and switching them off for good still takes them out of the search.
        #expect(Spotlight.gone(from: record, now: [exam]) == [yalda, sadeh])
    }

    /// The line that the UI test of the search reads. Nobody keeps it unless that test asks for it.
    @Test func searchReport() {
        #expect(Spotlight.report == nil)
        var r = Spotlight.Report()
        #expect(r.line(for: "Violin", query: "none") == "call=0 asked=0 write=none deletion=none query=none")
        r.begin()
        let first = r.ask(["Yalda night", "Violin exam"])
        #expect(r.line(for: "Violin", query: "0") == "call=1 asked=1 write=waiting deletion=none query=0")
        r.written(first, Spotlight.Report.answer(nil))
        let deletion = r.askDeletion()
        #expect(r.line(for: "Violin", query: "1") == "call=1 asked=1 write=ok deletion=waiting query=1")
        struct Refused: Error, CustomStringConvertible { var description: String { "no\nspace" } }
        // The same items once more in the same call: only the newest write's own answer counts.
        let second = r.ask(["Yalda night", "Violin exam"])
        r.written(first, "ok")
        #expect(r.write == "waiting")
        r.written(second, Spotlight.Report.answer(Refused()))
        #expect(r.line(for: "Violin", query: "0") == "call=1 asked=1 write=failed (no space) deletion=waiting query=0")
        // A new call: late answers to the one before it do not fill its report.
        r.begin()
        r.written(second, "ok")
        r.deleted(deletion, "ok")
        #expect(r.line(for: "Violin", query: "none") == "call=2 asked=0 write=none deletion=none query=none")
        let third = r.ask(["Yalda night"]), deletionNow = r.askDeletion()
        r.written(second, "failed")
        r.deleted(deletion, "failed")
        #expect(r.line(for: "Violin", query: "none") == "call=2 asked=0 write=waiting deletion=waiting query=none")
        r.written(third, "ok")
        r.deleted(deletionNow, "ok")
        #expect(r.line(for: "Violin", query: "0") == "call=2 asked=0 write=ok deletion=ok query=0")
    }

    /// Every name and phrase of the Shortcuts actions is in Persian too.
    @Test func shortcutsInPersian() throws {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardized
        func read(_ path: String) throws -> String { try String(contentsOf: ios.appendingPathComponent("Gahshomar/" + path), encoding: .utf8) }
        func all(_ pattern: String, _ text: String) throws -> [String] {
            let r = try NSRegularExpression(pattern: pattern)
            return r.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { String(text[Range($0.range(at: 1), in: text)!]) }
        }
        /// The placeholder in a phrase, as in a strings file: "\(\.$day)" is "${day}".
        func key(_ s: String) -> String {
            s.replacingOccurrences(of: #"\\\(\\?\.\$?(\w+)\)"#, with: "\\${$1}", options: .regularExpression)
        }
        let code = try read("Intents.swift")
        let string = #""((?:[^"\\]|\\.)*)""#
        let names = try all(#"(?:LocalizedStringResource = |IntentDescription\(|Parameter\(title: |Summary\(|TypeDisplayRepresentation = |shortTitle: |\.\w+: )"# + string, code)
        let phrases = try all(string, code).filter { $0.contains(".applicationName") }
        #expect(names.count > 25 && phrases.count == 7)
        let nameKeys = Set(try all(#"(?m)^"# + string + " = ", read("fa.lproj/Localizable.strings")))
        let phraseKeys = Set(try all(#"(?m)^"# + string + " = ", read("fa.lproj/AppShortcuts.strings")))
        for n in names { #expect(nameKeys.contains(key(n)), "no Persian for \(key(n))") }
        for p in phrases { #expect(phraseKeys.contains(key(p)), "no Persian for \(key(p))") }
    }

    /// Calendars of a device, for the tests below.
    final class FakeCalendars: CalendarExport.Calendars {
        var events: [String: CalendarExport.Found] = [:]
        var next = 0, added = 0
        func find(_ id: String) -> CalendarExport.Found? { events[id] }
        func find(in calendar: String, from: String, to: String) -> [CalendarExport.Found] {
            events.values.filter { $0.calendar == calendar && $0.date >= from && $0.date <= to }
        }
        func add(_ e: CalendarDate, to calendar: String) throws -> String {
            next += 1; added += 1
            let id = "id\(next)"
            events[id] = .init(id: id, date: e.date, title: e.title, notes: e.description, alarm: e.reminder, calendar: calendar)
            return id
        }
        struct Gone: Error {}
        func remove(_ id: String) throws { if events.removeValue(forKey: id) == nil { throw Gone() } }
        func commit() throws {}
        func titles(_ calendar: String) -> [String] { events.values.filter { $0.calendar == calendar }.map { $0.date + " " + $0.title }.sorted() }
    }

    /// Adding to a calendar again updates what was added before and touches nothing else.
    @Test func calendarExport() throws {
        for lang in ["en", "fa"] {
            let store = MemoryStore(), m = model(store, langs: [lang]), cal = FakeCalendars()
            cal.events["own"] = .init(id: "own", date: "2026-12-21", title: "Dentist", notes: "", alarm: nil, calendar: "home")
            func save(_ title: String, _ day: String, alarm: Int = 1) -> String {
                m.select(day)
                var e = m.draftEvent()
                e.id = title // the clock gives two events made at once the same one
                e.title = title
                e.alarm = Int8(alarm)
                #expect(m.saveEvent(e, original: nil) == nil)
                return m.events.first { $0.title == title }!.id
            }
            func write(_ ids: [String], to calendar: String = "home", today: String? = nil) throws {
                try CalendarExport.write(m.calendarDates(ids: ids, years: 5, reminders: true),
                                         spellings: m.calendarDatesInAllLanguages(ids: ids, years: 5, reminders: true), to: calendar,
                                         known: Set(m.events.map(\.id)), today: today ?? m.today, in: cal, store: store)
            }
            let exam = save("Exam", "2026-12-21"), party = save("Party", "2027-01-05", alarm: 0)
            try write([exam, party])
            #expect(cal.events.count == 11)
            #expect(cal.titles("home").first { $0.hasPrefix("2026-12-21 Exam") } != nil)
            #expect(cal.events.values.first { $0.title.hasPrefix("Exam") }?.alarm == -54000.0) // 9:00 the day before
            #expect(cal.events.values.first { $0.title.hasPrefix("Party") }?.alarm == 32400.0)

            // Again: nothing is written.
            cal.added = 0
            try write([exam, party])
            #expect(cal.added == 0 && cal.events.count == 11)

            // Renamed, with the other one left out: only the renamed one changes.
            var e = try #require(m.event(exam))
            let old = e
            e.title = "Violin exam"
            #expect(m.saveEvent(e, original: old) == nil)
            try write([exam])
            #expect(cal.added == 5 && cal.events.count == 11)
            #expect(cal.titles("home").filter { $0.contains(" Exam") }.isEmpty)
            #expect(cal.titles("home").filter { $0.contains("Party") }.count == 5)

            // The device gave its events new ids, and one was removed by hand: it comes back.
            let gone = try #require(cal.events.values.first { $0.title.hasPrefix("Party") })
            cal.events[gone.id] = nil
            cal.events = Dictionary(uniqueKeysWithValues: cal.events.values.map {
                let id = $0.id == "own" ? "own" : "new-" + $0.id
                return (id, .init(id: id, date: $0.date, title: $0.title, notes: $0.notes, alarm: $0.alarm, calendar: $0.calendar))
            })
            cal.added = 0
            try write([exam, party])
            #expect(cal.added == 1 && cal.events.count == 11)

            // Installed anew, or added from the file before: found by its text, not doubled.
            store.set(nil, forKey: CalendarExport.key)
            cal.added = 0
            try write([exam, party])
            #expect(cal.added == 0 && cal.events.count == 11)

            // Another calendar: they move. Deleted in Gahshomar: gone at the next time.
            try write([exam, party], to: "work")
            #expect(cal.titles("home") == ["2026-12-21 Dentist"] && cal.titles("work").count == 10)
            m.deleteEvent(party)
            try write([exam], to: "work")
            #expect(cal.titles("work").count == 5)

            // A year later the past date stays.
            let before = cal.titles("work")
            try write([exam], to: "work", today: "2027-06-01")
            #expect(cal.titles("work") == before)
        }
    }

    /// Added in one language, then again in the other: the same events, changed, also when nothing is
    /// known of the first time (another device with the same calendar, or an earlier install).
    @Test(arguments: [false, true]) func calendarExportInTheOtherLanguage(forgotten: Bool) throws {
        let store = MemoryStore(), m = model(store, langs: ["fa"]), cal = FakeCalendars()
        // The first run's example has a title in each language; this one has its number of years.
        let sample = try #require(m.events.first { $0.sample }).id
        m.select("2026-12-21")
        var e = m.draftEvent()
        (e.id, e.title, e.year) = ("sara", "Sara", 1371)
        #expect(m.saveEvent(e, original: nil) == nil)
        func write() throws {
            let ids = [sample, "sara"]
            try CalendarExport.write(m.calendarDates(ids: ids, years: 5, reminders: true),
                                     spellings: m.calendarDatesInAllLanguages(ids: ids, years: 5, reminders: true),
                                     to: "home", known: Set(m.events.map(\.id)), today: m.today, in: cal, store: store)
        }
        try write()
        let persian = cal.titles("home")
        #expect(persian.contains("2026-12-21 Sara (۳۴ سال)"))
        if forgotten { store.set(nil, forKey: CalendarExport.key) }
        m.setLanguage(.en)
        try write()
        let english = cal.titles("home")
        #expect(english.count == persian.count)
        #expect(english.contains("2026-12-21 Sara (34 years)"))
        #expect(!english.contains { $0.contains("سال") })

        // Doubled before, once in each language: one of each stays.
        let twice = MemoryStore(), other = FakeCalendars()
        for (i, title) in (persian + english).enumerated() {
            let date = String(title.prefix(10)), text = String(title.dropFirst(11))
            other.events["x\(i)"] = .init(id: "x\(i)", date: date, title: text, notes: "Gahshomar", alarm: nil, calendar: "home")
        }
        try CalendarExport.write(m.calendarDates(ids: [sample, "sara"], years: 5, reminders: true),
                                 spellings: m.calendarDatesInAllLanguages(ids: [sample, "sara"], years: 5, reminders: true),
                                 to: "home", known: Set(m.events.map(\.id)), today: m.today, in: other, store: twice)
        #expect(other.titles("home") == english)

        // The same again beside the dates it knows, from a second device: gone at the next time.
        for (i, f) in Array(other.events.values).enumerated() {
            other.events["y\(i)"] = .init(id: "y\(i)", date: f.date, title: f.title, notes: f.notes, alarm: f.alarm, calendar: f.calendar)
        }
        try CalendarExport.write(m.calendarDates(ids: [sample, "sara"], years: 5, reminders: true),
                                 spellings: m.calendarDatesInAllLanguages(ids: [sample, "sara"], years: 5, reminders: true),
                                 to: "home", known: Set(m.events.map(\.id)), today: m.today, in: other, store: twice)
        #expect(other.titles("home") == english)
    }

    @Test func midnight() {
        var now = "2026-12-18"
        let m = AppModel(store: MemoryStore(), languages: ["en"], clock: { now })
        now = "2026-12-19"
        m.refreshToday()
        #expect(m.today == "2026-12-19")
        #expect(m.selected == "2026-12-19")
        // A day that was picked stays over midnight, and so does its month.
        m.select("2027-02-03")
        now = "2026-12-20"
        m.refreshToday()
        #expect(m.today == "2026-12-20")
        #expect(m.selected == "2027-02-03" && m.month.month == 2)
    }

    @Test func stringsAreComplete() {
        for l in AppLang.allCases {
            let t = l.strings
            for s in TourStep.allCases {
                #expect(!(t.tour(s).title.isEmpty))
                #expect(!(t.tour(s).body.isEmpty))
            }
            #expect(Set(t.alarms.keys) == [-1, 0, 1, 3, 7])
            #expect(Set(t.weekdays.keys) == [0, 1, 6])
        }
    }
}

@Test func widgetMonthSteps() {
    let store = MemoryStore()
    var w = WidgetMonth.load(store, today: "2026-12-18")
    #expect(w.persian && w.year == 1405 && w.month == 9 && w.mode == .days)
    w.step(1); #expect(w.month == 10)
    w.step(-1); w.step(-1); #expect(w.month == 8)
    w.setCalendar(persian: false); #expect(!w.persian && w.year == 2026 && w.month == 12) // today's month
    w.showMonths(); w.step(1); #expect(w.mode == .months && w.year == 2027)
    w.pick(3); #expect(w.mode == .days && w.month == 3 && w.year == 2027)
    w.save(store)
    #expect(WidgetMonth.load(store, today: "2026-12-18") == w)
    // A new day starts again on today's Persian month.
    #expect(WidgetMonth.load(store, today: "2026-12-19").month == 9)
    w.goToday("2026-12-18"); #expect(!w.persian && w.month == 12 && w.year == 2026)
    w.setCalendar(persian: true); w.goToday("2026-12-18"); #expect(w.persian && w.month == 9 && w.year == 1405)
    // A tapped day stays while the month changes, and Today forgets it.
    w.select("2026-12-21"); #expect(w.day == "2026-12-21" && w.month == 9)
    w.setCalendar(persian: false); #expect(w.month == 12 && w.year == 2026) // 30 Azar, not 1 Azar's November
    w.step(1); #expect(w.day == "2026-12-21" && w.month == 1)
    w.goToday("2026-12-18"); #expect(w.day == nil)
    w.select("2026-12-18"); #expect(w.day == nil)
    // The Gregorian days begin on 21 March 1799, so 1799 has April to December: a month it does
    // not have is not opened, and the widget keeps a month to show.
    w = WidgetMonth(persian: false, year: 1799, month: 4, mode: .months, day: nil, on: "2026-12-18")
    w.pick(1); #expect(w.month == 4 && w.mode == .months && w.value != nil)
    w.pick(13); #expect(w.month == 4 && w.mode == .months)
    w.step(-1); #expect(w.year == 1799) // no April 1798
    w.pick(12); #expect(w.month == 12 && w.mode == .days && w.value != nil)
    w.step(-1); #expect(w.month == 11)
}

/// The widget's switch goes to the month of today or of the tapped day, whatever month was shown, and
/// so does the app's with its selected day.
@MainActor @Test func calendarSwitchKeepsTheDay() {
    var w = WidgetMonth.start("2026-12-26") // 5 Dey 1405; 1 December is in Azar
    #expect(w.persian && w.month == 10)
    w.setCalendar(persian: false); #expect(w.month == 12 && w.year == 2026)
    w.setCalendar(persian: true); #expect(w.month == 10 && w.year == 1405)
    // The other way: 5 December is in Azar, whose first day is in November.
    w = .start("2026-12-05"); #expect(w.month == 9)
    w.setCalendar(persian: false); #expect(w.month == 12 && w.year == 2026)
    w.step(1); w.step(1); w.setCalendar(persian: true); #expect(w.month == 9 && w.year == 1405)
    // Tapping today, also after another day, is the same as no tap.
    w = .start("2026-12-26"); w.select("2026-12-26")
    w.setCalendar(persian: false); #expect(w.month == 12 && w.year == 2026)
    w.select("2026-12-10"); w.select("2026-12-26")
    w.setCalendar(persian: true); #expect(w.month == 10 && w.year == 1405)
    // A tapped day comes before today, also after a look at another month.
    w = .start("2026-12-26"); w.setCalendar(persian: false); w.select("2026-12-10")
    w.setCalendar(persian: true); #expect(w.month == 9)
    w.step(3); w.setCalendar(persian: false); #expect(w.month == 12 && w.year == 2026)

    let m = AppModel(store: MemoryStore(), languages: ["en"], clock: { "2026-12-26" })
    m.setCalendar(.gregorian); #expect(m.month.month == 12)
    m.setCalendar(.persian); #expect(m.month.month == 10)
    m.select("2026-12-10"); m.setCalendar(.gregorian); #expect(m.month.month == 12 && m.month.year == 2026)
    m.setCalendar(.persian); #expect(m.month.month == 9)
    // In the app the selected day moves along to another month: 19 Azar, then 19 Dey, 9 January.
    m.nextMonth(); m.setCalendar(.gregorian); #expect(m.month.month == 1 && m.month.year == 2027)
}

    /// The Control Center symbols (ios/scripts/date-symbols) have a shape for every day of the year,
    /// and it says what the app says.
    @Test func dateSymbols() throws {
        struct Shape: Decodable { let text: String }
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../../../scripts/date-symbols/outlines.json")
        let shapes = try JSONDecoder().decode([String: [String: [Shape]]].self, from: Data(contentsOf: file.standardized))
        for (lang, l) in [(AppLang.en, "en"), (.fa, "fa")] {
            for (names, n) in [(MonthNames.iranian, "iranian"), (.afghan, "afghan")] {
                let f = Fmt(lang: lang, names: names)
                var all = Set<String>()
                // 1403 is a leap year: 366 days from 20 March 2024.
                for i in 0..<366 {
                    let iso = try addDays(iso: "2024-03-20", n: Int32(i))
                    let p = try ymdOf(iso: iso, calendar: .persian)
                    let day = try #require(shapes[l]?["days"]?[Int(p.day) - 1].text)
                    let month = try #require(shapes[l]?[n]?[Int(p.month) - 1].text)
                    #expect(f.dayMonth(iso, .persian) == "\(day) \(month)")
                    let symbol = try #require(f.dateSymbol(iso))
                    #expect(symbol == "date-\(l)-\(n)-" + String(format: "%02d-%02d", Int(p.month), Int(p.day)))
                    #expect(f.daySymbol(iso) == "day-\(l)-" + String(format: "%02d", Int(p.day)))
                    all.insert(symbol)
                }
                #expect(all.count == 366)
            }
            // The text beside the symbols; the Persian year turns at Nowruz.
            let f = Fmt(lang: lang, names: .iranian)
            #expect(f.year("2027-03-20", .persian) == (lang == .en ? "1405" : "۱۴۰۵"))
            #expect(f.year("2027-03-21", .persian) == (lang == .en ? "1406" : "۱۴۰۶"))
            #expect(f.monthYear("2027-03-20", .persian) == (lang == .en ? "Esfand 1405" : "اسفند ۱۴۰۵"))
        }
    }

@Test func watchConverter() {
    var d = DateConverter(iso: "2026-12-18", from: .persian)
    #expect(d.day == 27 && d.month == 9 && d.year == 1405 && d.daysInMonth == 30)
    // Swapping keeps the day.
    d.swap(); #expect(d.iso == "2026-12-18" && d.from == .gregorian && d.day == 18 && d.month == 12 && d.year == 2026)
    d.swap(); #expect(d.iso == "2026-12-18" && d.year == 1405)
    // A day the month doesn't have becomes its last one.
    d.setMonth(6); d.setDay(31); #expect(d.iso == "2026-09-22")
    d.setMonth(7); #expect(d.day == 30 && d.month == 7 && d.year == 1405)
    d.setYear(1403); d.setMonth(12); #expect(d.daysInMonth == 30 && d.iso == "2025-03-20")
    // 1290 to 1303 have the months of the time: Khordad 1302 had 32 days.
    d.setYear(1302); d.setMonth(3); #expect(d.daysInMonth == 32)
    d.setDay(32); #expect(d.iso == "1923-06-22" && d.day == 32)
    d.setMonth(4); #expect(d.day == 31 && d.month == 4)
    d.setYear(1403); d.setMonth(12); #expect(d.day == 30)
    d.setYear(1404); #expect(d.day == 29 && d.month == 12)
    // Every year on the wheels is a real one, also after swapping at either end.
    for c in [CalendarKind.persian, .gregorian] {
        for year in [DateConverter.years(c).lowerBound, DateConverter.years(c).upperBound] {
            for month in [1, 12] {
                var e = DateConverter(iso: "2026-12-18", from: c)
                e.setYear(year); e.setMonth(month)
                #expect(e.year == year && e.month == month)
                e.swap()
                #expect(DateConverter.years(e.from).contains(e.year))
            }
        }
    }
}
