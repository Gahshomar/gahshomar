import GahshomarKit
import SwiftUI
import AppIntents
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
        // One entry for today and a new timeline at midnight, which is also when the Control
        // Center control (which has no timeline of its own) is told to show the new day.
        let midnight = cal.date(byAdding: .day, value: 1, to: start) ?? Date().addingTimeInterval(86_400)
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadAllControls() }
        completion(Timeline(entries: [entry(Date())], policy: .after(midnight)))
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
                .widgetAccentable() // the accent part in the Tinted and Clear appearances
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
        let data = GlanceData(), f = data.fmt, t = data.lang.strings
        let state = WidgetMonth.load(DefaultsStore(Shared.defaults), today: entry.iso)
        let m = state.value
        VStack(alignment: .leading, spacing: 6) {
            if let m {
                HStack(spacing: 6) {
                    let title = HStack(spacing: 4) {
                        Text(state.mode == .days ? f.monthTitle(m) : f.num(Int(m.year)))
                        Image(systemName: state.mode == .days ? "chevron.down" : "chevron.up").font(.caption.weight(.bold))
                    }
                    .font(.headline).foregroundStyle(Color.accentColor).lineLimit(1)
                    // The title shows the 12 months; tapped again, it goes back to the month.
                    if state.mode == .days {
                        Button(intent: WidgetMonthsIntent()) { title }.buttonStyle(.plain)
                    } else {
                        Button(intent: WidgetPickMonthIntent(Int(m.month))) { title }.buttonStyle(.plain)
                    }
                    Spacer(minLength: 4)
                    round("chevron.backward", WidgetStepIntent(-1))
                    round("chevron.forward", WidgetStepIntent(1))
                    Button(intent: WidgetTodayIntent()) {
                        Text(t.today).font(.caption.weight(.semibold)).padding(.horizontal, 10).frame(height: 26)
                            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                }
                HStack(spacing: 8) {
                    Text(f.weekday(entry.iso) + " " + f.long(entry.iso, .persian))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                        calButton(t.persian, persian: true, on: state.persian)
                        calButton(t.gregorian, persian: false, on: !state.persian)
                    }
                    .padding(2)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                }
                Group {
                    if state.mode == .days { days(data, m) } else { months(data, m) }
                }
                .frame(height: 160, alignment: .top)
                Divider()
                UpcomingList(items: data.upcoming(from: entry.iso, count: 3), compact: true)
                Spacer(minLength: 0)
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }

    private func round(_ symbol: String, _ intent: some AppIntent) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol).font(.caption.weight(.bold)).frame(width: 26, height: 26)
                .background(Circle().fill(Color.accentColor.opacity(0.15)))
        }
        .buttonStyle(.plain).foregroundStyle(Color.accentColor)
    }

    private func calButton(_ title: String, persian: Bool, on: Bool) -> some View {
        Button(intent: WidgetCalendarIntent(persian: persian)) {
            Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                .padding(.horizontal, 8).frame(height: 18)
                .background(Capsule().fill(on ? Color.accentColor : Color.clear))
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func days(_ data: GlanceData, _ m: Month) -> some View {
        let f = data.fmt
        let g = try? data.book.monthGrid(month: m, weekStart: data.weekStart, today: entry.iso, occasions: data.occasions)
        return Grid(horizontalSpacing: 0, verticalSpacing: 1) {
            if let g {
                GridRow {
                    ForEach(Array(g.weekdays.enumerated()), id: \.offset) { _, d in
                        Text(f.weekdayName(d, short: true)).font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                    }
                }
                ForEach(0..<(g.days.count / 7), id: \.self) { r in
                    GridRow {
                        ForEach(g.days[(r * 7)..<(r * 7 + 7)], id: \.date) { d in
                            ZStack(alignment: .bottom) {
                                Text(f.num(Int(d.dayOfMonth)))
                                    .font(.system(size: 13, weight: d.isToday ? .bold : .regular))
                                    .foregroundStyle(d.isToday ? Color.white : (d.inMonth ? Color.primary : Color.secondary.opacity(0.5)))
                                    .frame(width: 22, height: 22)
                                    .background { if d.isToday { Circle().fill(Color.accentColor) } }
                                    .frame(maxHeight: .infinity, alignment: .top)
                                HStack(spacing: 2) {
                                    if d.hasEvents && d.inMonth { Circle().fill(.orange).frame(width: 3, height: 3) }
                                    if d.hasOccasions && d.inMonth { Circle().fill(.purple).frame(width: 3, height: 3) }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: g.days.count > 35 ? 21 : 25)
                        }
                    }
                }
            }
        }
    }

    private func months(_ data: GlanceData, _ m: Month) -> some View {
        let f = data.fmt
        return Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(1...3, id: \.self) { col in
                        let n = row * 3 + col
                        Button(intent: WidgetPickMonthIntent(n)) {
                            Text(f.monthName(m.calendar, n)).font(.system(size: 13, weight: n == Int(m.month) ? .semibold : .regular))
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity).frame(height: 34)
                                .background(Capsule().fill(n == Int(m.month) ? Color.accentColor : Color.secondary.opacity(0.15)))
                                .foregroundStyle(n == Int(m.month) ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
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
                // "Friday 27 Azar", then what comes next: "In 3 days: Yalda night".
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.weekday(entry.iso) + " " + f.dayMonth(entry.iso, .persian)).font(.headline).widgetAccentable()
                    ForEach(data.upcoming(from: entry.iso, count: 2)) { u in
                        Text(relative(u, data) + ": " + u.title).font(.caption).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

private func relative(_ u: GlanceData.Upcoming, _ data: GlanceData) -> String {
    let t = data.lang.strings
    let s = u.days == 0 ? t.todayW : u.days == 1 ? t.tomorrow : t.inDays(data.fmt.days(u.days))
    return s.prefix(1).uppercased() + s.dropFirst()
}

/// Lock Screen circle: days until the next event or occasion ("3 days to Yalda").
struct CountdownView: View {
    let entry: DayEntry

    var body: some View {
        let data = GlanceData(), f = data.fmt
        ZStack {
            AccessoryWidgetBackground()
            // A countdown to the next one however far (up to a year), not only Coming up's 60 days.
            if let u = data.upcoming(from: entry.iso, count: 1, days: 366).first {
                VStack(spacing: -1) {
                    Text(u.title).font(.system(size: 9, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        .textCase(data.lang == .en ? .uppercase : nil)
                    Text(f.num(u.days)).font(.title3.weight(.bold)).widgetAccentable()
                    Text(data.lang == .fa ? "روز" : (u.days == 1 ? "DAY" : "DAYS")).font(.system(size: 9, weight: .medium))
                }
                .padding(5)
            } else {
                Image(systemName: "calendar")
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}
