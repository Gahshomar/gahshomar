import Foundation

/// The days a widget's timeline holds: now, then the start of each of the next days. The system
/// may reload a widget late; with the coming days already in the timeline, the widget still turns
/// to the new day at midnight by itself.
public enum DayTimeline {
    public struct Day: Equatable, Sendable {
        /// When the widget starts to show this day: now for today, the day's first moment for the others.
        public let date: Date
        /// The day as ISO text.
        public let iso: String
    }

    /// Today and the next `ahead` days in `zone`. A day starts at local midnight, or at its first
    /// moment where the clocks skip midnight.
    public static func days(from now: Date = Date(), ahead: Int = 7, in zone: TimeZone = .current) -> [Day] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        func iso(_ d: Date) -> String {
            let c = cal.dateComponents([.year, .month, .day], from: d)
            return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
        var out = [Day(date: now, iso: iso(now))]
        // From noon, so that a changed clock (an hour more or less in a day) cannot land on the wrong day.
        let noon = cal.startOfDay(for: now).addingTimeInterval(12 * 3600)
        for i in 1...max(ahead, 1) where ahead > 0 {
            guard let d = cal.date(byAdding: .day, value: i, to: noon) else { continue }
            let start = cal.startOfDay(for: d)
            out.append(Day(date: start, iso: iso(start)))
        }
        return out
    }

    /// When a screen that stays open is drawn anew (TimelineView, the Apple Watch app): the start of today and of
    /// each of the next days. Today's comes first because it is in the past: with future dates alone, watchOS
    /// draws the first of them at once, and the app showed tomorrow (ios.yml run 53259387268).
    public static func starts(from now: Date = Date(), in zone: TimeZone = .current) -> [Date] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return [cal.startOfDay(for: now)] + days(from: now, in: zone).dropFirst().map(\.date)
    }

    /// The day such a screen shows when it is drawn for `moment`: that moment's, which can be a few minutes ahead
    /// (Always On), or today if the moment has passed. `fixed` is the tests' day and goes before both.
    public static func shown(at moment: Date, now: Date = Date(), fixed: String? = nil, in zone: TimeZone = .current) -> String {
        fixed ?? days(from: max(moment, now), ahead: 0, in: zone)[0].iso
    }

    /// When a widget asks for its next timeline, in minutes after the day's start. Each request also reloads
    /// the Control Center control, which has no timeline. iOS may run a reload late or drop it, so there are
    /// a few more in the same night. WidgetKit wants them at least about five minutes apart.
    public static let reloadMinutes = [0, 10, 30, 120, 360]

    /// The next of those moments after `now`.
    public static func nextReload(after now: Date = Date(), in zone: TimeZone = .current) -> Date {
        let coming = days(from: now, ahead: 1, in: zone)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let starts = [cal.startOfDay(for: now)] + coming.dropFirst().map(\.date)
        let moments = starts.flatMap { start in reloadMinutes.map { start.addingTimeInterval(Double($0) * 60) } }
        return moments.first { $0 > now } ?? now.addingTimeInterval(86_400)
    }
}
