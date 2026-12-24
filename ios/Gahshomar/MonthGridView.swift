import GahshomarKit
import SwiftUI

/// Month and year as two one-tap controls, then ‹ ›. The month control always opens the twelve
/// months as a 3 × 4 grid; the year control is a menu.
struct QuickControls: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @State private var monthsOpen = false
    @State private var yearOpen = false
    /// On wide screens the row also holds Today, between ‹ and ›.
    var withToday = false

    var body: some View {
        let t = model.t, f = model.fmt, m = model.month
        HStack(spacing: 8) {
            Button {
                monthsOpen = true
            } label: {
                HStack(spacing: 4) {
                    Text(f.monthName(m.calendar, Int(m.month))).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .font(.headline)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("monthButton")
            .popover(isPresented: $monthsOpen, arrowEdge: .top) {
                MonthPickerGrid(calendar: m.calendar, selected: Int(m.month)) { n in
                    withAnimation { model.setMonth(n) }
                    monthsOpen = false
                }
                .presentationCompactAdaptation(.popover)
            }

            Button {
                yearOpen = true
            } label: {
                HStack(spacing: 4) {
                    Text(f.digits(String(m.year))).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .font(.headline)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("yearButton")
            .popover(isPresented: $yearOpen, arrowEdge: .top) {
                YearWheel(year: Int(m.year)) { y in withAnimation { model.setYear(y) } }
                    .presentationCompactAdaptation(.popover)
            }

            Spacer(minLength: 0)

            Button {
                withAnimation { model.previousMonth() }
            } label: {
                Image(systemName: "chevron.backward").font(.headline)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel(t.previousMonth)
            .accessibilityIdentifier("previousMonth")
            if withToday {
                Button(t.today) { withAnimation { model.goToday() } }
                    .font(.headline)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("today")
                    .tourTip(.today, tour, t)
            }
            Button {
                withAnimation { model.nextMonth() }
            } label: {
                Image(systemName: "chevron.forward").font(.headline)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel(t.nextMonth)
            .accessibilityIdentifier("nextMonth")
        }
        // Its full height always: next to a long month the names shrank, and grew again with one week.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, withToday ? 0 : 4)
        // Like Calendar's own month view, the controls and grid stop growing at the largest
        // standard text size; the lists below keep growing with the accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .tourTip(.month, tour, t)
    }
}

/// The year as a wheel, centred on the year shown; turning it changes the year at once.
struct YearWheel: View {
    @Environment(AppModel.self) private var model
    @State var year: Int
    /// The year the wheel opened on; the rows stay put while the wheel turns.
    private let center: Int
    let pick: (Int) -> Void

    init(year: Int, pick: @escaping (Int) -> Void) {
        _year = State(initialValue: year)
        center = year
        self.pick = pick
    }

    var body: some View {
        let f = model.fmt
        Picker(model.t.yearLabel, selection: $year) {
            ForEach((center - 150)...(center + 150), id: \.self) { y in
                Text(f.digits(String(y))).tag(y)
            }
        }
        .pickerStyle(.wheel)
        .frame(width: 200, height: 180)
        .onChange(of: year) { _, y in pick(y) }
        .accessibilityIdentifier("yearWheel")
    }
}

/// The twelve months of a calendar as a 3 × 4 grid (also used in the event editor).
struct MonthPickerGrid: View {
    @Environment(AppModel.self) private var model
    let calendar: CalendarKind
    let selected: Int
    let pick: (Int) -> Void

    var body: some View {
        let f = model.fmt
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(1...3, id: \.self) { col in
                        let n = row * 3 + col
                        let label = Text(f.monthName(calendar, n)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                        Group {
                            if n == selected {
                                Button { pick(n) } label: { label }.buttonStyle(.borderedProminent)
                            } else {
                                Button { pick(n) } label: { label }.buttonStyle(.bordered).tint(.primary)
                            }
                        }
                        .accessibilityIdentifier("month-\(n)")
                    }
                }
            }
        }
        .frame(width: 300)
        .padding(12)
    }
}

/// The month: weekday letters, then the days. Today is a filled accent circle, the selected day a
/// filled circle; dots under a day mark your events and cultural occasions. Swipe sideways (in
/// reading direction) for the next or previous month.
///
/// On the Pinned tab (`pinning`) a tap pins or unpins the day, and the pinned days are tinted
/// circles; there it can also show only the selected day's week (`oneWeek`).
struct MonthGridView: View {
    var pinning = false
    var oneWeek = false
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let g = model.grid, f = model.fmt
        let start = g.days.firstIndex { $0.date == model.selected }.map { $0 / 7 * 7 } ?? 0
        let days = oneWeek ? Array(g.days[start..<min(start + 7, g.days.count)]) : g.days
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        VStack(spacing: 2) {
            WeekdayHeader(levels: [g.weekdays.map { f.weekdayName($0, short: true) }])
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(days, id: \.date) { d in
                    let on = pinning ? model.pins.contains(d.date) : d.date == model.selected
                    DayCell(day: d, selected: on, text: f.num(Int(d.dayOfMonth)), pinning: pinning)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .onTapGesture {
                            withAnimation(.snappy(duration: 0.2)) {
                                model.select(d.date)
                                if pinning { model.togglePin(d.date) }
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(f.long(d.date, g.month.calendar))
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("day-\(d.date)")
                }
            }
            .accessibilityIdentifier("grid")
            // The grid's tip sits right under the grid, pointing up at it. As a popover, iOS 18.5 on a
            // 667-point iPhone never showed it (anchored to the grid, a strip under it or a day), so
            // the tour stopped there.
            InlineTourTip(step: .grid, tour: tour, t: model.t).padding(.top, 6)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { v in
                guard abs(v.translation.width) > abs(v.translation.height), abs(v.translation.width) > 40 else { return }
                // Swiping against the reading direction moves on, like turning a page.
                let towardsStart = direction == .leftToRight ? v.translation.width < 0 : v.translation.width > 0
                withAnimation { towardsStart ? model.nextMonth() : model.previousMonth() }
            }
        )
    }
}

struct DayCell: View {
    let day: GridDay
    /// Selected, or on the Pinned tab pinned.
    let selected: Bool
    let text: String
    var pinning = false

    var body: some View {
        VStack(spacing: 2) {
            Text(text)
                .font(.title3.weight(day.isToday || selected ? .semibold : .regular))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(foreground)
                .frame(width: 38, height: 38)
                .background {
                    if day.isToday, selected || !pinning {
                        Circle().fill(Color.accentColor)
                    } else if selected {
                        Circle().fill(pinning ? Color.accentColor.opacity(0.2) : Color.primary)
                    }
                }
            HStack(spacing: 3) {
                if day.hasEvents { Circle().fill(Color.orange).frame(width: 5, height: 5) }
                if day.hasOccasions { Circle().fill(Color.purple).frame(width: 5, height: 5) }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 1)
        .opacity(day.inMonth ? 1 : 0.35)
        .contentShape(Rectangle())
    }

    private var foreground: Color {
        if day.isToday, selected || !pinning { return .white }
        // Today unpinned, or a pinned day on its tint.
        if pinning, day.isToday || selected { return .accentColor }
        if selected { return Color(.systemBackground) }
        return .primary
    }
}

/// The weekday names over a grid: the first set of names (full, then short) for which all seven
/// fit in equal columns, otherwise one letter each (ش ی د … / M T W …).
struct WeekdayHeader: View {
    let levels: [[String]]
    var font: Font = .caption2.weight(.semibold)

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, names in row(names) }
            row((levels.last ?? []).map { String($0.prefix(1)) })
        }
        .font(font)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("weekdays")
    }

    /// Equal columns as wide as the longest name, so the row only fits if every name does.
    private func row(_ labels: [String]) -> some View {
        let longest = labels.max { $0.count < $1.count } ?? ""
        return HStack(spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { _, name in
                ZStack {
                    Text(longest).hidden()
                    Text(name)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 18)
    }
}

