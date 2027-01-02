import GahshomarKit
import SwiftUI
import AppIntents
import WidgetKit
import os

// The widgets' views, also compiled into the app for its widget gallery (UI test screenshots),
// and shared by the iPhone and Mac widgets.

struct DayEntry: TimelineEntry {
    let date: Date
    /// That day as ISO text.
    let iso: String
}

/// Today and the next seven days, each from its local midnight (DayTimeline), so that a widget
/// the system reloads late does not keep yesterday's date.
struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { entry(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(entry(Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let days = DayTimeline.days()
        // Only the day: shows in the device's log when iOS asked, and for testMidnight which way the control turned.
        Logger(subsystem: "org.gahshomar.Gahshomar", category: "midnight").notice("timeline \(days[0].iso, privacy: .public)")
        // A new timeline at midnight all the same. On the iPhone and iPad a few times more that night: that is
        // also when the Control Center control (which has no timeline of its own) is told to show the new day.
        #if os(iOS)
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadAllControls() }
        let again = DayTimeline.nextReload()
        #else
        let again = days[1].date // the Mac has no control, and its widgets have the whole week already
        #endif
        completion(Timeline(entries: days.map { DayEntry(date: $0.date, iso: $0.iso) }, policy: .after(again)))
    }

    func entry(_ d: Date) -> DayEntry {
        let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: d)
        return DayEntry(date: d, iso: String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!))
    }
}


// MARK: today and coming up (medium)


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

    var body: some View {
        let data = GlanceData()
        let t = data.lang.strings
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

/// The Home Screen and desktop widget at 4 x 2 and 4 x 4 (SmallView is the 2 x 2 one).
struct HomeView: View {
    let entry: DayEntry
    let family: WidgetFamily

    var body: some View {
        if family == .systemLarge { MonthView(entry: entry) } else { TodayView(entry: entry) }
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
                    // The tapped day, or today, in both calendars (qa/decisions.yml selected-day-both-calendars).
                    let shown = state.day ?? entry.iso
                    VStack(alignment: .leading, spacing: 0) {
                        Text(f.weekday(shown) + " " + f.long(shown, .persian)).fontWeight(.semibold)
                        Text(f.long(shown, .gregorian)).foregroundStyle(.secondary)
                    }
                    .font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                        calButton(t.persian, persian: true, on: state.persian)
                        calButton(t.gregorian, persian: false, on: !state.persian)
                    }
                    .padding(2)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                }
                Group {
                    if state.mode == .days { days(data, m, tapped: state.day) } else { months(data, m) }
                }
                .frame(height: 146, alignment: .top)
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

    private func days(_ data: GlanceData, _ m: Month, tapped: String?) -> some View {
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
                            // A tap shows the day's two dates above; the whole cell takes it.
                            Button(intent: WidgetDayIntent(d.date)) {
                                ZStack(alignment: .bottom) {
                                    Text(f.num(Int(d.dayOfMonth)))
                                        .font(.system(size: 13, weight: d.isToday ? .bold : .regular))
                                        .foregroundStyle(d.isToday ? Color.white : (d.inMonth ? Color.primary : Color.secondary.opacity(0.5)))
                                        .frame(width: 22, height: 22)
                                        .background {
                                            if d.isToday {
                                                Circle().fill(Color.accentColor)
                                            } else if d.date == tapped {
                                                Circle().fill(Color.accentColor.opacity(0.25))
                                            }
                                        }
                                        .frame(maxHeight: .infinity, alignment: .top)
                                    HStack(spacing: 2) {
                                        if d.hasEvents && d.inMonth { Circle().fill(.orange).frame(width: 3, height: 3) }
                                        if d.hasOccasions && d.inMonth { Circle().fill(.purple).frame(width: 3, height: 3) }
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: g.days.count > 35 ? 21 : 25)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(f.weekday(d.date) + " " + f.long(d.date, .persian))
                            .accessibilityIdentifier("widgetDay-" + d.date)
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
                                .frame(maxWidth: .infinity).frame(height: 31)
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
    /// Whether the iPhone's own screens, not the app's, run from right to left.
    var systemRTL = LockLine.systemIsRTL

    var body: some View {
        let data = GlanceData(), f = data.fmt
        let p = (try? ymdOf(iso: entry.iso, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        Group {
            switch family {
            case .accessoryInline:
                // Beside the system's own short date: "Thu 21 | 31 Ordibehesht 1405".
                Text(verbatim: LockLine.text(f.long(entry.iso, .persian), rtl: data.lang.isRTL, systemRTL: systemRTL))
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
                // "Friday" over "27 Azar 1405": only the Persian date (glance-persian-only).
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.weekday(entry.iso)).font(.headline).widgetAccentable()
                    Text(f.long(entry.iso, .persian)).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}
