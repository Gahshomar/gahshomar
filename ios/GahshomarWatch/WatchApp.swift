import GahshomarKit
import SwiftUI
import WidgetKit

/// The Apple Watch app: today's Persian date with what is coming up, the full coming-up list, and
/// the converter. Events and settings come from the iPhone (WatchSync).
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
            case "convert": NavigationStack { ConvertPage() }
            case "complications": ComplicationGallery(today: model.today)
            case "stack": StackGallery(today: model.today)
            default:
                TabView {
                    NavigationStack { TodayPage() }
                    NavigationStack { ComingUpPage() }
                    NavigationStack { ConvertPage() }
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

/// The converter (the board's "Wheels"): a day on the system's wheels and the same day in the other
/// calendar under them. The button above swaps the calendars and keeps the day. It opens on today.
struct ConvertPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    /// The calendar on the wheels: Persian until the button swaps it, then kept.
    @AppStorage("watchConvertFromGregorian", store: Shared.defaults) private var fromGregorian = false
    @State private var date: DateConverter?
    /// The wheel that the Digital Crown turns, by its identifier.
    @FocusState private var wheelInUse: String?

    var body: some View {
        let f = model.fmt
        let c = date ?? opening
        VStack(spacing: 3) {
            // In the page and not beside the clock, which is on the right in Persian too.
            HStack(spacing: 0) {
                Button {
                    var d = c
                    d.swap()
                    date = d
                    fromGregorian = d.from == .gregorian
                } label: {
                    Label(f.calName(c.from), systemImage: "arrow.left.arrow.right").lineLimit(1)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .fixedSize()
                .accessibilityHint(f.calName(c.from.other))
                .accessibilityIdentifier("swapCalendars")
                Spacer(minLength: 0)
            }
            .scenePadding(.horizontal)
            // Wider than the text, as the names need it: nothing here is near the round corners.
            wheels(f, c).padding(.horizontal, 3)
            VStack(spacing: 0) {
                // The result's calendar is named, though its date stands with the wheels' date: the wheels
                // are in the other calendar and nothing else says which one this is (qa/decisions.yml
                // two-dates-unnamed, its exception).
                Text(f.calName(c.from.other) + f.sep + f.weekday(c.iso)).font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("convertedWeekday")
                Text(f.long(c.iso, c.from.other)).font(.headline)
                    .accessibilityIdentifier("converted")
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .scenePadding(.horizontal)
        }
        // Today again when the app is opened the next time, and after midnight.
        .onChange(of: phase) { _, p in if p == .background { date = nil } }
        .onChange(of: model.today) { _, _ in date = nil }
    }

    private var opening: DateConverter { DateConverter(iso: model.today, from: fromGregorian ? .gregorian : .persian) }

    /// Day, month, year. Tap one, then turn the Digital Crown or slide a finger.
    private func wheels(_ f: Fmt, _ c: DateConverter) -> some View {
        GeometryReader { geo in
            // The month takes what the numbers leave: "Ordibehesht" and "September" are the longest.
            let small = geo.size.width < 176
            HStack(spacing: 3) {
                wheel(f.t.dayLabel, "wheelDay", value(c.day) { $0.setDay($1) }, 1...c.daysInMonth) { f.num($0) }
                    .frame(width: small ? 36 : 44)
                wheel(f.t.monthLabel, "wheelMonth", value(c.month) { $0.setMonth($1) }, 1...12) { f.monthName(c.from, $0) }
                wheel(f.t.yearLabel, "wheelYear", value(c.year) { $0.setYear($1) }, DateConverter.years(c.from)) { f.num($0) }
                    .frame(width: small ? 50 : 58)
            }
        }
        // New wheels for the other calendar, so none turns from the old number to the new one.
        .id(c.from)
    }

    private func value(_ now: Int, _ set: @escaping (inout DateConverter, Int) -> Void) -> Binding<Int> {
        Binding { now } set: { new in
            var d = date ?? opening
            set(&d, new)
            date = d
        }
    }

    private func wheel(_ title: String, _ id: String, _ value: Binding<Int>, _ range: ClosedRange<Int>,
                       _ text: @escaping (Int) -> String) -> some View {
        Picker(title, selection: value) {
            ForEach(range, id: \.self) { n in
                Text(text(n)).lineLimit(1).minimumScaleFactor(0.4).tag(n)
            }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        // A tap alone does not move the crown from one wheel to the next.
        .focused($wheelInUse, equals: id)
        .simultaneousGesture(TapGesture().onEnded { wheelInUse = id })
        .accessibilityIdentifier(id)
    }
}
