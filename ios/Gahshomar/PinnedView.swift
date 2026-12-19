import GahshomarKit
import SwiftUI

/// The pinned dates, side by side in both calendars, with the days from each one to the one before
/// it. Rows can be reordered with ≡ or removed with ⊖.
struct PinnedView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = model.t, f = model.fmt
        let rows = model.pinnedRows
        NavigationStack {
            Group {
                if rows.isEmpty {
                    ContentUnavailableView(t.pinnedTitle, systemImage: "pin", description: Text(t.noPins))
                } else {
                    List {
                        Section {
                            ForEach(rows) { r in
                                PinnedRowView(row: r)
                            }
                            .onMove { model.movePins(from: $0, to: $1) }
                            .onDelete { model.removePins(at: $0) }
                        } header: {
                            HStack {
                                // Each row holds both dates: this calendar's, and under it the other's.
                                Text(f.calName(model.cal) + " / " + f.calName(model.cal.other))
                                Spacer()
                                Text(t.fromPrevious)
                            }
                        } footer: {
                            Text(t.reorderHint)
                        }
                    }
                    .environment(\.editMode, .constant(.active))
                    .accessibilityIdentifier("pinnedList")
                }
            }
            .navigationTitle(t.pinnedTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.done) { dismiss() }.accessibilityIdentifier("done")
                }
                ToolbarItem(placement: .bottomBar) {
                    Button(t.clearAll, role: .destructive) { withAnimation { model.clearPins() } }
                        .disabled(rows.isEmpty)
                        .accessibilityIdentifier("clearAll")
                }
            }
        }
    }
}

struct PinnedRowView: View {
    let row: PinnedRow

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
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
            Spacer(minLength: 4)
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
