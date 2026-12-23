import GahshomarKit
import SwiftUI

/// The month as a calendar page: weekday names, then a cell per day with its number and the names
/// of its events (orange) and cultural occasions (purple). Today's number sits in an accent circle;
/// the selected day is shaded. Click a day to select it; the arrow keys move the selection, and a
/// sideways swipe on the trackpad turns the month.
struct MonthGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(\.layoutDirection) private var direction
    @FocusState private var focused: Bool

    var body: some View {
        let g = model.grid, f = model.fmt
        let rows = g.days.count / 7
        VStack(spacing: 0) {
            WeekdayHeader(full: g.weekdays.map { f.weekdayName($0, short: false) },
                          short: g.weekdays.map { f.weekdayName($0, short: true) })
                .padding(.vertical, 6)
            Divider()
            GeometryReader { geo in
                let h = geo.size.height / CGFloat(rows)
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(Array(g.days[(r * 7)..<(r * 7 + 7)].enumerated()), id: \.element.date) { i, d in
                                if i > 0 { Divider() }
                                cell(d, f).frame(maxWidth: .infinity).frame(height: h)
                            }
                        }
                        if r < rows - 1 { Divider() }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("grid")
        }
        .background(Color(nsColor: .textBackgroundColor))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            // Left and right follow the screen: in Persian the next day is to the left.
            let forward = direction == .leftToRight ? KeyEquivalent.rightArrow : .leftArrow
            let step: Int
            switch press.key {
            case .upArrow: step = -7
            case .downArrow: step = 7
            default: step = press.key == forward ? 1 : -1
            }
            if let d = try? addDays(iso: model.selected, n: Int32(step)) { model.select(d) }
            return .handled
        }
        .onKeyPress(.space) {
            model.togglePin()
            return .handled
        }
        .tourTip(.grid, tour, model.t)
    }

    private func cell(_ d: GridDay, _ f: Fmt) -> some View {
        let selected = d.date == model.selected
        let items = (d.hasEvents || d.hasOccasions) ? ((try? model.book.itemsOn(iso: d.date, occasions: model.prefs.occasions)) ?? []) : []
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Spacer(minLength: 0)
                Text(f.num(Int(d.dayOfMonth)))
                    .font(.body.weight(d.isToday || selected ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(d.isToday ? Color.white : selected ? Color(nsColor: .windowBackgroundColor) : Color.primary)
                    .frame(minWidth: 22, minHeight: 22)
                    .background {
                        // Like Calendar: today in the accent colour, the selected day in a dark circle.
                        if d.isToday { Circle().fill(Color.accentColor) } else if selected { Circle().fill(Color.primary) }
                    }
            }
            // Draw complete names where they fit. In compact cells the dots lead to
            // the full list in the selected day column.
            ViewThatFits {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(items.prefix(2).enumerated()), id: \.offset) { _, it in
                        HStack(spacing: 4) {
                            Circle().fill(it.kind == .event ? Color.orange : Color.purple).frame(width: 6, height: 6)
                            Text(it.kind == .event ? (model.event(it.id).map(f.title) ?? "") : f.occasion(it.id))
                                .font(.caption)
                        }
                    }
                    if items.count > 2 {
                        Text("+" + f.num(items.count - 2)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .fixedSize()
                HStack(spacing: 3) {
                    if d.hasEvents { Circle().fill(Color.orange).frame(width: 6, height: 6) }
                    if d.hasOccasions { Circle().fill(Color.purple).frame(width: 6, height: 6) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(selected ? Color.accentColor.opacity(0.18) : Color.clear)
        .opacity(d.inMonth ? 1 : 0.4)
        .contentShape(Rectangle())
        .onTapGesture {
            focused = true
            withAnimation(.snappy(duration: 0.15)) { model.select(d.date) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(f.long(d.date, model.month.calendar))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("day-\(d.date)")
    }
}

/// Full weekday names when all seven fit, else the short ones.
struct WeekdayHeader: View {
    let full: [String]
    let short: [String]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(full)
            row(short)
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(.secondary)
    }

    private func row(_ names: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(names.enumerated()), id: \.offset) { _, n in
                Text(n).lineLimit(1).fixedSize().frame(minWidth: 0, maxWidth: .infinity)
            }
        }
    }
}
