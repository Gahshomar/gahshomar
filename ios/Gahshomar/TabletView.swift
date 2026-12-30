import GahshomarKit
import SwiftUI
import UIKit

/// iPad (and any wide window): quick controls in one row, the month grid with event names in the
/// cells, the pinned dates as a table under it, and a side column with the selected day, what is
/// coming up, New Yearly Event and Add to My Calendar. Drag the divider to resize the side column;
/// the width is remembered.
///
/// From 1280 points wide (a 13-inch iPad in landscape, or a wide Stage Manager window) the pinned
/// dates get a pane of their own, full height, between the calendar and the side column: three
/// panes, each divider draggable and remembered (calendar at least 420 points, pinned dates 540,
/// side column 300). The month keeps the row height it has in two panes.
struct TabletView: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Binding var sheet: RootView.Sheet?
    @AppStorage("sideColumnWidth") private var sideWidth: Double = 320
    @AppStorage("calendarPaneWidth") private var calendarWidth: Double = 420
    @AppStorage("sidePaneWidth") private var sidePaneWidth: Double = 300
    @State private var dragStart: Double?
    @Environment(\.layoutDirection) private var direction

    static let threePaneMinWidth: CGFloat = 1280
    private static let rowHeight: CGFloat = 66

    var body: some View {
        let t = model.t
        NavigationStack {
            GeometryReader { geo in
                if geo.size.width >= Self.threePaneMinWidth {
                    threePanes(total: geo.size.width)
                } else {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            TabletControls()
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                            TabletGrid()
                            PinnedTable()
                                .frame(height: min(max(geo.size.height * 0.28, 150), 260))
                        }
                        .frame(maxWidth: .infinity)
                        divider(total: geo.size.width)
                        side.frame(width: clampedWidth(geo.size.width))
                    }
                }
            }
            .background(Color(.systemBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { sheet = .editor(model.draftEvent(), isNew: true) } label: { Image(systemName: "plus") }
                        .accessibilityLabel(t.newEvent)
                        .accessibilityIdentifier("newEvent")
                    Button { sheet = .settings } label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityLabel(t.settings)
                        .accessibilityIdentifier("settings")
                        .tourTarget(.settings, tour)
                }
            }
        }
        .id(model.prefs.lang) // a bar keeps the direction it was made with (GahshomarApp.turnBars)
    }

    private var side: some View {
        SideColumn(edit: { sheet = .editor($0, isNew: false) },
                   newEvent: { sheet = .editor(model.draftEvent(), isNew: true) },
                   export: { sheet = .export })
    }

    /// Calendar | pinned dates | selected day.
    private func threePanes(total: CGFloat) -> some View {
        let (cal, day) = paneWidths(total)
        let rows = CGFloat(model.grid.days.count / 7)
        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                TabletControls()
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                // The weekday header and a divider take about 26 points above the rows.
                TabletGrid().frame(height: rows * Self.rowHeight + 26)
                Spacer(minLength: 0)
            }
            .frame(width: cal)
            paneDivider(total: total, value: $calendarWidth, current: cal, trailing: false)
            // Its weekday and events columns come from 760 points, as in two panes (drag the
            // dividers to get there); narrower, they sit under the first date.
            PinnedTable()
                .frame(maxWidth: .infinity)
            paneDivider(total: total, value: $sidePaneWidth, current: day, trailing: true)
            side.frame(width: day)
        }
    }

    /// The calendar and side pane widths: as remembered, but each pane keeps its minimum
    /// (calendar 420, pinned dates 540, side 300; 24 points for the two dividers).
    private func paneWidths(_ total: CGFloat) -> (CGFloat, CGFloat) {
        let room = total - 24 - 540
        let day = min(max(CGFloat(sidePaneWidth), 300), room - 420)
        let cal = min(max(CGFloat(calendarWidth), 420), room - day)
        return (cal, day)
    }

    /// A divider between two of the three panes. `trailing`: it resizes the pane after it (the
    /// side column), else the one before it (the calendar).
    private func paneDivider(total: CGFloat, value: Binding<Double>, current: CGFloat, trailing: Bool) -> some View {
        Rectangle()
            .fill(Color(.separator))
            .frame(width: 1)
            .overlay {
                Capsule().fill(Color(.tertiaryLabel)).frame(width: 5, height: 44)
            }
            .frame(width: 12)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(coordinateSpace: .global)  // the divider moves under the finger, so not its own
                    .onChanged { v in
                        if dragStart == nil { dragStart = Double(current) }
                        // Moving towards the pane being resized makes it narrower.
                        let towardsTrailing = direction == .leftToRight ? v.translation.width : -v.translation.width
                        let dx = trailing ? -towardsTrailing : towardsTrailing
                        value.wrappedValue = dragStart! + Double(dx)
                    }
                    .onEnded { _ in
                        dragStart = nil
                        // Keep what the screen allows, so the next window size starts from there.
                        let (cal, day) = paneWidths(total)
                        calendarWidth = Double(cal)
                        sidePaneWidth = Double(day)
                    }
            )
            .accessibilityHidden(true)
    }

    private func clampedWidth(_ total: CGFloat) -> CGFloat {
        // The month and the pinned table keep at least 60% of the width.
        min(max(CGFloat(sideWidth), 260), max(260, total * 0.4))
    }

    private func divider(total: CGFloat) -> some View {
        Rectangle()
            .fill(Color(.separator))
            .frame(width: 1)
            .overlay {
                Capsule().fill(Color(.tertiaryLabel)).frame(width: 5, height: 44)
            }
            .frame(width: 12)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { v in
                        if dragStart == nil { dragStart = Double(clampedWidth(total)) }
                        // The side column is on the trailing side: dragging towards the leading side widens it.
                        let dx = direction == .leftToRight ? -v.translation.width : v.translation.width
                        sideWidth = min(max(dragStart! + Double(dx), 260), Double(total) * 0.4)
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .accessibilityHidden(true)
    }
}

/// Persian | Gregorian, month, year, ‹ Today ›: in one row when it fits, else in two.
struct TabletControls: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour

    var body: some View {
        let t = model.t
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                CalendarSwitch().tourTarget(.calendar, tour)
                QuickControls(withToday: true).fixedSize()
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                CalendarSwitch().tourTarget(.calendar, tour)
                QuickControls(withToday: true)
            }
        }
    }
}

/// The month as a full calendar page: each cell shows its events and occasions by name.
struct TabletGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let g = model.grid, f = model.fmt
        let rows = g.days.count / 7
        VStack(spacing: 0) {
            WeekdayHeader(levels: [g.weekdays.map { f.weekdayName($0, short: false) },
                                   g.weekdays.map { f.weekdayName($0, short: true) }],
                          font: .caption.weight(.semibold))
            .padding(.bottom, 4)
            Divider()
            GeometryReader { geo in
                let h = geo.size.height / CGFloat(rows)
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(g.days[(r * 7)..<(r * 7 + 7)], id: \.date) { d in
                                cell(d, f).frame(maxWidth: .infinity).frame(height: h)
                            }
                        }
                        Divider()
                    }
                }
            }
            // A container, so its id does not replace the day cells' own ids.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("grid")
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { v in
                guard abs(v.translation.width) > abs(v.translation.height), abs(v.translation.width) > 40 else { return }
                let towardsStart = direction == .leftToRight ? v.translation.width < 0 : v.translation.width > 0
                withAnimation { towardsStart ? model.nextMonth() : model.previousMonth() }
            }
        )
        .tourTarget(.grid, tour)
    }

    private func cell(_ d: GridDay, _ f: Fmt) -> some View {
        let selected = d.date == model.selected
        let items = (d.hasEvents || d.hasOccasions) ? ((try? model.book.itemsOn(iso: d.date, occasions: model.prefs.occasions)) ?? []) : []
        return VStack(alignment: .center, spacing: 3) {
            Text(f.num(Int(d.dayOfMonth)))
                .font(.body.weight(d.isToday || selected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(d.isToday ? Color.white : selected ? Color(.systemBackground) : Color.primary)
                .frame(width: 30, height: 30)
                .background {
                    if d.isToday { Circle().fill(Color.accentColor) } else if selected { Circle().fill(Color.primary) }
                }
            ForEach(Array(items.prefix(2).enumerated()), id: \.offset) { _, it in
                HStack(spacing: 3) {
                    Circle().fill(it.kind == .event ? Color.orange : Color.purple).frame(width: 5, height: 5)
                    Text(it.kind == .event ? (model.event(it.id).map(f.title) ?? "") : f.occasion(it.id))
                        .font(.caption2).lineLimit(1)
                }
                .padding(.horizontal, 3)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(selected ? Color.accentColor.opacity(0.10) : Color.clear)
        .opacity(d.inMonth ? 1 : 0.35)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy(duration: 0.2)) { model.select(d.date) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(f.long(d.date, model.month.calendar))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("day-\(d.date)")
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// The pinned dates as a table: weekday, both calendars, events, days from the previous row.
struct PinnedTable: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(Tour.self) private var tour

    var body: some View {
        let t = model.t, f = model.fmt
        let rows = model.pinnedRows
        let first = model.cal, second = model.cal.other
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t.pinnedTitle).font(.title3.weight(.semibold))
                Spacer()
                Button(t.clearAll) { withAnimation { model.clearPins() } }
                    .disabled(rows.isEmpty)
                    .accessibilityIdentifier("clearAll")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            if rows.isEmpty {
                Text(t.noPins).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 16)
                Spacer(minLength: 0)
            } else {
                GeometryReader { geo in
                    // Narrow (under 760 points): the weekday and events go under the first date,
                    // so every column keeps room for a whole date.
                    let wide = geo.size.width >= 760
                    // Where columns would split words, as at the accessibility text sizes: the iPhone's rows.
                    let stacked = textSize.isAccessibilitySize || (!wide && splitsWords(geo.size.width))
                    PinnedRows(rows: rows, direction: model.prefs.lang.isRTL ? .rightToLeft : .leftToRight,
                               footer: rows.count == 1 ? t.onePin : nil, margin: 20, model: model) { r in
                        if stacked {
                            PinnedRowView(row: r)
                        } else {
                            row(r, wide: wide, first: first, second: second, f: f)
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("pin-\(r.date)")
                        }
                    } header: {
                        if stacked { PinnedHeader() } else { HStack(spacing: 8) {
                            if wide { Text(t.weekdayColumn).frame(width: 90, alignment: .leading) }
                            Text(f.calName(first)).frame(maxWidth: .infinity, alignment: .leading)
                            Text(f.calName(second)).frame(maxWidth: .infinity, alignment: .leading)
                            if wide { Text(t.events).frame(maxWidth: .infinity, alignment: .leading) }
                            Text(t.fromPrevious).lineLimit(1).minimumScaleFactor(0.7).frame(width: 110, alignment: .leading)
                        } }
                    }
                    // A new table after a language change: reused rows otherwise keep the old
                    // direction and draw mirrored text.
                    .id(model.prefs.lang)
                    // The rows run on to the screen's edge.
                    .ignoresSafeArea(.container, edges: .bottom)
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        // A container, so its id does not replace the rows' own ids.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pinnedTable")
        .tourTarget(.pins, tour)
    }

    /// Whether a word of a date has no room in a column of the narrow table: half of what ⊖, ≡, the
    /// margins (together about 176 points), the days from the row before (110) and the gaps (16) leave.
    /// "December" was split on an iPad in portrait with the text size xxxLarge (2026-12-25).
    private func splitsWords(_ width: CGFloat) -> Bool {
        let column = (width - 176 - 110 - 16) / 2
        let size = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(textSize))
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: size)
        return model.pinnedRows.contains { r in
            [model.cal, model.cal.other].contains { cal in
                model.fmt.long(r.date, cal).split(separator: " ").contains {
                    (String($0) as NSString).size(withAttributes: [.font: font]).width > column
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ r: PinnedRow, wide: Bool, first: CalendarKind, second: CalendarKind, f: Fmt) -> some View {
        let events = HStack(spacing: 4) {
            ForEach(Array(r.items.prefix(2).enumerated()), id: \.offset) { _, it in
                Circle().fill(it.kind == .event ? Color.orange : Color.purple).frame(width: 6, height: 6)
                Text(it.title).lineLimit(1)
            }
        }
        HStack(spacing: 8) {
            if wide {
                Text(f.weekday(r.date)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 90, alignment: .leading)
                Text(f.long(r.date, first)).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.long(r.date, first))
                    Text(f.weekday(r.date)).font(.caption).foregroundStyle(.secondary)
                    if !r.items.isEmpty { events.font(.caption).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(f.long(r.date, second)).foregroundStyle(.secondary)
                .lineLimit(wide ? 1 : nil).minimumScaleFactor(wide ? 0.75 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if wide {
                events.font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(r.fromPrevious).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
        }
    }
}

/// The selected day in both calendars, Pin, what is coming up, New Yearly Event, Add to My Calendar.
struct SideColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    let edit: (YearlyEvent) -> Void
    let newEvent: () -> Void
    let export: () -> Void

    var body: some View {
        let t = model.t, f = model.fmt, sel = model.selected, cal = model.cal
        List {
            Section {
                Text(f.long(sel, cal))
                    .font(.title2.weight(.bold))
                    .accessibilityIdentifier("selectedDay")
                    .tourTarget(.day, tour)
                Button {
                    withAnimation { model.setCalendar(cal.other) }
                } label: {
                    Text(f.long(sel, cal.other))
                }
                .accessibilityLabel(f.calName(cal.other) + f.sep + f.long(sel, cal.other))
                .accessibilityIdentifier("otherDate")
                .tourTarget(.other, tour)
                Button {
                    model.togglePin()
                } label: {
                    Label(model.isPinned ? t.unpin : t.pin, systemImage: model.isPinned ? "pin.slash" : "pin")
                }
                .accessibilityIdentifier("pinButton")
                .tourTarget(.pin, tour)
            } header: {
                Text(f.weekday(sel)).textCase(nil)
            } footer: {
                if let note = model.dateNote {
                    Text(note).accessibilityIdentifier("dateNote")
                }
            }
            Section {
                let rows = model.dayRows
                if rows.isEmpty {
                    Text(t.noUpcoming).foregroundStyle(.secondary)
                        .tourEventRow(0, of: 1, tour)
                }
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    DayRowView(row: r, edit: edit)
                        .tourEventRow(i, of: rows.count, tour)
                }
            } header: {
                Text(t.comingUp).textCase(nil)
            } footer: {
                if model.listsSample {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.sample)
                        Button(t.removeSample) { withAnimation { model.removeSamples() } }
                            .font(.footnote)
                            .accessibilityIdentifier("removeSample")
                    }
                }
            }
            Section {
                Button(action: newEvent) { Label(t.newEvent, systemImage: "plus") }
                    .accessibilityIdentifier("newEventSide")
                    .tourTarget(.new, tour)
                Button(action: export) { Label(t.addToCalendar + "…", systemImage: "calendar.badge.plus") }
                    .accessibilityIdentifier("export")
                    .tourTarget(.export, tour)
            }
        }
        .listStyle(.insetGrouped)
        .id(model.prefs.lang) // see PinnedTable
    }
}
