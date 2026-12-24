import GahshomarKit
import SwiftUI
import WidgetKit

/// The Apple Watch app: today's Persian date with what is coming up, the full coming-up list, and
/// the month (the Digital Crown changes it; the title opens the 12 months, where the crown changes
/// the year). Events and settings come from the iPhone (WatchSync).
@main
struct GahshomarWatchApp: App {
    @State private var sync = WatchSync()
    @State private var model = GahshomarWatchApp.makeModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environment(model)
                // New data from the iPhone updates the screen in place, keeping the page and month.
                // Also at the start: the data may arrive before the first screen does.
                .onChange(of: sync.revision, initial: true) { _, _ in model.reload() }
        }
        // A new day after midnight (the app can stay suspended overnight).
        .onChange(of: phase) { _, p in if p == .active { model.refreshToday() } }
    }

    /// Launch arguments are for the UI tests and screenshots, read once at launch.
    static func makeModel() -> AppModel {
        let d = UserDefaults.standard
        if d.bool(forKey: "GahshomarReset") { Shared.defaults.removePersistentDomain(forName: Shared.appGroup) }
        let store = DefaultsStore(Shared.defaults)
        if d.bool(forKey: "GahshomarDemo") { Demo.seed(store, lang: AppLang.detect(Locale.preferredLanguages).lang) }
        let today = d.string(forKey: "GahshomarToday")
        return AppModel(store: store, languages: Locale.preferredLanguages, clock: today.map { t in { t } } ?? AppModel.localToday)
    }
}

struct WatchRoot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let page = UserDefaults.standard.string(forKey: "GahshomarPage") // screenshots
        Group {
            switch page {
            case "coming": NavigationStack { ComingUpPage() }
            case "month": NavigationStack { MonthPage() }
            case "months": NavigationStack { MonthPage(startWithMonths: true) }
            case "complications": ComplicationGallery(today: model.today)
            default:
                TabView {
                    NavigationStack { TodayPage() }
                    NavigationStack { ComingUpPage() }
                    NavigationStack { MonthPage() }
                }
                .tabViewStyle(.verticalPage)
            }
        }
        .environment(\.layoutDirection, model.prefs.lang.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, model.prefs.lang.locale)
    }
}

@MainActor private func glance(_ model: AppModel) -> GlanceData {
    _ = model.revision // redraw when the iPhone sends new data
    return GlanceData(store: DefaultsStore(Shared.defaults), languages: Locale.preferredLanguages)
}

// The pages have no navigation title: in Persian the system sets it right under the clock, and the
// tall letters of گاه‌شمار run into the time.

struct TodayPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let f = model.fmt, t = model.t
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(f.weekday(model.today)).font(.headline).foregroundStyle(.secondary)
                Text(f.long(model.today, .persian)).font(.title2.weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
                Text(model.prefs.lang == .fa ? "پیش رو" : "Coming up").font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary).padding(.top, 10)
                ForEach(glance(model).upcoming(from: model.today, count: 2)) { WatchRow(item: $0) }
                if glance(model).upcoming(from: model.today, count: 1).isEmpty { Text(t.noUpcoming).font(.footnote) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The system's margin: clear of the rounded corners and the scroll indicator.
            .scenePadding(.horizontal)
        }
        .accessibilityIdentifier("watchToday")
    }
}

struct ComingUpPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section(model.prefs.lang == .fa ? "پیش رو" : "Coming up") {
                ForEach(glance(model).upcoming(from: model.today, count: 12)) { WatchRow(item: $0) }
            }
        }
        .accessibilityIdentifier("watchComing")
    }
}

struct WatchRow: View {
    let item: GlanceData.Upcoming

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(item.kind == .event ? Color.orange : Color.purple).frame(width: 4)
            // Both wrap as far as they need: a name or a count is never cut.
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title).font(.headline)
                Text(item.when).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 4)
    }
}

/// The month. The Digital Crown steps through the months; the title opens the 12 months.
struct MonthPage: View {
    @Environment(AppModel.self) private var model
    @State var startWithMonths = false
    @State private var crown = 0.0
    @State private var showMonths = false

    var body: some View {
        let f = model.fmt, m = model.month
        VStack(spacing: 2) {
            // The title sits in the page, not the toolbar: next to the clock a month name runs into the time.
            Button {
                withAnimation { showMonths.toggle() }
            } label: {
                HStack(spacing: 3) {
                    Text(showMonths ? f.num(Int(m.year)) : f.monthTitle(m)).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: showMonths ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .scenePadding(.horizontal)
            .accessibilityIdentifier("monthButton")
            if showMonths { months(f, m) } else { days(f) }
            // Stock buttons in their smallest size, on one line ("Gregorian"), so that a month of six
            // weeks fits above them on the smallest watch.
            HStack(spacing: 4) {
                Button { withAnimation { model.goToday(); showMonths = false } } label: { bottomLabel(model.t.today) }
                    .accessibilityIdentifier("today")
                Button {
                    withAnimation { model.setCalendar(model.cal == .persian ? .gregorian : .persian) }
                } label: { bottomLabel(model.cal == .persian ? model.t.gregorian : model.t.persian) }
                    .accessibilityIdentifier("calendarToggle")
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .focusable()
        .digitalCrownRotation($crown, from: -1000, through: 1000, by: 1, sensitivity: .low, isContinuous: true)
        .onChange(of: crown) { old, new in
            let step = Int(new.rounded()) - Int(old.rounded())
            guard step != 0 else { return }
            withAnimation {
                if showMonths { model.setYear(Int(model.month.year) + step) }
                else if step > 0 { model.nextMonth() } else { model.previousMonth() }
            }
        }
        .onAppear { if startWithMonths { showMonths = true } }
    }

    private func bottomLabel(_ title: String) -> some View {
        Text(title).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
    }

    /// The days fill whatever height is left between the title and the buttons, so the page fits
    /// the smallest watch (40 mm) without running up under the clock.
    private func days(_ f: Fmt) -> some View {
        let g = model.grid
        let rows = CGFloat(max(g.days.count / 7, 1))
        return GeometryReader { geo in
            let rowH = max(10, (geo.size.height - 12) / rows)
            let dot = min(20, rowH - 1)
            dayGrid(f, g, rowH: rowH, circle: dot)
        }
    }

    private func dayGrid(_ f: Fmt, _ g: MonthGrid, rowH: CGFloat, circle: CGFloat) -> some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(g.weekdays.enumerated()), id: \.offset) { _, w in
                    Text(f.weekdayName(w, short: true).prefix(1)).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<(g.days.count / 7), id: \.self) { r in
                GridRow {
                    ForEach(g.days[(r * 7)..<(r * 7 + 7)], id: \.date) { d in
                        ZStack(alignment: .bottom) {
                            Text(f.num(Int(d.dayOfMonth)))
                                .font(.system(size: min(13, circle * 0.68), weight: d.isToday ? .bold : .regular))
                                .foregroundStyle(d.isToday ? Color.white : d.inMonth ? Color.primary : Color.secondary.opacity(0.5))
                                .frame(width: circle, height: circle)
                                .background { if d.isToday { Circle().fill(Color.accentColor) } }
                                .frame(maxHeight: .infinity, alignment: .top)
                            if d.inMonth && (d.hasEvents || d.hasOccasions) {
                                Circle().fill(d.hasEvents ? Color.orange : Color.purple).frame(width: 3, height: 3)
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: rowH)
                    }
                }
            }
        }
    }

    private func months(_ f: Fmt, _ m: Month) -> some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(1...3, id: \.self) { col in
                        let n = row * 3 + col
                        Button {
                            withAnimation { model.setMonth(n); showMonths = false }
                        } label: {
                            Text(f.monthName(m.calendar, n)).font(.system(size: 12, weight: n == Int(m.month) ? .semibold : .regular))
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity).frame(minHeight: 16, maxHeight: 26)
                                .background(Capsule().fill(n == Int(m.month) ? Color.accentColor : Color.white.opacity(0.15)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("month-\(n)")
                    }
                }
            }
        }
    }
}
