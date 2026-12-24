import GahshomarCore

/// The Apple Watch app's converter: a day picked in one calendar on three wheels, and the same day
/// in the other calendar.
public struct DateConverter: Equatable, Sendable {
    /// The picked day.
    public private(set) var iso: String
    /// The calendar on the wheels.
    public private(set) var from: CalendarKind

    public init(iso: String, from: CalendarKind) {
        self.iso = iso
        self.from = from
    }

    /// The years on the wheel: the same span in both calendars.
    public static func years(_ c: CalendarKind) -> ClosedRange<Int> { c == .persian ? 1202...1598 : 1823...2220 }

    private var ymd: Ymd { (try? ymdOf(iso: iso, calendar: from)) ?? Ymd(year: 1405, month: 1, day: 1) }
    public var day: Int { Int(ymd.day) }
    public var month: Int { Int(ymd.month) }
    public var year: Int { Int(ymd.year) }
    public var daysInMonth: Int { (try? monthOf(calendar: from, iso: iso)).map { Int($0.length) } ?? 31 }

    public mutating func setDay(_ d: Int) { set(year, month, d) }
    public mutating func setMonth(_ m: Int) { set(year, m, day) }
    public mutating func setYear(_ y: Int) { set(y, month, day) }

    /// The other calendar comes on the wheels, on the same day.
    public mutating func swap() {
        from = from.other
        let span = Self.years(from)
        if !span.contains(year) { setYear(min(max(year, span.lowerBound), span.upperBound)) }
    }

    /// A day the month doesn't have becomes its last one (31 Shahrivar, then Mehr: 30 Mehr).
    private mutating func set(_ y: Int, _ m: Int, _ d: Int) {
        guard let month = try? makeMonth(calendar: from, year: Int32(y), month: UInt8(m)),
              let day = try? clampDay(month: month, dayOfMonth: UInt8(d)) else { return }
        iso = day
    }
}
