import AppKit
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

            YearButton()
        }
        .tourTarget(.month, tour) // the step names both: the month and the year
    }
}

/// The year, which opens a pop-up list of years. A button with AppKit's own menu: SwiftUI's menu
/// picker shows only its arrows in a macOS 27 toolbar, without the year.
private struct YearButton: View {
    @Environment(AppModel.self) private var model
    @State private var popUp = YearPopUp()

    var body: some View {
        let f = model.fmt, year = Int(model.month.year)
        Button {
            popUp.open(year: year, title: { f.digits(String($0)) }, rightToLeft: model.prefs.lang.isRTL) { y in
                withAnimation { model.setYear(y) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(f.digits(String(year))).monospacedDigit().fixedSize()
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .background(YearPopUpAnchor(popUp: popUp))
        .accessibilityLabel(model.t.yearLabel)
        .accessibilityValue(f.digits(String(year)))
        .accessibilityIdentifier("yearButton")
    }
}

@MainActor
private final class YearPopUp: NSObject {
    fileprivate weak var anchor: NSView?
    private var pick: ((Int) -> Void)?

    /// Opens the list over the button, on its year, like every pop-up button.
    func open(year: Int, title: (Int) -> String, rightToLeft: Bool, pick: @escaping (Int) -> Void) {
        guard let anchor else { return }
        self.pick = pick
        let menu = NSMenu()
        menu.userInterfaceLayoutDirection = rightToLeft ? .rightToLeft : .leftToRight
        for y in (year - 60)...(year + 60) {
            let item = NSMenuItem(title: title(y), action: #selector(picked(_:)), keyEquivalent: "")
            item.target = self
            item.tag = y
            item.state = y == year ? .on : .off
            menu.addItem(item)
        }
        let corner = NSPoint(x: rightToLeft ? anchor.bounds.maxX : 0, y: anchor.isFlipped ? 0 : anchor.bounds.maxY)
        menu.popUp(positioning: menu.item(withTag: year), at: corner, in: anchor)
    }

    @objc private func picked(_ item: NSMenuItem) { pick?(item.tag) }
}

private struct YearPopUpAnchor: NSViewRepresentable {
    let popUp: YearPopUp

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        popUp.anchor = v
        return v
    }

    func updateNSView(_ v: NSView, context: Context) { popUp.anchor = v }
}

/// ‹ Today ›
struct NavButtons: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour

    var body: some View {
        let t = model.t
        // Not a ControlGroup: newer toolbars take that apart, and the tour then pointed at the arrow.
        HStack(spacing: 4) {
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
                .tourTarget(.today, tour)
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
        .frame(width: 320) // "Ordibehesht" and "September" have room in the filled button too
        .padding(10)
        .environment(\.layoutDirection, model.prefs.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}
