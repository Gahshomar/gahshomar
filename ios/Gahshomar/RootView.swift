import GahshomarKit
import SwiftUI

/// The iPhone main screen: Persian | Gregorian, the quick month controls, the month grid, then the
/// selected day with its events and what comes next. Today, the pinned dates and "Add to My
/// Calendar" sit in the bottom toolbar; a new event and Settings at the top.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @State private var sheet: Sheet?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var textSize

    enum Sheet: Identifiable {
        case pinned, export, settings
        case editor(YearlyEvent, isNew: Bool)
        var id: String {
            switch self {
            case .pinned: "pinned"
            case .export: "export"
            case .settings: "settings"
            case let .editor(e, _): "editor." + e.id
            }
        }
    }

    /// The tablet layout needs about 800 points: below that (iPad mini upright, half or a third
    /// of the screen in Split View, Slide Over) the phone layout fits better, at any size class.
    static let tabletMinWidth: CGFloat = 800
    @State private var width: CGFloat = 0

    private func isTablet(_ width: CGFloat) -> Bool { sizeClass == .regular && width >= Self.tabletMinWidth }

    var body: some View {
        GeometryReader { geo in
            Group {
                if isTablet(geo.size.width) {
                    TabletView(sheet: $sheet)
                } else {
                    // A narrow switch leaves room for New event and Settings. On an iPhone SE at large
                    // text sizes iOS otherwise hides Settings behind its own "…" menu.
                    phone(narrow: geo.size.width < 360 || (geo.size.width < 400 && textSize >= .xxLarge))
                }
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .pinned: PinnedView()
            case .export: ExportView()
            case .settings: SettingsView()
            case let .editor(e, isNew): EventEditor(event: e, isNew: isNew)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .onReceive(NotificationCenter.default.publisher(for: QuickAction.notification)) { _ in runQuickAction() }
        .onAppear { runQuickAction() }
        .task {
            // The first launch shows the tour once, after the screen has settled.
            guard model.firstLaunch, !model.tourSeen else { return }
            try? await Task.sleep(for: .milliseconds(700))
            model.tourSeen = true
            tour.start()
        }
    }

    private func runQuickAction() {
        guard let a = QuickAction.pending else { return }
        QuickAction.pending = nil
        switch a {
        case .newEvent: sheet = .editor(model.draftEvent(), isNew: true)
        case .today: withAnimation { model.goToday() }
        case .pinned:
            // The tablet layout shows the pinned dates under the month already.
            if !isTablet(width) { sheet = .pinned }
        }
    }

    private func phone(narrow: Bool) -> some View {
        let t = model.t
        return NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 6) {
                    QuickControls()
                    MonthGridView()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .background(Color(.systemBackground))
                DayList(edit: { sheet = .editor($0, isNew: false) })
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar(t, narrow: narrow) }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ t: Strings, narrow: Bool) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            CalendarSwitch(width: narrow ? 170 : 210)
                .tourTip(.calendar, tour, t)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                sheet = .editor(model.draftEvent(), isNew: true)
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel(t.newEvent)
            .accessibilityIdentifier("newEvent")
            .tourTip(.new, tour, t)
            Button {
                sheet = .settings
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel(t.settings)
            .accessibilityIdentifier("settings")
            .tourTip(.settings, tour, t)
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Button(t.today) { withAnimation { model.goToday() } }
                .accessibilityIdentifier("today")
                .tourTip(.today, tour, t, arrow: .bottom)
            Spacer()
            Button {
                sheet = .pinned
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "pin")
                    Text("\(t.pinned) (\(model.fmt.num(model.pins.count)))")
                }
            }
            .accessibilityIdentifier("pinned")
            .tourTip(.pins, tour, t, arrow: .bottom)
            Spacer()
            Button {
                sheet = .export
            } label: {
                Image(systemName: "calendar.badge.plus")
            }
            .accessibilityLabel(t.addToCalendar)
            .accessibilityIdentifier("export")
            .tourTip(.export, tour, t, arrow: .bottom)
        }
    }
}

/// Persian | Gregorian: one tap switches the month grid's calendar.
struct CalendarSwitch: View {
    @Environment(AppModel.self) private var model
    var width: CGFloat = 210

    var body: some View {
        let t = model.t
        Picker(t.persian + " / " + t.gregorian, selection: Binding(
            get: { model.cal },
            set: { c in withAnimation { model.setCalendar(c) } }
        )) {
            Text(t.persian).tag(CalendarKind.persian)
            Text(t.gregorian).tag(CalendarKind.gregorian)
        }
        .pickerStyle(.segmented)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: width)
        .accessibilityIdentifier("calendarSwitch")
    }
}
