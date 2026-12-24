import EventKit
import Foundation
import GahshomarKit

/// The calendars of this iPhone or iPad, with the accounts added in its settings (iCloud,
/// Google…). It needs full access: with "add only", iOS neither lists the calendars to choose from nor
/// lets the app find what it wrote before (Apple's TN3153).
actor DeviceCalendars {
    struct Target: Identifiable, Hashable, Sendable {
        /// Nil: a new calendar, made when the dates are added.
        let calendar: String?
        let name: String
        let account: String
        var id: String { calendar ?? "new" }
    }

    private let events = EKEventStore()

    /// Asks the first time, then says what was answered.
    func allowed() async -> Bool {
        (try? await events.requestFullAccessToEvents()) ?? false
    }

    /// Where dates can be added: one calendar of Gahshomar's own first, then the others by account.
    func targets(newName: String) -> [Target] {
        let all = events.calendars(for: .event)
            .filter { $0.allowsContentModifications && $0.type != .subscription && $0.type != .birthday }
            .map { Target(calendar: $0.calendarIdentifier, name: $0.title, account: $0.source?.title ?? "") }
            .sorted { ($0.account, $0.name) < ($1.account, $1.name) }
        // Its name is in the language the app had when it was made.
        let names = AppLang.allCases.map(\.strings.app)
        let own = all.filter { names.contains($0.name) }
        if !own.isEmpty { return own + all.filter { !names.contains($0.name) } }
        return (home == nil ? [] : [Target(calendar: nil, name: newName, account: home?.title ?? "")]) + all
    }

    /// Where iOS lets an app make a calendar: iCloud, or the device itself. Google's accounts do not.
    private var home: EKSource? {
        events.sources.first { $0.sourceType == .calDAV && $0.title.localizedCaseInsensitiveContains("icloud") }
            ?? events.sources.first { $0.sourceType == .local }
    }

    /// Adds the dates, or changes the ones added before; returns how
    /// many of Gahshomar's dates the calendar then has from today on, counted there.
    func write(_ dates: [CalendarDate], spellings: [CalendarDate], to target: Target, known: Set<String>, today: String) throws -> Int {
        do {
            let id = try target.calendar ?? make(target.name)
            try CalendarExport.write(dates, spellings: spellings, to: id, known: known, today: today, in: Kit(events: events), store: DefaultsStore(Shared.defaults))
            // Fifty years is the longest export.
            let end = String(format: "%04d-12-31", (Int(today.prefix(4)) ?? 0) + 51)
            return Kit(events: events).find(in: id, from: today, to: end).filter(\.isOurs).count
        } catch {
            events.reset() // nothing half done
            throw error
        }
    }

    private func make(_ name: String) throws -> String {
        let c = EKCalendar(for: .event, eventStore: events)
        c.title = name
        c.source = home
        try events.saveCalendar(c, commit: true)
        return c.calendarIdentifier
    }

    private struct Kit: CalendarExport.Calendars {
        let events: EKEventStore

        func find(_ id: String) -> CalendarExport.Found? { events.event(withIdentifier: id).flatMap(found) }

        func find(in calendar: String, from: String, to: String) -> [CalendarExport.Found] {
            guard let c = events.calendar(withIdentifier: calendar), var start = Self.day(from),
                  let last = Self.day(to), let end = Self.days.date(byAdding: .day, value: 1, to: last) else { return [] }
            var out: [CalendarExport.Found] = []
            // EventKit looks at four years at most at a time.
            while start < end {
                let stop = min(end, Self.days.date(byAdding: .year, value: 3, to: start) ?? end)
                out += events.events(matching: events.predicateForEvents(withStart: start, end: stop, calendars: [c])).compactMap(found)
                start = stop
            }
            return out
        }

        func add(_ e: CalendarDate, to calendar: String) throws -> String {
            let ev = EKEvent(eventStore: events)
            ev.calendar = events.calendar(withIdentifier: calendar)
            ev.title = e.title
            ev.notes = e.description
            ev.isAllDay = true
            ev.startDate = Self.day(e.date)
            ev.endDate = ev.startDate
            if ev.calendar?.supportedEventAvailabilities.contains(.free) == true { ev.availability = .free }
            if let r = e.reminder { ev.addAlarm(EKAlarm(relativeOffset: r)) }
            try events.save(ev, span: .thisEvent, commit: false)
            return ev.eventIdentifier ?? ""
        }

        func remove(_ id: String) throws {
            if let ev = events.event(withIdentifier: id) { try events.remove(ev, span: .thisEvent, commit: false) }
        }

        func commit() throws { try events.commit() }

        private func found(_ ev: EKEvent) -> CalendarExport.Found? {
            guard ev.isAllDay, let id = ev.eventIdentifier, let start = ev.startDate, let c = ev.calendar else { return nil }
            let d = Self.days.dateComponents([.year, .month, .day], from: start)
            return CalendarExport.Found(id: id, date: String(format: "%04d-%02d-%02d", d.year!, d.month!, d.day!), title: ev.title ?? "",
                                        notes: ev.notes ?? "", alarm: ev.alarms?.first?.relativeOffset, calendar: c.calendarIdentifier)
        }

        /// All-day events are read and written in the device's own time zone.
        private static var days: Calendar {
            var c = Calendar(identifier: .gregorian)
            c.timeZone = .current
            return c
        }

        private static func day(_ iso: String) -> Date? {
            let p = iso.split(separator: "-").compactMap { Int($0) }
            return p.count == 3 ? days.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
        }
    }
}
