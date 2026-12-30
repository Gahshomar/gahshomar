import Foundation
import GahshomarCore
import Observation

/// The user's settings. Saved as JSON; unknown or missing fields fall back to the language's defaults.
public struct Prefs: Codable, Equatable, Sendable {
    public var lang: AppLang
    /// The calendar the month grid shows: "persian" or "gregorian".
    public var calendar: String
    public var occasions: Bool
    /// First day of the week: 6 Saturday, 0 Sunday, 1 Monday.
    public var week: Int
    public var afghanNames: Bool

    public static func defaults(for tags: [String]) -> Prefs {
        let (lang, afghan) = AppLang.detect(tags)
        return Prefs(lang: lang, calendar: lang.mainCalendar == .persian ? "persian" : "gregorian",
                     occasions: true, week: lang.weekStart, afghanNames: afghan)
    }

    public var cal: CalendarKind {
        get { calendar == "gregorian" ? .gregorian : .persian }
        set { calendar = newValue == .gregorian ? "gregorian" : "persian" }
    }
    public var names: MonthNames { afghanNames ? .afghan : .iranian }

    /// Reads saved settings one by one, so one that is missing or unreadable (saved by another
    /// version of the app) falls back alone and the others are kept.
    public static func read(_ json: String?, defaults: Prefs) -> Prefs {
        guard let d = json?.data(using: .utf8), let saved = try? JSONDecoder().decode(Saved.self, from: d) else { return defaults }
        return Prefs(lang: saved.lang ?? defaults.lang, calendar: saved.calendar ?? defaults.calendar,
                     occasions: saved.occasions ?? defaults.occasions, week: saved.week ?? defaults.week,
                     afghanNames: saved.afghanNames ?? defaults.afghanNames)
    }

    private struct Saved: Decodable {
        let lang: AppLang?, calendar: String?, occasions: Bool?, week: Int?, afghanNames: Bool?

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            lang = try? c.decode(AppLang.self, forKey: .lang)
            calendar = try? c.decode(String.self, forKey: .calendar)
            occasions = try? c.decode(Bool.self, forKey: .occasions)
            week = try? c.decode(Int.self, forKey: .week)
            afghanNames = try? c.decode(Bool.self, forKey: .afghanNames)
        }
    }
}

/// Where the app keeps its data: the events (as the core's JSON), settings and pins.
public protocol AppStore: AnyObject {
    func string(forKey key: String) -> String?
    func set(_ value: String?, forKey key: String)
}

/// The app's store on the device.
public final class DefaultsStore: AppStore {
    let d: UserDefaults
    public init(_ d: UserDefaults = .standard) { self.d = d }
    public func string(forKey key: String) -> String? { d.string(forKey: key) }
    public func set(_ value: String?, forKey key: String) {
        if let value { d.set(value, forKey: key) } else { d.removeObject(forKey: key) }
    }
}

/// A store in memory, for tests and previews.
public final class MemoryStore: AppStore {
    public var values: [String: String] = [:]
    public init(_ values: [String: String] = [:]) { self.values = values }
    public func string(forKey key: String) -> String? { values[key] }
    public func set(_ value: String?, forKey key: String) { values[key] = value }
}

/// What the iPhone sent to the Apple Watch app.
public enum PhoneData {
    /// Keeps what is new since the last time. watchOS hands over the same last copy again at every
    /// launch: applying it again would undo a choice made on the watch (its calendar).
    /// Returns whether anything changed.
    public static func receive(_ values: [String: String], into store: AppStore) -> Bool {
        var changed = false
        for (key, value) in values where store.string(forKey: "fromPhone." + key) != value {
            store.set(value, forKey: "fromPhone." + key)
            store.set(value, forKey: key)
            changed = true
        }
        return changed
    }
}

/// One row of the selected day's list: something on that day or after it.
public struct DayRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let date: String
    public let kind: ItemKind
    /// The user's event id; nil for an occasion.
    public let eventId: String?
    public let title: String
    public let subtitle: String
    /// "This day", "Today", "Tomorrow" or "in 33 days".
    public let countdown: String
    /// True for "This day" / "Today" / "Tomorrow" (shown in the accent colour).
    public let soon: Bool
}

/// One row of the pinned dates.
public struct PinnedRow: Identifiable, Equatable, Sendable {
    public var id: String { date }
    public let date: String
    public let title: String
    public let subtitle: String
    /// Days from the row before, as text ("3 days"); empty on the first row.
    public let fromPrevious: String
    /// What is on that day (event and occasion titles).
    public let items: [(kind: ItemKind, title: String)]

    public static func == (a: PinnedRow, b: PinnedRow) -> Bool {
        a.date == b.date && a.title == b.title && a.subtitle == b.subtitle && a.fromPrevious == b.fromPrevious
            && a.items.map(\.title) == b.items.map(\.title)
    }
}

/// The app's state and everything it can do, without any UI. All date logic is the core's.
@MainActor
@Observable
public final class AppModel {
    public enum Keys {
        public static let events = "events.v2"
        public static let prefs = "prefs.v1"
        public static let pins = "pins.v1"
        public static let tourSeen = "tourSeen.v1"
    }

    public private(set) var today: String
    public private(set) var selected: String
    public private(set) var month: Month
    public private(set) var prefs: Prefs
    public private(set) var pins: [String]
    /// Changes whenever the event book changes (the book itself is a core object).
    public private(set) var revision = 0
    /// True on the very first launch (no saved data): the app then shows the tour.
    public let firstLaunch: Bool
    public private(set) var book: EventBook

    @ObservationIgnored let store: AppStore
    @ObservationIgnored let clock: () -> String

    /// - Parameters:
    ///   - languages: the device's preferred languages, for the first launch.
    ///   - clock: today's date as ISO text (the core never reads the clock).
    public init(store: AppStore, languages: [String], clock: @escaping () -> String = AppModel.localToday) {
        self.store = store
        self.clock = clock
        let today = clock()
        self.today = today

        let savedEvents = store.string(forKey: Keys.events)
        firstLaunch = savedEvents == nil && store.string(forKey: Keys.prefs) == nil
        if let savedEvents, let b = try? EventBook.fromJson(json: savedEvents) {
            book = b
        } else if let savedEvents {
            // Never lose what could not be read: keep a copy before the app saves over it.
            store.set(savedEvents, forKey: Keys.events + ".unreadable")
            book = EventBook()
        } else {
            book = (try? EventBook.withWelcome(today: today)) ?? EventBook()
        }

        let p = Prefs.read(store.string(forKey: Keys.prefs), defaults: Prefs.defaults(for: languages))
        prefs = p
        selected = today
        month = (try? monthOf(calendar: p.cal, iso: today)) ?? (try! makeMonth(calendar: .persian, year: 1405, month: 1))

        let savedPins = store.string(forKey: Keys.pins)
        let saved = Self.readPins(savedPins)
        // Never lose a pin the app leaves out (one pinned before it stopped at the days it has in
        // both calendars, say): keep a copy of the saved list before the app saves over it.
        if let savedPins, saved?.all != true { store.set(savedPins, forKey: Keys.pins + ".unreadable") }
        pins = saved?.pins ?? [today]
        save()
    }

    /// Today in the device's time zone, as ISO text.
    public nonisolated static func localToday() -> String {
        let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: Date())
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    // MARK: derived

    public var fmt: Fmt { Fmt(lang: prefs.lang, names: prefs.names) }
    public var t: Strings { prefs.lang.strings }
    public var cal: CalendarKind { prefs.cal }
    public var weekStart: Weekday { .from(index: prefs.week) }

    public var grid: MonthGrid {
        _ = revision
        return (try? book.monthGrid(month: month, weekStart: weekStart, today: today, occasions: prefs.occasions))
            ?? (try! GahshomarCore.monthGrid(month: month, weekStart: weekStart, today: today))
    }

    public var isPinned: Bool { pins.contains(selected) }
    /// The core's sentence for a selected day before 1304, that a document of the time may differ
    /// by a day; nil from 1304 on. Shown under the day's two dates.
    public var dateNote: String? { fmt.dateNote(selected) }
    public var hasSamples: Bool { _ = revision; return book.hasSamples() }
    /// The first-run example is in the selected day's list, so the note about it belongs under it.
    public var listsSample: Bool { dayRows.contains { $0.eventId.flatMap(event)?.sample == true } }
    public var events: [YearlyEvent] { _ = revision; return book.events() }

    /// The selected day's events and occasions, then everything in the 60 days after it, each once.
    public var dayRows: [DayRow] {
        _ = revision
        let f = fmt, t = f.t, c = cal
        let items = (try? book.upcoming(from: selected, days: comingUpDays(), occasions: prefs.occasions)) ?? []
        var seen = Set<String>()
        var rows: [DayRow] = []
        for (i, it) in items.enumerated() {
            let key = (it.kind == .event ? "e:" : "o:") + it.id
            if seen.contains(key) { continue }
            seen.insert(key)
            let n = Int((try? daysBetween(from: selected, to: it.date)) ?? 0)
            let ev = it.kind == .event ? book.get(id: it.id) : nil
            let title = it.kind == .event ? (ev.map(f.title) ?? "") : f.occasion(it.id)
            var sub: [String] = []
            if n != 0 { sub.append(f.dayMonth(it.date, c) + f.sep + f.weekday(it.date, short: true) + " " + f.dayMonth(it.date, c.other)) }
            sub.append(ev != nil ? f.years(it.ordinal) : t.occasion)
            let relative = selected == today
            let countdown: String
            let soon: Bool
            if n == 0 { countdown = relative ? t.todayW : t.thisDay; soon = true }
            else if n == 1 && relative { countdown = t.tomorrow; soon = true }
            else { countdown = t.inDays(f.days(n)); soon = false }
            rows.append(DayRow(id: "\(key)@\(it.date)#\(i)", date: it.date, kind: it.kind, eventId: ev?.id, title: title,
                               subtitle: sub.filter { !$0.isEmpty }.joined(separator: f.sep), countdown: countdown, soon: soon))
        }
        return rows
    }

    public var pinnedRows: [PinnedRow] {
        _ = revision
        let f = fmt, c = cal
        let rows = (try? pinRows(pins: pins)) ?? []
        return rows.map { r in
            let items = ((try? book.itemsOn(iso: r.date, occasions: prefs.occasions)) ?? []).map { it in
                (kind: it.kind, title: it.kind == .event ? (book.get(id: it.id).map(f.title) ?? "") : f.occasion(it.id))
            }
            return PinnedRow(date: r.date, title: f.long(r.date, c), subtitle: f.weekday(r.date) + f.sep + f.long(r.date, c.other),
                             fromPrevious: r.fromPrevious.map { f.days(Int($0)) } ?? "", items: items)
        }
    }

    /// Reads the events, settings and pins again from the store, keeping the month and day on
    /// screen (the Apple Watch app calls this when the iPhone sends new data).
    public func reload() {
        if let s = store.string(forKey: Keys.events), let b = try? EventBook.fromJson(json: s) { book = b }
        let saved = Prefs.read(store.string(forKey: Keys.prefs), defaults: prefs)
        let calendarChanged = saved.cal != prefs.cal
        prefs = saved
        if calendarChanged, let m = try? monthOf(calendar: saved.cal, iso: selected) { month = m }
        pins = Self.readPins(store.string(forKey: Keys.pins))?.pins ?? pins
        revision += 1
    }

    // MARK: navigation

    /// Picks up a new day after midnight (call when the app comes to the front).
    public func refreshToday() {
        let n = clock()
        guard n != today else { return }
        if selected == today { selected = n; month = (try? monthOf(calendar: cal, iso: n)) ?? month }
        today = n
    }

    public func select(_ iso: String) {
        selected = iso
        if let m = try? monthOf(calendar: cal, iso: iso) { month = m }
    }

    public func goToday() { refreshToday(); select(today) }

    public func setCalendar(_ c: CalendarKind) {
        prefs.cal = c
        if let m = try? monthOf(calendar: c, iso: selected) { month = m }
        save()
    }

    public func showMonth(_ m: Month) {
        month = m
        // Keep the selected day of the month where it exists (31 Shahrivar -> 30 Mehr).
        let dom = (try? ymdOf(iso: selected, calendar: m.calendar).day) ?? 1
        if let d = try? clampDay(month: m, dayOfMonth: dom) { selected = d }
    }

    public func nextMonth() { if let m = try? GahshomarCore.nextMonth(month: month) { showMonth(m) } }
    public func previousMonth() { if let m = try? prevMonth(month: month) { showMonth(m) } }
    public func setMonth(_ number: Int) {
        if let m = try? makeMonth(calendar: month.calendar, year: month.year, month: UInt8(number)) { showMonth(m) }
    }
    public func setYear(_ year: Int) {
        if let m = try? monthWithYear(month: month, year: Int32(year)) { showMonth(m) }
    }

    // MARK: pins

    /// Pins or unpins the selected day, or the day given.
    public func togglePin(_ iso: String? = nil) {
        let day = iso ?? selected
        if let i = pins.firstIndex(of: day) { pins.remove(at: i) } else { pins.append(day) }
        save()
    }
    public func removePins(at offsets: IndexSet) {
        for i in offsets.sorted(by: >) { pins.remove(at: i) }
        save()
    }
    public func movePins(from: IndexSet, to: Int) {
        let moving = from.sorted().map { pins[$0] }
        var rest = pins.enumerated().filter { !from.contains($0.offset) }.map(\.element)
        let before = from.filter { $0 < to }.count
        rest.insert(contentsOf: moving, at: to - before)
        pins = rest
        save()
    }
    public func clearPins() { pins = []; save() }

    // MARK: events

    /// A new event on the selected day's Persian date.
    public func draftEvent() -> YearlyEvent {
        let p = (try? ymdOf(iso: selected, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        // A yearly event is on a day of today's calendar: 32 Khordad 1302 starts one on 31 Khordad.
        let day = min(p.day, maxMonthLength(calendar: .persian, month: p.month))
        return YearlyEvent(id: "e" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36), title: "", titleEn: nil,
                           calendar: .persian, month: p.month, day: day, year: nil, alarm: 1, note: "", sample: false)
    }

    /// Saves an event (new or changed). Returns the core's objection, or nil when saved.
    /// `original` is the event as it was before editing, if any.
    @discardableResult
    public func saveEvent(_ e: YearlyEvent, original: YearlyEvent?) -> EventProblem? {
        var rec = e
        rec.title = rec.title.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.note = rec.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let o = original, o.sample {
            // A sample keeps its two-language title while the user leaves the title alone; one the
            // user makes their own gets a fresh id, so it cannot clash with another device's example.
            if rec.title == fmt.title(o) {
                rec.title = o.title; rec.titleEn = o.titleEn; rec.sample = true
            } else {
                rec.id = "e" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
                rec.titleEn = nil; rec.sample = false
            }
        }
        let problem: EventProblem?
        do { problem = try book.upsert(event: rec, today: today) } catch { return .badId }
        if let problem { return problem }
        if let o = original, o.id != rec.id { _ = book.remove(id: o.id) }
        changed()
        return nil
    }

    /// Checks an event as typed, without saving it.
    public func validate(_ e: YearlyEvent) -> EventProblem? {
        do { return try validateEvent(event: e, today: today) } catch { return .badYear }
    }

    public func deleteEvent(_ id: String) { _ = book.remove(id: id); changed() }
    public func removeSamples() { book.removeSamples(); changed() }
    public func event(_ id: String) -> YearlyEvent? { book.get(id: id) }

    /// The next few returns of an event, from today (for the editor's preview).
    public func preview(_ e: YearlyEvent, count: Int = 4) -> [Occurrence] {
        let end = (try? addDays(iso: today, n: 365 * 5)) ?? today
        return Array(((try? occurrences(event: e, from: today, to: end)) ?? []).prefix(count))
    }

    // MARK: export and backup

    /// The .ics text of the events with these ids (all when empty).
    public func exportICS(ids: [String], years: Int, reminders: Bool, now: Date = Date()) -> IcsExport? {
        let stamp: String = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            return f.string(from: now)
        }()
        return try? book.exportIcs(ids: ids, options: exportOptions(years, reminders, stamp: stamp))
    }

    /// The same dates, to add them to a calendar on this device.
    public func calendarDates(ids: [String], years: Int, reminders: Bool, lang: AppLang? = nil) -> [CalendarDate] {
        var o = exportOptions(years, reminders, stamp: "")
        if let lang { o.lang = lang.core }
        return (try? book.calendarDates(ids: ids, options: o)) ?? []
    }

    /// The dates as every language of the app would write them, to find those added in another one.
    public func calendarDatesInAllLanguages(ids: [String], years: Int, reminders: Bool) -> [CalendarDate] {
        AppLang.allCases.flatMap { calendarDates(ids: ids, years: years, reminders: reminders, lang: $0) }
    }

    private func exportOptions(_ years: Int, _ reminders: Bool, stamp: String) -> IcsOptions {
        IcsOptions(from: today, years: UInt32(years), includeReminders: reminders, lang: prefs.lang.core,
                   monthNames: prefs.names, stamp: stamp)
    }

    public func backupJSON() -> String { book.toBackupJson() }

    /// Adds the events of a backup that are not here yet; returns how many, or nil if the text is not a backup.
    public func restore(_ json: String) -> Int? {
        guard let n = try? book.mergeBackup(json: json) else { return nil }
        changed()
        return Int(n)
    }

    // MARK: settings

    public func setLanguage(_ l: AppLang) {
        prefs.lang = l
        prefs.week = l.weekStart
        save()
    }
    public func setWeekStart(_ w: Int) { prefs.week = w; save() }
    public func setAfghanNames(_ on: Bool) { prefs.afghanNames = on; save() }
    public func setOccasions(_ on: Bool) { prefs.occasions = on; save() }

    public var tourSeen: Bool {
        get { store.string(forKey: Keys.tourSeen) == "1" }
        set { store.set(newValue ? "1" : nil, forKey: Keys.tourSeen) }
    }

    // MARK: saving

    private func changed() {
        revision += 1
        save()
    }

    /// The saved pinned dates in their order, without any that is not a date the app has, and
    /// whether that is all of them; nil when there are none saved or they cannot be read.
    private static func readPins(_ json: String?) -> (pins: [String], all: Bool)? {
        guard let d = json?.data(using: .utf8), let saved = try? JSONDecoder().decode([String].self, from: d) else { return nil }
        let pins = saved.filter { (try? weekdayOf(iso: $0)) != nil }
        return (pins, pins.count == saved.count)
    }

    private func save() {
        // Sorted keys: the same settings always give the same text (PhoneData compares it).
        let json = JSONEncoder()
        json.outputFormatting = .sortedKeys
        store.set(book.toJson(), forKey: Keys.events)
        if let d = try? json.encode(prefs) { store.set(String(decoding: d, as: UTF8.self), forKey: Keys.prefs) }
        if let d = try? json.encode(pins) { store.set(String(decoding: d, as: UTF8.self), forKey: Keys.pins) }
    }
}
