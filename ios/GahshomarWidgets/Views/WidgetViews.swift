import GahshomarKit
import SwiftUI
import WidgetKit

// The widgets' views, also compiled into the app for its widget gallery (UI test screenshots).

struct DayEntry: TimelineEntry {
    let date: Date
    /// That day as ISO text.
    let iso: String
}

/// One entry per day, switching at each local midnight.
struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { entry(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(entry(Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        var entries = [entry(Date())]
        for i in 1...7 {
            if let d = cal.date(byAdding: .day, value: i, to: start) { entries.append(entry(d)) }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    func entry(_ d: Date) -> DayEntry {
        let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: d)
        return DayEntry(date: d, iso: String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!))
    }
}


// MARK: today and coming up (small, medium)


struct BigDate: View {
    let data: GlanceData
    let iso: String
    var size: CGFloat = 44

    var body: some View {
        let f = data.fmt
        let p = (try? ymdOf(iso: iso, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        VStack(alignment: .leading, spacing: 0) {
            Text(f.weekday(iso)).font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                .textCase(data.lang == .en ? .uppercase : nil)
            Text(f.num(Int(p.day))).font(.system(size: size, weight: .regular)).minimumScaleFactor(0.6).lineLimit(1)
            Text(f.monthName(.persian, Int(p.month)) + " " + f.num(Int(p.year)))
                .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

struct UpcomingList: View {
    let items: [GlanceData.Upcoming]
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 6) {
            ForEach(items) { u in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(u.kind == .event ? Color.orange : Color.purple)
                        .frame(width: 3)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(u.title).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(u.when).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct TodayView: View {
    let entry: DayEntry
    let family: WidgetFamily

    var body: some View {
        let data = GlanceData()
        let t = data.lang.strings
        Group {
            if family == .systemMedium {
                HStack(alignment: .top, spacing: 14) {
                    BigDate(data: data, iso: entry.iso, size: 46)
                        .frame(width: 100, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(data.lang == .fa ? "پیش رو" : "Coming up").font(.caption).foregroundStyle(.secondary)
                        UpcomingList(items: data.upcoming(from: entry.iso, count: 3), compact: true)
                        if data.upcoming(from: entry.iso, count: 1).isEmpty { Text(t.noUpcoming).font(.caption) }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    BigDate(data: data, iso: entry.iso)
                    Spacer(minLength: 0)
                    UpcomingList(items: data.upcoming(from: entry.iso, count: 1), compact: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

// MARK: month (large)


struct MonthView: View {
    let entry: DayEntry

    var body: some View {
        let data = GlanceData(), f = data.fmt
        let m = try? monthOf(calendar: .persian, iso: entry.iso)
        let g = m.flatMap { try? data.book.monthGrid(month: $0, weekStart: data.weekStart, today: entry.iso, occasions: data.occasions) }
        VStack(alignment: .leading, spacing: 6) {
            if let m, let g {
                HStack {
                    Text(f.monthTitle(m)).font(.headline).foregroundStyle(Color.accentColor)
                    Spacer()
                    Text(f.weekday(entry.iso) + " " + f.long(entry.iso, .persian)).font(.caption).foregroundStyle(.secondary)
                }
                Grid(horizontalSpacing: 0, verticalSpacing: 2) {
                    GridRow {
                        ForEach(Array(g.weekdays.enumerated()), id: \.offset) { _, d in
                            Text(f.weekdayName(d, short: true)).font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(0..<(g.days.count / 7), id: \.self) { r in
                        GridRow {
                            ForEach(g.days[(r * 7)..<(r * 7 + 7)], id: \.date) { d in
                                VStack(spacing: 1) {
                                    Text(f.num(Int(d.dayOfMonth)))
                                        .font(.system(size: 13, weight: d.isToday ? .bold : .regular))
                                        .foregroundStyle(d.isToday ? Color.white : (d.inMonth ? Color.primary : Color.secondary.opacity(0.5)))
                                        .frame(width: 24, height: 24)
                                        .background { if d.isToday { Circle().fill(Color.accentColor) } }
                                    HStack(spacing: 2) {
                                        if d.hasEvents && d.inMonth { Circle().fill(.orange).frame(width: 3, height: 3) }
                                        if d.hasOccasions && d.inMonth { Circle().fill(.purple).frame(width: 3, height: 3) }
                                    }
                                    .frame(height: 3)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                Divider()
                UpcomingList(items: data.upcoming(from: entry.iso, count: 3), compact: true)
                Spacer(minLength: 0)
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

// MARK: Lock Screen


struct LockView: View {
    let entry: DayEntry
    let family: WidgetFamily

    var body: some View {
        let data = GlanceData(), f = data.fmt
        let p = (try? ymdOf(iso: entry.iso, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        Group {
            switch family {
            case .accessoryInline:
                Text(f.long(entry.iso, .persian))
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: -2) {
                        Text(f.num(Int(p.day))).font(.title2.weight(.semibold))
                        Text(f.monthName(.persian, Int(p.month))).font(.system(size: 10, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(4)
                }
            default:
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.weekday(entry.iso) + " " + f.long(entry.iso, .persian)).font(.headline).widgetAccentable()
                    ForEach(data.upcoming(from: entry.iso, count: 2)) { u in
                        Text("• " + u.title + " · " + u.when).font(.caption).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}
