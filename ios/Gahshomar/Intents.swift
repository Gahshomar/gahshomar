import AppIntents
import Foundation
import GahshomarKit
import OSLog

// Siri, Shortcuts and Spotlight: today's Persian date, converting a date either way, and how long
// until one of your yearly events. All answers come from the core, in the app's language.

private func iso(_ date: Date) -> String {
    let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}

private func dateText(_ g: GlanceData, _ day: String, first: CalendarKind) -> String {
    let f = g.fmt
    let text = f.weekday(day) + " " + f.long(day, first) + " (" + f.long(day, first.other) + ")"
    // Before 1304 a document of the time may differ by a day: the core's note goes with the date.
    guard let note = f.dateNote(day) else { return text }
    return text + "\n" + note
}

struct TodayPersianDateIntent: AppIntent {
    static var title: LocalizedStringResource = "Today’s Persian Date"
    static var description = IntentDescription("Says today’s date in the Persian (Solar Hijri) calendar.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let g = GlanceData()
        let today = iso(Date())
        let text = g.fmt.weekday(today) + " " + g.fmt.long(today, .persian)
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

struct ToPersianIntent: AppIntent {
    static var title: LocalizedStringResource = "Convert to Persian Date"
    static var description = IntentDescription("Converts a Gregorian date to the Persian calendar.")

    @Parameter(title: "Date")
    var date: Date

    static var parameterSummary: some ParameterSummary { Summary("Convert \(\.$date) to Persian") }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let g = GlanceData()
        let text = dateText(g, iso(date), first: .persian)
        return .result(value: g.fmt.long(iso(date), .persian), dialog: IntentDialog(stringLiteral: text))
    }
}

enum PersianMonth: Int, AppEnum {
    case farvardin = 1, ordibehesht, khordad, tir, mordad, shahrivar, mehr, aban, azar, dey, bahman, esfand

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Persian Month"
    static var caseDisplayRepresentations: [PersianMonth: DisplayRepresentation] = [
        .farvardin: "Farvardin", .ordibehesht: "Ordibehesht", .khordad: "Khordad", .tir: "Tir",
        .mordad: "Mordad", .shahrivar: "Shahrivar", .mehr: "Mehr", .aban: "Aban", .azar: "Azar",
        .dey: "Dey", .bahman: "Bahman", .esfand: "Esfand",
    ]
}

struct FromPersianIntent: AppIntent {
    static var title: LocalizedStringResource = "Convert Persian Date"
    static var description = IntentDescription("Converts a date in the Persian calendar to the Gregorian calendar.")

    // Up to 32: Khordad 1302 had 32 days. The core says whether the month has the day.
    @Parameter(title: "Day", inclusiveRange: (1, 32))
    var day: Int
    @Parameter(title: "Month")
    var month: PersianMonth
    @Parameter(title: "Year", inclusiveRange: (1200, 1600))
    var year: Int

    static var parameterSummary: some ParameterSummary { Summary("Convert \(\.$day) \(\.$month) \(\.$year) to Gregorian") }

    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog {
        let g = GlanceData()
        guard let d = try? fromYmd(calendar: .persian, year: Int32(year), month: UInt8(month.rawValue), dayOfMonth: UInt8(day)),
              let c = Optional(d.split(separator: "-").compactMap { Int($0) }), c.count == 3,
              let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: c[0], month: c[1], day: c[2]))
        else {
            throw $day.needsValueError(IntentDialog(stringLiteral: g.lang == .fa ? "چنین روزی در آن ماه نیست." : "That month has no such day."))
        }
        return .result(value: date, dialog: IntentDialog(stringLiteral: dateText(g, d, first: .gregorian)))
    }
}

/// One of the user's yearly events, for Siri and Shortcuts.
struct EventEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Yearly Event"
    static var defaultQuery = EventQuery()

    let id: String
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct EventQuery: EntityStringQuery {
    func all() -> [EventEntity] {
        let g = GlanceData()
        return g.book.events().map { EventEntity(id: $0.id, title: g.fmt.title($0)) }
    }
    func entities(for identifiers: [String]) async throws -> [EventEntity] { all().filter { identifiers.contains($0.id) } }
    func entities(matching string: String) async throws -> [EventEntity] {
        all().filter { $0.title.localizedCaseInsensitiveContains(string) }
    }
    func suggestedEntities() async throws -> [EventEntity] {
        GahshomarShortcuts.names.answered() // before they are read
        GahshomarShortcuts.log.notice("the system reads the events' names")
        return all()
    }
}

struct DaysUntilEventIntent: AppIntent {
    static var title: LocalizedStringResource = "Days Until Event"
    static var description = IntentDescription("Says how many days until the next return of one of your yearly events.")

    @Parameter(title: "Event")
    var event: EventEntity

    static var parameterSummary: some ParameterSummary { Summary("Days until \(\.$event)") }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let g = GlanceData(), f = g.fmt
        let today = iso(Date())
        guard let e = g.book.get(id: event.id), let next = try? nextOccurrence(event: e, from: today) else {
            throw $event.needsValueError()
        }
        let n = Int((try? daysBetween(from: today, to: next.date)) ?? 0)
        let t = g.lang.strings
        let when = n == 0 ? t.todayW : n == 1 ? t.tomorrow : t.inDays(f.days(n))
        let age = f.years(next.ordinal)
        let text = f.title(e) + ": " + when + ", " + dateText(g, next.date, first: .persian) + (age.isEmpty ? "" : f.sep + age)
        return .result(value: n, dialog: IntentDialog(stringLiteral: text))
    }
}

struct GahshomarShortcuts: AppShortcutsProvider {
    /// Tells iOS and macOS the events' names, for "Days Until Event", one request at a time (NameTeller).
    static func tellNames() { names.tell() }

    static let names = NameTeller(
        now: { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 },
        later: { queue.asyncAfter(deadline: .now() + $0, execute: $1) },
        ask: {
            log.notice("asks the system to read the events' names")
            GahshomarShortcuts.updateAppShortcutParameters()
        })
    /// Away from the main thread: Apple does not say how long a request takes.
    private static let queue = DispatchQueue(label: "org.gahshomar.shortcuts", qos: .utility)
    fileprivate static let log = Logger(subsystem: "org.gahshomar.Gahshomar", category: "shortcuts")

    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TodayPersianDateIntent(), phrases: [
            "What’s the Persian date in \(.applicationName)",
            "Today’s Persian date in \(.applicationName)",
            "What’s the date in \(.applicationName)",
        ], shortTitle: "Persian Date Today", systemImageName: "calendar")
        AppShortcut(intent: ToPersianIntent(), phrases: [
            "Convert a date to Persian with \(.applicationName)",
        ], shortTitle: "Convert to Persian", systemImageName: "arrow.left.arrow.right")
        AppShortcut(intent: FromPersianIntent(), phrases: [
            "Convert a Persian date with \(.applicationName)",
        ], shortTitle: "Convert Persian Date", systemImageName: "arrow.left.arrow.right")
        AppShortcut(intent: DaysUntilEventIntent(), phrases: [
            "How many days until \(\.$event) in \(.applicationName)",
            "When is \(\.$event) in \(.applicationName)",
        ], shortTitle: "Days Until Event", systemImageName: "hourglass")
    }
}
