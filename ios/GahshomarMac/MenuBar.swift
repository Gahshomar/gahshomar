import AppKit
import GahshomarKit
import SwiftUI

/// The menu bar item: a small calendar page with today's Persian day, then the Persian month's
/// name ("27 Azar"). Only the Persian date: the system clock already shows the Gregorian one.
struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        let f = model.fmt
        let p = (try? ymdOf(iso: model.today, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        Label {
            Text(f.monthName(.persian, Int(p.month)))
        } icon: {
            Image(nsImage: DayIcon.image(day: f.num(Int(p.day)), size: 16))
        }
        .labelStyle(.titleAndIcon)
        .accessibilityLabel(f.long(model.today, .persian))
        .accessibilityIdentifier("menuBarItem")
    }
}

/// Today's Persian day drawn on a small calendar page, as a template image (the menu bar tints it).
enum DayIcon {
    static func image(day: String, size: CGFloat) -> NSImage {
        let w = size * 1.15, h = size
        let img = NSImage(size: NSSize(width: w, height: h), flipped: false) { rect in
            let r = rect.insetBy(dx: 0.75, dy: 0.75)
            let page = NSBezierPath(roundedRect: r, xRadius: size * 0.2, yRadius: size * 0.2)
            NSColor.black.setStroke()
            page.lineWidth = 1.2
            page.stroke()
            // The page's binding: a filled band along the top.
            let band = NSBezierPath(roundedRect: NSRect(x: r.minX, y: r.maxY - size * 0.26, width: r.width, height: size * 0.26),
                                    xRadius: size * 0.2, yRadius: size * 0.2)
            NSColor.black.setFill()
            band.fill()
            NSRect(x: r.minX, y: r.maxY - size * 0.26, width: r.width, height: size * 0.12).fill()
            let font = NSFont.systemFont(ofSize: size * (day.count > 1 ? 0.58 : 0.62), weight: .bold)
            let text = NSAttributedString(string: day, attributes: [.font: font, .foregroundColor: NSColor.black])
            let ts = text.size()
            text.draw(at: NSPoint(x: rect.midX - ts.width / 2, y: r.minY + (r.height - size * 0.26 - ts.height) / 2 + 0.5))
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = day
        return img
    }
}

/// What the menu bar panel shows: its own month and selected day, so browsing here leaves the
/// main window where it was. It opens on today's Persian month.
@MainActor
@Observable
final class PanelState {
    var month: Month?
    var selected: String = ""

    func reset(_ model: AppModel) {
        selected = model.today
        let cal = month?.calendar ?? .persian
        month = try? monthOf(calendar: cal, iso: model.today)
    }

    func step(_ d: Int) {
        guard let m = month else { return }
        month = d > 0 ? try? nextMonth(month: m) : try? prevMonth(month: m)
    }
}

/// The menu bar extra's panel: the tapped day's Persian date, the quick controls (Persian |
/// Gregorian, month, year, ‹ Today ›), a small month, what is coming up, New Yearly Event and
/// Open Gahshomar.
struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var ui
    @Environment(\.openWindow) private var openWindow
    @State private var panel = PanelState()
    @State private var monthsOpen = false

    var body: some View {
        let t = model.t, f = model.fmt
        VStack(alignment: .leading, spacing: 10) {
            Text(f.weekday(panel.selected) + " " + f.long(panel.selected, .persian))
                .font(.headline)
                .accessibilityIdentifier("panelDate")
            Divider()
            if let m = panel.month {
                Picker("", selection: Binding(get: { m.calendar }, set: { c in
                    panel.month = try? monthOf(calendar: c, iso: m.firstDay)
                })) {
                    Text(t.persian).tag(CalendarKind.persian)
                    Text(t.gregorian).tag(CalendarKind.gregorian)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("panelCalendar")
                controls(m, f, t)
                grid(m, f)
            }
            Divider()
            Text(t.comingUp).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            let upcoming = GlanceData().upcoming(from: model.today, count: 3)
            if upcoming.isEmpty { Text(t.noUpcoming).foregroundStyle(.secondary) }
            if !upcoming.isEmpty {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(upcoming) { u in
                            HStack(spacing: 8) {
                                Circle().fill(u.kind == .event ? Color.orange : Color.purple).frame(width: 7, height: 7)
                                Text(u.title).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                Text(relative(u, t, f)).foregroundStyle(.secondary).fixedSize()
                            }
                        }
                    }
                }
                .frame(height: 90)
            }
            Divider()
            VStack(spacing: 0) {
                MenuRow(title: t.newEvent + "…", symbol: "plus") {
                    show { model.select(panel.selected); ui.sheet = .editor(model.draftEvent(), isNew: true) }
                }
                .accessibilityIdentifier("panelNewEvent")
                MenuRow(title: MacWords.open(t), symbol: "calendar") {
                    show { model.select(panel.selected) }
                }
                .accessibilityIdentifier("panelOpen")
            }
            .padding(.horizontal, -6)
        }
        .padding(14)
        .frame(width: 300)
        .onAppear { panel.reset(model) }
        .onChange(of: model.today) { _, _ in panel.reset(model) }
    }

    private func controls(_ m: Month, _ f: Fmt, _ t: Strings) -> some View {
        HStack(spacing: 6) {
            Button {
                monthsOpen.toggle()
            } label: {
                HStack(spacing: 3) {
                    Text(f.monthName(m.calendar, Int(m.month))).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2)
                }
            }
            .accessibilityIdentifier("panelMonth")
            .popover(isPresented: $monthsOpen, arrowEdge: .bottom) {
                MonthPickerGrid(calendar: m.calendar, selected: Int(m.month)) { n in
                    panel.month = try? makeMonth(calendar: m.calendar, year: m.year, month: UInt8(n))
                    monthsOpen = false
                }
                .environment(model)
            }
            Picker(t.yearLabel, selection: Binding(get: { Int(m.year) }, set: { y in
                panel.month = (try? monthWithYear(month: m, year: Int32(y))) ?? panel.month
            })) {
                ForEach((Int(m.year) - 5)...(Int(m.year) + 5), id: \.self) { y in
                    Text(f.digits(String(y))).tag(y)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("panelYear")
            Spacer(minLength: 4)
            Button { panel.step(-1) } label: { Image(systemName: "chevron.backward") }
                .buttonStyle(.borderless)
                .accessibilityLabel(t.previousMonth)
                .accessibilityIdentifier("panelPrevious")
            Button { panel.step(1) } label: { Image(systemName: "chevron.forward") }
                .buttonStyle(.borderless)
                .accessibilityLabel(t.nextMonth)
                .accessibilityIdentifier("panelNext")
            Button(t.today) { panel.reset(model) }
                .accessibilityIdentifier("panelToday")
        }
        .controlSize(.small)
    }

    private func grid(_ m: Month, _ f: Fmt) -> some View {
        let g = (try? model.book.monthGrid(month: m, weekStart: model.weekStart, today: model.today, occasions: model.prefs.occasions))
        return Grid(horizontalSpacing: 0, verticalSpacing: 2) {
            if let g {
                GridRow {
                    ForEach(Array(g.weekdays.enumerated()), id: \.offset) { _, d in
                        Text(f.weekdayName(d, short: true).prefix(1))
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                    }
                }
                ForEach(0..<(g.days.count / 7), id: \.self) { r in
                    GridRow {
                        ForEach(g.days[(r * 7)..<(r * 7 + 7)], id: \.date) { d in
                            dayCell(d, f)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panelGrid")
    }

    private func dayCell(_ d: GridDay, _ f: Fmt) -> some View {
        let selected = d.date == panel.selected && !d.isToday
        return VStack(spacing: 1) {
            Text(f.num(Int(d.dayOfMonth)))
                .font(.callout.weight(d.isToday ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(d.isToday ? Color.white : Color.primary)
                .frame(width: 24, height: 24)
                .background {
                    if d.isToday { Circle().fill(Color.accentColor) } else if selected { Circle().fill(Color.secondary.opacity(0.3)) }
                }
            HStack(spacing: 2) {
                if d.hasEvents { Circle().fill(Color.orange).frame(width: 4, height: 4) }
                if d.hasOccasions { Circle().fill(Color.purple).frame(width: 4, height: 4) }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity)
        .opacity(d.inMonth ? 1 : 0.35)
        .contentShape(Rectangle())
        .onTapGesture { panel.selected = d.date }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(f.long(d.date, .persian))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("panelDay-\(d.date)")
    }

    private func relative(_ u: GlanceData.Upcoming, _ t: Strings, _ f: Fmt) -> String {
        let s = u.days == 0 ? t.todayW : u.days == 1 ? t.tomorrow : t.inDays(f.days(u.days))
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// Closes the panel and brings the main window forward, then does `then` there.
    private func show(_ then: @escaping () -> Void) {
        NSApp.keyWindow?.close()
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        then()
    }
}

/// A row like a menu item: highlighted in the accent colour under the pointer.
struct MenuRow: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 16)
                Text(title)
                Spacer()
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .foregroundStyle(hover ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 5).fill(hover ? Color.accentColor : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

extension MacWords {
    static func open(_ t: Strings) -> String {
        t.app == AppLang.fa.strings.app ? "باز کردن گاه‌شمار" : "Open Gahshomar"
    }
}
