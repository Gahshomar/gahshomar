import GahshomarKit
import SwiftUI

/// The iPhone's Pinned tab: the month grid, where a tap pins or unpins a day, and under it the pinned
/// dates in both calendars, with the days from each one to the one before it. Rows can be reordered
/// with ≡ or removed with ⊖. "Clear All" is beside the title over the rows, as on the iPad and the Mac,
/// and not a row of its own: it does not scroll, so it never rests under the tab bar
/// (qa/decisions.yml clear-all-beside-title).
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
            .phoneColumn()
            .background(Color(.systemBackground))
            // The tour lights the title together with its rows.
            VStack(spacing: 0) {
                // Like the controls over the month, no larger than xxxLarge: with the largest text an iPhone SE
                // would have a third of its room for the rows left.
                PinnedTitleBar(font: .headline)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 2)
                Group {
                    if rows.isEmpty {
                        List {
                            Text(t.tapToPin).foregroundStyle(.secondary).accessibilityIdentifier("noPins")
                        }
                        .listStyle(.insetGrouped)
                        .contentMargins(.top, 8, for: .scrollContent)
                        .accessibilityIdentifier("pinnedList")
                    } else {
                        PinnedRows(rows: rows, direction: model.prefs.lang.isRTL ? .rightToLeft : .leftToRight,
                                   footer: rows.count == 1 ? t.onePin : t.reorderHint, identifier: "pinnedList", model: model) {
                            PinnedRowView(row: $0)
                        } header: {
                            PinnedHeader()
                        }
                        // The rows run on behind the tab bar.
                        .ignoresSafeArea(.container, edges: .bottom)
                    }
                }
                // A new list after a language change: reused rows otherwise keep the old
                // direction and draw mirrored text.
                .id(model.prefs.lang)
            }
            .tourTarget(.pins, realTour)
            .phoneColumn()
        }
        .background(Color(.systemGroupedBackground))
        .onChange(of: foldable) { _, _ in open = false }
    }
}

/// Over the pinned dates, on the iPhone and on the iPad's board: their title and, beside it, the button
/// that removes them all. It is no part of the rows and does not scroll with them.
struct PinnedTitleBar: View {
    @Environment(AppModel.self) private var model
    var font: Font = .title3.weight(.semibold)

    var body: some View {
        let t = model.t
        HStack {
            Text(t.pinnedTitle).font(font)
                .accessibilityIdentifier("pinnedTitle")
            Spacer()
            Button(t.clearAll) { withAnimation { model.clearPins() } }
                .disabled(model.pinnedRows.isEmpty)
                .accessibilityIdentifier("clearAll")
        }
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
