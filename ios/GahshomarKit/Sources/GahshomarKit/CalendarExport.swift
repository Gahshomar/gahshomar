import Foundation
import GahshomarCore

/// Puts the exported dates into a calendar on this device. iOS has no way to open an .ics file with
/// many events that works everywhere, and Google's phone app cannot import one at all. The core
/// gives the dates that it writes into the file, so both ways give the same events.
public enum CalendarExport {
    /// An event found in a calendar.
    public struct Found: Equatable, Sendable {
        public let id: String
        public let date: String
        public let title: String
        public let notes: String
        /// Seconds from the start of the day; nil without a reminder.
        public let alarm: TimeInterval?
        public let calendar: String

        public init(id: String, date: String, title: String, notes: String, alarm: TimeInterval?, calendar: String) {
            self.id = id; self.date = date; self.title = title; self.notes = notes; self.alarm = alarm; self.calendar = calendar
        }

        func says(_ e: CalendarDate) -> Bool {
            date == e.date && title == e.title && notes == e.description && alarm == e.reminder
        }
        /// Written by Gahshomar, by this app or from its file: the notes end with its name.
        public var isOurs: Bool { ["Gahshomar", "گاه‌شمار"].contains(notes.split(whereSeparator: \.isNewline).last.map { $0.trimmingCharacters(in: .whitespaces) }) }
    }

    /// What was written, to find it again the next time.
    struct Written: Codable, Equatable {
        let event: String, date: String, title: String, id: String, calendar: String
    }

    /// The calendars of the device; the tests have one of their own.
    public protocol Calendars {
        func find(_ id: String) -> Found?
        /// The all-day events of a calendar from the first to the last of these days.
        func find(in calendar: String, from: String, to: String) -> [Found]
        func add(_ e: CalendarDate, to calendar: String) throws -> String
        func remove(_ id: String) throws
        /// Makes all changes since the last time real.
        func commit() throws
    }

    static let key = "calendarExport"

    /// Writes the dates into the calendar, from today on. Done again, it changes what it wrote before
    /// instead of adding it a second time, also when another calendar is picked. Dates of events that
    /// are gone from Gahshomar (`known` are the ones it has) go too; those only left out this time stay.
    /// `spellings` are the same dates in every language of the app: one that another device or an earlier
    /// install added in the other language is changed too, not doubled.
    public static func write(_ entries: [CalendarDate], spellings: [CalendarDate], to calendar: String, known: Set<String>, today: String,
                             in calendars: some Calendars, store: AppStore) throws {
        let picked = Set(entries.map(\.eventId))
        var kept: [Written] = []
        /// Ours in this calendar without a note about them: from the .ics file or an earlier install.
        var strays: [String: [Found]] = [:]
        let titles = Dictionary(grouping: spellings) { $0.eventId + $0.date }.mapValues { $0.map(\.title) }
        var old: [String: (Written, Found)] = [:]
        if let last = entries.map(\.date).max() {
            for f in calendars.find(in: calendar, from: today, to: last) where f.isOurs { strays[f.date + f.title, default: []].append(f) }
        }
        for w in written(store) where w.date >= today {
            // The device can give an event a new id, after a sync for example.
            let f = calendars.find(w.id) ?? calendars.find(in: w.calendar, from: w.date, to: w.date).first { $0.isOurs && $0.title == w.title }
            guard let f else { continue } // removed in the calendar
            strays[f.date + f.title]?.removeAll { $0.id == f.id }
            if picked.contains(w.event) || !known.contains(w.event) {
                old[w.event + w.date] = (w, f)
            } else {
                kept.append(w)
            }
        }
        for e in entries where e.date >= today {
            // Taken out, so that none is used or removed a second time.
            let same = ([e.title] + (titles[e.eventId + e.date] ?? [])).flatMap { strays.removeValue(forKey: e.date + $0) ?? [] }
            let before = old[e.eventId + e.date]?.1 ?? same.first
            let id: String
            if let before, before.calendar == calendar, before.says(e) {
                id = before.id
                old[e.eventId + e.date] = nil
            } else {
                id = try calendars.add(e, to: calendar)
                if old[e.eventId + e.date] == nil, let before { try calendars.remove(before.id) }
            }
            // Added more than once before, by two devices or in two languages: one stays.
            for s in same where s.id != before?.id { try calendars.remove(s.id) }
            kept.append(Written(event: e.eventId, date: e.date, title: e.title, id: id, calendar: calendar))
        }
        for (_, f) in old.values { try calendars.remove(f.id) }
        try calendars.commit()
        if let d = try? JSONEncoder().encode(kept) { store.set(String(decoding: d, as: UTF8.self), forKey: key) }
    }

    static func written(_ store: AppStore) -> [Written] {
        store.string(forKey: key).flatMap { try? JSONDecoder().decode([Written].self, from: Data($0.utf8)) } ?? []
    }
}

extension CalendarDate {
    /// At 9:00, as in the .ics file, in seconds from the start of the day.
    public var reminder: TimeInterval? { alarm.map { 9 * 3600 - Double($0) * 86400 } }
}
