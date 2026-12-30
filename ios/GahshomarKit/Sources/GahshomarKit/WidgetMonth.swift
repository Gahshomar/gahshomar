import Foundation
import GahshomarCore

/// What the interactive large widget shows: a month (‹ › change it, Today goes back, the switch
/// picks Persian or Gregorian) or, after a tap on its title, that year's 12 months (‹ › change the
/// year, a month opens it). A tapped day shows its date in both calendars above the grid. Kept in the shared store; a new day starts again on today's Persian month.
public struct WidgetMonth: Codable, Equatable {
    public enum Mode: String, Codable { case days, months }

    public var persian: Bool
    public var year: Int
    public var month: Int
    public var mode: Mode
    /// The tapped day; nil is today.
    public var day: String?
    /// The day this was saved on.
    public var on: String

    static let key = "widget.month.v1"

    /// Today's Persian month.
    public static func start(_ today: String) -> WidgetMonth {
        let m = (try? monthOf(calendar: .persian, iso: today))
        return WidgetMonth(persian: true, year: Int(m?.year ?? 1405), month: Int(m?.month ?? 1), mode: .days, day: nil, on: today)
    }

    /// The saved state, or today's Persian month when nothing was saved today.
    public static func load(_ store: AppStore, today: String) -> WidgetMonth {
        guard let s = store.string(forKey: key), let d = s.data(using: .utf8),
              let w = try? JSONDecoder().decode(WidgetMonth.self, from: d), w.on == today else { return start(today) }
        return w
    }

    public func save(_ store: AppStore) {
        if let d = try? JSONEncoder().encode(self) { store.set(String(data: d, encoding: .utf8), forKey: Self.key) }
    }

    public var calendar: CalendarKind { persian ? .persian : .gregorian }
    public var value: Month? { try? makeMonth(calendar: calendar, year: Int32(year), month: UInt8(month)) }

    private mutating func set(_ m: Month?) {
        guard let m else { return }
        year = Int(m.year); month = Int(m.month)
    }

    /// ‹ or ›: a month in the month view, a year in the months view.
    public mutating func step(_ delta: Int) {
        guard let m = value else { return }
        if mode == .months {
            set(try? monthWithYear(month: m, year: m.year + Int32(delta)))
        } else {
            set(delta > 0 ? try? nextMonth(month: m) : try? prevMonth(month: m))
        }
    }

    /// Today's month, in the calendar shown now.
    public mutating func goToday(_ today: String) {
        let p = persian
        self = .start(today)
        if !p, let m = try? monthOf(calendar: .gregorian, iso: today) { persian = false; set(m) }
    }

    /// A tapped day, of this month or of the ones beside it: marked, with the month left as it is.
    public mutating func select(_ iso: String) { day = iso == on ? nil : iso }

    /// Persian or Gregorian: shows the month of the tapped day or, without one, of today, as
    /// AppModel.setCalendar does with the app's selected day.
    public mutating func setCalendar(persian p: Bool) {
        guard p != persian else { return }
        persian = p
        set(try? monthOf(calendar: calendar, iso: day ?? on))
    }

    public mutating func showMonths() { mode = .months }

    /// A month of the 12: its days. A month that the first or the last year of the core's range
    /// does not have changes nothing: `value` would be nil, and the widget would have no month to
    /// show or to step from.
    public mutating func pick(_ n: Int) {
        guard (1...12).contains(n),
              (try? makeMonth(calendar: calendar, year: Int32(year), month: UInt8(n))) != nil else { return }
        month = n
        mode = .days
    }
}
