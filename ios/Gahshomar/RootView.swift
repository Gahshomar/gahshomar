import GahshomarKit
import SwiftUI

/// The iPhone's two tabs. Calendar: the top bar, the quick month controls, the month grid, then the
/// selected day with its events and what comes next. Pinned: the same grid, where a tap pins a day,
/// and the pinned dates under it. An iPad gets TabletView instead.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    /// Only for the UI test of the search; nil for everyone else.
    @Environment(SearchProbe.self) private var searchProbe: SearchProbe?
    @State private var sheet: Sheet?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var tab = PhoneTab.calendar
    @State private var quietTour = Tour()

    enum Sheet: Identifiable {
        case export, settings
        case editor(YearlyEvent, isNew: Bool)
        var id: String {
            switch self {
            case .export: "export"
            case .settings: "settings"
            case let .editor(e, _): "editor." + e.id
            }
        }
    }

    /// The side column comes from 720 points (iPad mini upright). Below that (part of the screen in
    /// Split View, Slide Over, a foldable iPhone upright) it is the phone layout, by width and not by
    /// size class; its column is at most 640 points wide, centred.
    static let tabletMinWidth: CGFloat = 720
    static let phoneMaxWidth: CGFloat = 640
    @State private var width: CGFloat = 0

    private func isTablet(_ width: CGFloat) -> Bool { width >= Self.tabletMinWidth }

    var body: some View {
        GeometryReader { geo in
            Group {
                if isTablet(geo.size.width) {
                    TabletView(sheet: $sheet)
                } else {
                    phone
                }
            }
        }
        // VoiceOver reads only the tour while it runs.
        .accessibilityHidden(voiceOver && tour.step != nil)
        .overlay { TourOverlay(t: model.t) }
        .sheet(item: $sheet) { s in
            Group {
                switch s {
                case .export: ExportView()
                case .settings: SettingsView()
                case let .editor(e, isNew):
                    EventEditor(event: e, isNew: isNew)
                        .overlay(alignment: .bottom) {
                            if let searchProbe { SearchProbeLine(probe: searchProbe) }
                        }
                }
            }
            .inLanguage(model.prefs.lang)
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .onReceive(NotificationCenter.default.publisher(for: QuickAction.notification)) { _ in runQuickAction() }
        .onAppear { runQuickAction() }
        .onContinueUserActivity(Spotlight.activityType) { a in
            guard let date = Spotlight.date(of: a) else { return }
            // An event being written stays open.
            if case .editor = sheet {} else { sheet = nil }
            tab = .calendar
            model.select(date)
        }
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
        }
    }

    /// Two tabs, Calendar and Pinned, with the same bar, quick controls and month grid on top.
    private var phone: some View {
        let t = model.t
        return TabView(selection: $tab) {
            VStack(spacing: 0) {
                VStack(spacing: 6) {
                    TopBar(sheet: $sheet)
                    QuickControls()
                    MonthGridView()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .phoneColumn()
                .background(Color(.systemBackground))
                DayList(edit: { sheet = .editor($0, isNew: false) })
                    .phoneColumn()
            }
            .background(Color(.systemGroupedBackground))
            .tabItem { Label(t.calendarTab, systemImage: "calendar") }
            .tag(PhoneTab.calendar)

            PinnedView(sheet: $sheet, realTour: tour)
                .modifier(TabBarBackground())
                // The tour points at the Calendar tab's controls, not at the same ones here.
                .environment(quietTour)
                .tabItem { Label(t.pinned, systemImage: "pin") }
                .tag(PhoneTab.pinned)
        }
        // Keeps the tabs at the bottom in a narrow iPad window too, where they would cover the bar.
        .environment(\.horizontalSizeClass, .compact)
        .onAppear { tour.inMenu = true }
        .onDisappear { tour.inMenu = false }
        .onChange(of: tour.step) { _, s in if let s { tab = s == .pins ? .pinned : .calendar } }
    }
}

/// Before iOS 26 the tab bar shows its background only over SwiftUI's own lists; the pinned dates are a
/// UIKit table, and would be read through the tabs.
private struct TabBarBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content } else { content.toolbarBackground(.visible, for: .tabBar) }
    }
}

enum PhoneTab { case calendar, pinned }

extension View {
    /// The phone layout's column in a wider window: in the middle, its background from edge to edge.
    func phoneColumn() -> some View {
        frame(maxWidth: RootView.phoneMaxWidth).frame(maxWidth: .infinity)
    }
}

/// The top row of both iPhone tabs: Persian | Gregorian, Today, New event and the ⋯ menu. A row of
/// its own, not a toolbar: on an iPhone SE at large text sizes a toolbar hides what does not fit.
struct TopBar: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Binding var sheet: RootView.Sheet?

    var body: some View {
        let t = model.t
        HStack(spacing: 6) {
            CalendarSwitch(width: nil)
                .tourTarget(.calendar, tour)
            Button { withAnimation { model.goToday() } } label: {
                Text(t.today).lineLimit(1).fixedSize().frame(minHeight: 40).padding(.horizontal, 6)
            }
            .accessibilityIdentifier("today")
            .tourTarget(.today, tour)
            Button {
                sheet = .editor(model.draftEvent(), isNew: true)
            } label: {
                Image(systemName: "plus").font(.title3).frame(width: 36, height: 40)
            }
            .accessibilityLabel(t.newEvent)
            .accessibilityIdentifier("newEvent")
            .tourTarget(.new, tour)
            Menu {
                Button { sheet = .export } label: { Label(t.addToCalendar + "…", systemImage: "calendar.badge.plus") }
                    .accessibilityIdentifier("export")
                Button { sheet = .settings } label: { Label(t.settings, systemImage: "gearshape") }
                    .accessibilityIdentifier("settings")
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3).frame(width: 36, height: 40)
            }
            .accessibilityLabel(t.more)
            .accessibilityIdentifier("more")
            // Both things the menu holds have a step.
            .tourTarget(.export, tour)
            .tourTarget(.settings, tour)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(height: 44)
        .modifier(ClearOfWindowControls())
    }
}

/// In an iPadOS 26 window the close and resize buttons sit in the top corner; a toolbar moves aside
/// by itself, a row of our own has to be told.
private struct ClearOfWindowControls: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad {
            content.containerCornerOffset(.horizontal, sizeToFit: true)
        } else {
            content
        }
    }
}

/// Persian | Gregorian: one tap switches the month grid's calendar.
struct CalendarSwitch: View {
    @Environment(AppModel.self) private var model
    /// nil: as wide as there is room.
    var width: CGFloat? = 210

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
