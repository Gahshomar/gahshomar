import GahshomarKit
import SwiftUI
import os

/// The iPhone's Pinned tab: the month grid, where a tap pins or unpins a day, and under it the pinned
/// dates in both calendars, with the days from each one to the one before it. Rows can be reordered
/// with ≡ or removed with ⊖.
struct PinnedView: View {
    @Environment(AppModel.self) private var model
    @Binding var sheet: RootView.Sheet?
    /// The tour itself: its step about the pinned dates opens this tab and points at the list.
    let realTour: Tour
    /// With this many pinned dates the grid shows one week, until it is opened (like the web app).
    static let foldAt = 5
    @State private var open = false

    var body: some View {
        let t = model.t
        let rows = model.pinnedRows
        let foldable = rows.count >= Self.foldAt
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                TopBar(sheet: $sheet)
                QuickControls()
                MonthGridView(pinning: true, oneWeek: foldable && !open)
                if foldable {
                    Button {
                        withAnimation { open.toggle() }
                    } label: {
                        Image(systemName: open ? "chevron.compact.up" : "chevron.compact.down")
                            .font(.title2)
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(t.showMonth)
                    .accessibilityAddTraits(open ? .isSelected : [])
                    .accessibilityIdentifier("showMonth")
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, foldable ? 0 : 8)
            .background(Color(.systemBackground))
            List {
                if rows.isEmpty {
                    Text(t.tapToPin).foregroundStyle(.secondary).accessibilityIdentifier("noPins")
                } else {
                    Section {
                        ForEach(rows) { r in
                            PinnedRowView(row: r)
                        }
                        .onMove { model.dropPins(from: $0, to: $1) }
                        .onDelete { model.removePins(at: $0) }
                    } header: {
                        PinnedHeader()
                    } footer: {
                        Text(t.reorderHint)
                    }
                    Section {
                        Button(t.clearAll, role: .destructive) { withAnimation { model.clearPins() } }
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("clearAll")
                    }
                }
            }
            .listStyle(.insetGrouped)
            // A new list after a language change: reused rows otherwise keep the old
            // direction and draw mirrored text.
            .id(model.prefs.lang)
            .contentMargins(.top, 8, for: .scrollContent)
            .environment(\.editMode, .constant(.active))
            .accessibilityIdentifier("pinnedList")
            .tourTarget(.pins, realTour)
        }
        .background(Color(.systemGroupedBackground))
        .onChange(of: foldable) { _, _ in open = false }
    }
}

extension AppModel {
    /// A pinned date was let go at a new place in a list. Logged, so that a drag that jumped back shows
    /// whether iOS reported the drop.
    func dropPins(from: IndexSet, to: Int) {
        Logger(subsystem: "org.gahshomar.Gahshomar", category: "pins")
            .notice("dropped \(Array(from), privacy: .public) at \(to)")
        movePins(from: from, to: to)
    }
}

/// Over rows that hold both dates: this calendar's, and under it the other's.
struct PinnedHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Text(model.fmt.calName(model.cal) + " / " + model.fmt.calName(model.cal.other))
            Spacer()
            Text(model.t.fromPrevious).multilineTextAlignment(.trailing)
        }
    }
}

struct PinnedRowView: View {
    let row: PinnedRow
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // At the accessibility text sizes the days go under the dates, or words would be split.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(.body)
                Text(row.subtitle).font(.caption).foregroundStyle(.secondary)
                ForEach(Array(row.items.enumerated()), id: \.offset) { _, it in
                    HStack(spacing: 4) {
                        Circle().fill(it.kind == .event ? Color.orange : Color.purple).frame(width: 6, height: 6)
                        Text(it.title).font(.caption)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !row.fromPrevious.isEmpty {
                Text(row.fromPrevious)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pin-\(row.date)")
    }
}
