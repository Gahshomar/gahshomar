import GahshomarKit
import SwiftUI

/// The pinned dates as a table: weekday, the date in both calendars (the month's calendar first),
/// what is on that day, and the days from the row before. Drag a row by its grip to reorder it;
/// click one to show that day. Narrower than 620 points, the weekday and events go under the first
/// date, so both dates always keep a column of their own.
struct PinnedTable: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour

    var body: some View {
        let t = model.t, f = model.fmt
        let rows = model.pinnedRows
        let first = model.cal, second = model.cal.other
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t.pinnedTitle).font(.headline)
                    .tourTarget(.pins, tour)
                Spacer()
                Button(t.clearAll) { withAnimation { model.clearPins() } }
                    .disabled(rows.isEmpty)
                    .accessibilityIdentifier("clearAll")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            if rows.isEmpty {
                Text(t.noPins).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .accessibilityIdentifier("noPins")
                Spacer(minLength: 0)
            } else {
                GeometryReader { geo in
                    let wide = geo.size.width >= 620
                    VStack(spacing: 0) {
                        header(t, f, wide: wide, first: first, second: second)
                        Divider()
                        // Clicks go through the list's own selection: a tap gesture on a row
                        // would keep macOS from dragging it.
                        List(selection: shown) {
                            ForEach(rows) { r in
                                row(r, wide: wide, first: first, second: second, f: f)
                                    .listRowSeparator(.visible)
                            }
                            .onMove { model.movePins(from: $0, to: $1) }
                            if rows.count == 1 {
                                Text(t.onePin).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.vertical, 4)
                                    .listRowSeparator(.hidden)
                                    .selectionDisabled()
                                    .accessibilityIdentifier("onePin")
                            }
                        }
                        .listStyle(.plain)
                        // A double click also goes back to the month of the row that is already
                        // selected (there is no right-click menu).
                        .contextMenu(forSelectionType: String.self) { _ in
                        } primaryAction: { dates in
                            if let date = dates.first { show(date) }
                        }
                        .scrollContentBackground(.hidden)
                        .alternatingRowBackgrounds()
                        // Rows reused after a language change keep the old direction otherwise.
                        .id(model.prefs.lang)
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor)))
                .padding([.horizontal, .bottom], 12)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("pinnedTable")
            }
        }
    }

    private var shown: Binding<String?> {
        Binding { model.selected } set: { if let date = $0 { show(date) } }
    }

    private func show(_ date: String) {
        withAnimation(.snappy(duration: 0.15)) { model.select(date) }
    }

    private func header(_ t: Strings, _ f: Fmt, wide: Bool, first: CalendarKind, second: CalendarKind) -> some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 14, height: 1)
            if wide { Text(t.weekdayColumn).frame(width: 84, alignment: .leading) }
            Text(f.calName(first)).frame(maxWidth: .infinity, alignment: .leading)
            Text(f.calName(second)).frame(maxWidth: .infinity, alignment: .leading)
            if wide { Text(t.events).frame(maxWidth: .infinity, alignment: .leading) }
            Text(t.fromPrevious).fixedSize(horizontal: false, vertical: true).frame(width: 96, alignment: .leading)
            Color.clear.frame(width: 18, height: 1)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    @ViewBuilder
    private func row(_ r: PinnedRow, wide: Bool, first: CalendarKind, second: CalendarKind, f: Fmt) -> some View {
        let t = model.t
        let events = VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(r.items.enumerated()), id: \.offset) { _, it in
                HStack(spacing: 4) {
                    Circle().fill(it.kind == .event ? Color.orange : Color.purple).frame(width: 6, height: 6)
                    Text(it.title).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).frame(width: 14)
                .help(t.reorderHint)
            if wide {
                Text(f.weekday(r.date)).fixedSize(horizontal: false, vertical: true).frame(width: 84, alignment: .leading)
                Text(f.long(r.date, first)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.long(r.date, first)).fixedSize(horizontal: false, vertical: true)
                    Text(f.weekday(r.date)).font(.caption).foregroundStyle(.secondary)
                    if !r.items.isEmpty { events.font(.caption).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(f.long(r.date, second)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if wide { events.frame(maxWidth: .infinity, alignment: .leading) }
            Text(r.fromPrevious).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(width: 96, alignment: .leading)
            Button {
                withAnimation { model.removePins(at: IndexSet(integer: model.pins.firstIndex(of: r.date) ?? 0)) }
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .frame(width: 18)
            .help(t.unpin)
            .accessibilityLabel(t.unpin)
            .accessibilityIdentifier("unpin-\(r.date)")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAction { show(r.date) }
        .accessibilityIdentifier("pin-\(r.date)")
    }
}
