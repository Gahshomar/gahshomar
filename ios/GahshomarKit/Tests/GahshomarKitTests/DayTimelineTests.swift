import Foundation
import Testing
@testable import GahshomarKit

/// The widgets' timeline (DayTimeline): today and the next seven days, each from its first moment.
struct DayTimelineTests {
    private func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private func calendar(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }
    /// The eight days from `first`, counted without a time zone.
    private func eight(_ first: String) -> [String] {
        let utc = calendar(TimeZone(identifier: "UTC")!)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        let start = f.date(from: first)!
        return (0..<8).map { f.string(from: utc.date(byAdding: .day, value: $0, to: start)!) }
    }

    /// Now first, then each next day from its first moment; the days follow each other without a gap.
    private func check(_ days: [DayTimeline.Day], now: Date, first: String, zone: TimeZone) {
        let cal = calendar(zone)
        #expect(days.map(\.iso) == eight(first))
        #expect(days.first?.date == now)
        for (i, d) in days.enumerated().dropFirst() {
            #expect(d.date == cal.startOfDay(for: d.date), "\(d.iso) does not start the day")
            #expect(d.date > days[i - 1].date)
            // the moment before belongs to the day before
            let before = cal.dateComponents([.day], from: d.date.addingTimeInterval(-1)).day
            #expect(before == cal.dateComponents([.day], from: days[i - 1].date).day)
        }
    }

    @Test func clocksGoForward() {
        // Berlin, 28 March 2027: the day has 23 hours.
        let zone = TimeZone(identifier: "Europe/Berlin")!, now = at("2027-03-26T14:30:00Z")
        let days = DayTimeline.days(from: now, in: zone)
        check(days, now: now, first: "2027-03-26", zone: zone)
        #expect(days[3].date.timeIntervalSince(days[2].date) == 23 * 3600)
        #expect(calendar(zone).component(.hour, from: days[3].date) == 0)
    }

    @Test func clocksGoBack() {
        // New York, 7 November 2027: the day has 25 hours.
        let zone = TimeZone(identifier: "America/New_York")!, now = at("2027-11-05T03:10:00Z")
        let days = DayTimeline.days(from: now, in: zone)
        // 3:10 UTC is still the evening of the 4th there.
        check(days, now: now, first: "2027-11-04", zone: zone)
        #expect(days[4].date.timeIntervalSince(days[3].date) == 25 * 3600)
    }

    @Test func aDayWithoutMidnight() {
        // Havana put its clocks forward at midnight: 9 March 2025 started at 1:00. A day in the past, as
        // countries change their plans: Cuba keeps its summer time through the winter of 2026 (tzdata 2026f).
        let zone = TimeZone(identifier: "America/Havana")!, now = at("2025-03-07T18:00:00Z")
        let days = DayTimeline.days(from: now, in: zone)
        check(days, now: now, first: "2025-03-07", zone: zone)
        #expect(days[2].date == at("2025-03-09T05:00:00Z"))
        #expect(calendar(zone).component(.hour, from: days[2].date) == 1)
    }

    @Test func lateInTheEveningAndJustAfterMidnight() {
        let zone = TimeZone(identifier: "Asia/Tehran")!
        // 23:59:30 and 00:00:30 in Tehran (UTC+3:30)
        for (now, first) in [(at("2027-01-29T20:29:30Z"), "2027-01-29"), (at("2027-01-29T20:30:30Z"), "2027-01-30")] {
            let days = DayTimeline.days(from: now, in: zone)
            check(days, now: now, first: first, zone: zone)
            // over the end of January
            #expect(days.map(\.iso).contains("2027-02-01"))
        }
    }

    /// Over the end of the Persian year 1405, each entry's day gives what the widgets draw from it:
    /// the Persian date, the days left to Nowruz and the day marked in the month.
    @Test func persianYearEnd() throws {
        let zone = TimeZone(identifier: "Asia/Tehran")!, now = at("2027-03-17T08:00:00Z")
        let days = DayTimeline.days(from: now, in: zone)
        check(days, now: now, first: "2027-03-17", zone: zone)
        #expect(try ymdOf(iso: days[3].iso, calendar: .persian) == Ymd(year: 1405, month: 12, day: 29))
        #expect(try ymdOf(iso: days[4].iso, calendar: .persian) == Ymd(year: 1406, month: 1, day: 1))
        let data = GlanceData(store: MemoryStore(), languages: ["en-US"])
        for (i, d) in days.enumerated() {
            let left = data.upcoming(from: d.iso, count: .max).first { $0.title == "Nowruz" }?.days
            #expect(left == (i <= 4 ? 4 - i : nil), "days to Nowruz on \(d.iso)")
            let month = try monthOf(calendar: .persian, iso: d.iso)
            let grid = try data.book.monthGrid(month: month, weekStart: data.weekStart, today: d.iso, occasions: data.occasions)
            #expect(grid.days.filter(\.isToday).map(\.date) == [d.iso])
            #expect(WidgetMonth.load(MemoryStore(), today: d.iso).month == Int(month.month))
        }
    }

    /// A widget asks again at the day's start and a few times more that night, for the control's sake.
    @Test func reloadsInTheNight() {
        let zone = TimeZone(identifier: "Europe/Berlin")! // UTC+1 in January
        for (now, next) in [("2027-01-01T13:30:00Z", "2027-01-01T23:00:00Z"), // 14:30: midnight
                            ("2027-01-01T22:59:59Z", "2027-01-01T23:00:00Z"), // a moment early: midnight again
                            ("2027-01-01T23:00:00Z", "2027-01-01T23:10:00Z"),
                            ("2027-01-01T23:12:00Z", "2027-01-01T23:30:00Z"),
                            ("2027-01-02T00:00:00Z", "2027-01-02T01:00:00Z"), // 1:00: 2:00
                            ("2027-01-02T02:00:00Z", "2027-01-02T05:00:00Z"), // 3:00: 6:00
                            ("2027-01-02T05:00:00Z", "2027-01-02T23:00:00Z")] { // 6:00: the next midnight
            #expect(DayTimeline.nextReload(after: at(now), in: zone) == at(next), "after \(now)")
        }
        // Havana, 9 March 2025, started at 1:00 (5:00 UTC).
        let havana = TimeZone(identifier: "America/Havana")!
        #expect(DayTimeline.nextReload(after: at("2025-03-08T18:00:00Z"), in: havana) == at("2025-03-09T05:00:00Z"))
        #expect(DayTimeline.nextReload(after: at("2025-03-09T05:00:00Z"), in: havana) == at("2025-03-09T05:10:00Z"))
        let m = DayTimeline.reloadMinutes
        #expect(m.first == 0)
        for (a, b) in zip(m, m.dropFirst()) { #expect(b - a >= 5) }
    }

    /// The Apple Watch's complications (WatchProvider) and the Mac's widgets (DayProvider) ask again at the next
    /// midnight of the zone they were made in. After a journey that is at most a day later, and the days are then the new zone's.
    @Test func aJourneyHealsWithinADay() {
        let now = at("2027-01-01T17:00:00Z")
        for (from, to, first) in [("Asia/Tehran", "Pacific/Honolulu", "2027-01-01"), ("Pacific/Honolulu", "Pacific/Kiritimati", "2027-01-03")] {
            let old = TimeZone(identifier: from)!, new = TimeZone(identifier: to)!
            let again = DayTimeline.days(from: now, in: old)[1].date
            #expect(again > now && again.timeIntervalSince(now) <= 25 * 3600)
            check(DayTimeline.days(from: again, in: new), now: again, first: first, zone: new)
        }
    }

    /// The moment that TimelineView draws for at `now`: the last one that has passed. Without one it is the first
    /// to come, as seen on watchOS in ios.yml run 53259387268 (Apple's documentation says the current date).
    private func drawn(_ moments: [Date], at now: Date) -> Date { moments.last { $0 <= now } ?? moments[0] }

    /// The open Apple Watch app is on the clock's day: when it is opened, over the next midnights, and after a journey.
    @Test func anOpenScreenShowsTheClocksDay() {
        for (zone, opened, day, next) in [("UTC", "2026-12-31T23:52:20Z", "2026-12-31", "2027-01-01"),
                                          ("UTC", "2027-01-01T00:00:00Z", "2027-01-01", "2027-01-02"),
                                          ("Pacific/Honolulu", "2027-01-02T00:01:23Z", "2027-01-01", "2027-01-02"),
                                          ("Asia/Tehran", "2027-01-01T20:31:00Z", "2027-01-02", "2027-01-03"),
                                          ("America/Havana", "2025-03-08T18:00:00Z", "2025-03-08", "2025-03-09")] {
            let zone = TimeZone(identifier: zone)!, now = at(opened), moments = DayTimeline.starts(from: now, in: zone)
            #expect(moments[0] <= now, "the first moment is still to come")
            #expect(moments == moments.sorted() && moments.count == 8)
            #expect(DayTimeline.shown(at: drawn(moments, at: now), now: now, in: zone) == day, "opened at \(opened)")
            let midnight = moments[1], before = midnight.addingTimeInterval(-1)
            #expect(DayTimeline.shown(at: drawn(moments, at: before), now: before, in: zone) == day)
            #expect(DayTimeline.shown(at: drawn(moments, at: midnight), now: midnight, in: zone) == next)
            // Always On: drawn five minutes ahead for the midnight, and for the time until then.
            let ahead = midnight.addingTimeInterval(-300)
            #expect(DayTimeline.shown(at: midnight, now: ahead, in: zone) == next)
            #expect(DayTimeline.shown(at: moments[0], now: ahead, in: zone) == day)
        }
        // Flown from Tehran to Honolulu, and the moments are still Tehran's.
        let tehran = TimeZone(identifier: "Asia/Tehran")!, honolulu = TimeZone(identifier: "Pacific/Honolulu")!
        let now = at("2027-01-01T21:00:00Z"), moments = DayTimeline.starts(from: now, in: tehran)
        #expect(DayTimeline.shown(at: drawn(moments, at: now), now: now, in: tehran) == "2027-01-02")
        #expect(DayTimeline.shown(at: drawn(moments, at: now), now: now, in: honolulu) == "2027-01-01")
        // The tests' fixed day goes before the clock.
        #expect(DayTimeline.shown(at: moments[1], now: now, fixed: "2026-12-18", in: tehran) == "2026-12-18")
    }

    @Test func onlyToday() {
        let now = at("2027-01-01T00:00:00Z")
        #expect(DayTimeline.days(from: now, ahead: 0, in: TimeZone(identifier: "UTC")!) == [.init(date: now, iso: "2027-01-01")])
    }
}
