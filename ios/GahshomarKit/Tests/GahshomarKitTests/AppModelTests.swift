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
        // Today and next Nowruz start pinned.
        #expect(m.pins == ["2026-12-18", "2027-03-21"])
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

    @Test func calendarSwitchKeepsTheDay() {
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

    @Test func midnight() {
        var now = "2026-12-18"
        let m = AppModel(store: MemoryStore(), languages: ["en"], clock: { now })
        now = "2026-12-19"
        m.refreshToday()
        #expect(m.today == "2026-12-19")
        #expect(m.selected == "2026-12-19")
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
    w.setCalendar(persian: false); #expect(!w.persian && w.year == 2026 && w.month == 10)
    w.showMonths(); w.step(1); #expect(w.mode == .months && w.year == 2027)
    w.pick(3); #expect(w.mode == .days && w.month == 3 && w.year == 2027)
    w.save(store)
    #expect(WidgetMonth.load(store, today: "2026-12-18") == w)
    // A new day starts again on today's Persian month.
    #expect(WidgetMonth.load(store, today: "2026-12-19").month == 9)
    w.goToday("2026-12-18"); #expect(!w.persian && w.month == 12 && w.year == 2026)
    w.setCalendar(persian: true); w.goToday("2026-12-18"); #expect(w.persian && w.month == 9 && w.year == 1405)
}
