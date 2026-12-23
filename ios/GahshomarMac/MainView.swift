import AppKit
import GahshomarKit
import SwiftUI

enum Layout {
    /// From this width the pinned dates get a pane of their own, between the month and the day.
    static let threePanes: CGFloat = 1280
    static let calendarMin: CGFloat = 500
    static let pinnedMin: CGFloat = 480
    static let dayMin: CGFloat = 280
    static let dayMax: CGFloat = 420
    static let minWindowWidth: CGFloat = 800
}

/// The main window, like Calendar's: the controls in the toolbar, the month, the pinned dates under
/// it (or in a pane of their own on a wide window), and the selected day at the trailing side. The
/// panes' widths follow the dividers and are remembered.
struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(WindowState.self) private var ui
    @Environment(\.scenePhase) private var phase
    @AppStorage("mac.dayWidth") private var dayWidth: Double = 300
    @AppStorage("mac.calendarWidth") private var calendarWidth: Double = 560

    var body: some View {
        @Bindable var ui = ui
        let t = model.t
        GeometryReader { geo in
            let total = geo.size.width
            if total >= Layout.threePanes {
                // Every pane keeps its minimum width; the day column gives way first.
                let dayHi = max(Layout.dayMin, min(Layout.dayMax, total - Layout.calendarMin - Layout.pinnedMin - 2))
                let day = clamp(dayWidth, Layout.dayMin, dayHi)
                let calHi = max(Layout.calendarMin, total - day - Layout.pinnedMin - 2)
                let cal = clamp(calendarWidth, Layout.calendarMin, calHi)
                HStack(spacing: 0) {
                    MonthGrid()
                        .frame(width: cal)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("calendarPane")
                    PaneDivider(width: $calendarWidth, start: cal, range: Layout.calendarMin...calHi, grows: .trailing)
                    PinnedTable()
                        .frame(maxWidth: .infinity)
                    PaneDivider(width: $dayWidth, start: day, range: Layout.dayMin...dayHi, grows: .leading)
                    DayColumn()
                        .frame(width: day)
                }
            } else {
                let dayHi = max(Layout.dayMin, min(Layout.dayMax, total - Layout.calendarMin - 1))
                let day = clamp(dayWidth, Layout.dayMin, dayHi)
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        MonthGrid()
                        Divider()
                        PinnedTable()
                            .frame(height: clamp(geo.size.height * 0.42, 190, 360))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("calendarPane")
                    PaneDivider(width: $dayWidth, start: day, range: Layout.dayMin...dayHi, grows: .leading)
                    DayColumn()
                        .frame(width: day)
                }
            }
        }
        .frame(minWidth: Layout.minWindowWidth - 20, minHeight: 520)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                CalendarSwitch()
                    .tourTip(.calendar, tour, t)
                MonthYearControls()
                NavButtons()
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    ui.sheet = .editor(model.draftEvent(), isNew: true)
                } label: {
                    Image(systemName: "plus")
                }
                .help(t.newEvent)
                .accessibilityLabel(t.newEvent)
                .accessibilityIdentifier("newEvent")
            }
        }
        .navigationTitle(t.app)
        .sheet(item: $ui.sheet) { s in
            Group {
                switch s {
                case let .editor(e, isNew): EventEditor(event: e, isNew: isNew)
                case .export: ExportSheet()
                }
            }
            .environment(\.layoutDirection, model.prefs.lang.isRTL ? .rightToLeft : .leftToRight)
            .environment(\.locale, model.prefs.lang.locale)
        }
        .onAppear {
            if model.firstLaunch && !model.tourSeen {
                model.tourSeen = true
                Task {
                    try? await Task.sleep(for: .milliseconds(700))
                    tour.start()
                }
            }
        }
        .onChange(of: phase) { _, p in if p == .active { model.refreshToday() } }
        .onContinueUserActivity(Spotlight.activityType) { a in
            if let date = Spotlight.date(of: a) { model.select(date) }
        }
    }

    private func clamp(_ v: Double, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        min(max(CGFloat(v), lo), max(lo, hi))
    }
}

/// A split-view divider: a hairline with a wider grab area and the resize cursor. Dragging sets
/// `width` (remembered by the caller) within `range`.
struct PaneDivider: View {
    @Binding var width: Double
    let start: CGFloat
    let range: ClosedRange<CGFloat>
    /// The direction a drag widens the pane: `.trailing` for a pane before the divider, `.leading`
    /// for one after it.
    let grows: HorizontalEdge
    @State private var dragStart: CGFloat?
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: 1)
            .padding(.horizontal, 3)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { v in
                        if dragStart == nil { dragStart = start }
                        // Global coordinates run left to right in either direction.
                        var dx = v.translation.width
                        if direction == .rightToLeft { dx = -dx }
                        if grows == .leading { dx = -dx }
                        width = Double(min(max(dragStart! + dx, range.lowerBound), range.upperBound))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .padding(.horizontal, -3)
            .accessibilityHidden(true)
    }
}
