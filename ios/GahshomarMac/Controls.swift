import GahshomarKit
import SwiftUI

/// Persian | Gregorian: which calendar the month shows.
struct CalendarSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let t = model.t
        Picker(t.persian + " / " + t.gregorian, selection: Binding(get: { model.cal }, set: { c in
            withAnimation(.snappy(duration: 0.2)) { model.setCalendar(c) }
        })) {
            Text(t.persian).tag(CalendarKind.persian)
            Text(t.gregorian).tag(CalendarKind.gregorian)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityIdentifier("calendarSwitch")
    }
}

/// The month (opens the twelve months as a 3 × 4 grid) and the year (a pop-up list), each one click.
struct MonthYearControls: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @State private var monthsOpen = false

    var body: some View {
        let f = model.fmt, m = model.month
        HStack(spacing: 8) {
            Button {
                monthsOpen.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(f.monthName(m.calendar, Int(m.month))).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                .frame(minWidth: 84)
            }
            .accessibilityIdentifier("monthButton")
            .popover(isPresented: $monthsOpen, arrowEdge: .bottom) {
                MonthPickerGrid(calendar: m.calendar, selected: Int(m.month)) { n in
                    withAnimation { model.setMonth(n) }
                    monthsOpen = false
                }
            }

            Picker(model.t.yearLabel, selection: Binding(get: { Int(m.year) }, set: { y in withAnimation { model.setYear(y) } })) {
                ForEach((Int(m.year) - 60)...(Int(m.year) + 60), id: \.self) { y in
                    Text(f.digits(String(y))).tag(y)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("yearButton")
        }
        .tourTarget(.month, tour) // the step names both: the month and the year
    }
}

/// ‹ Today ›
struct NavButtons: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour

    var body: some View {
        let t = model.t
        ControlGroup {
            Button {
                withAnimation { model.previousMonth() }
            } label: {
                Image(systemName: "chevron.backward")
            }
            .help(t.previousMonth)
            .accessibilityLabel(t.previousMonth)
            .accessibilityIdentifier("previousMonth")
            Button(t.today) { withAnimation { model.goToday() } }
                .help(t.today)
                .accessibilityIdentifier("today")
            Button {
                withAnimation { model.nextMonth() }
            } label: {
                Image(systemName: "chevron.forward")
            }
            .help(t.nextMonth)
            .accessibilityLabel(t.nextMonth)
            .accessibilityIdentifier("nextMonth")
        }
        .fixedSize()
        .tourTarget(.today, tour) // Today is the middle one, where the popover points
    }
}

/// The twelve months of a calendar as a 3 × 4 grid (the month control, the event editor and the
/// menu bar panel).
struct MonthPickerGrid: View {
    @Environment(AppModel.self) private var model
    let calendar: CalendarKind
    let selected: Int
    let pick: (Int) -> Void

    var body: some View {
        let f = model.fmt
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(1...3, id: \.self) { col in
                        let n = row * 3 + col
                        let label = Text(f.monthName(calendar, n)).lineLimit(1).frame(maxWidth: .infinity)
                        Group {
                            if n == selected {
                                Button { pick(n) } label: { label }.buttonStyle(.borderedProminent)
                            } else {
                                // As tall as the filled button, so the rows are evenly spaced.
                                Button { pick(n) } label: { label.frame(minHeight: 28) }.buttonStyle(.borderless).tint(.primary)
                            }
                        }
                        .controlSize(.large)
                        .accessibilityIdentifier("month-\(n)")
                    }
                }
            }
        }
        .frame(width: 280)
        .padding(10)
        .environment(\.layoutDirection, model.prefs.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}
