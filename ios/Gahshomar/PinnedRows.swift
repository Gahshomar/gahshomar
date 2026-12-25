import GahshomarKit
import SwiftUI
import UIKit
import os

/// The rows of pinned dates, each with ⊖ to remove it and ≡ to move it: UIKit's own table, always
/// open for editing. SwiftUI's List lost some drags (2026-12-24, iOS 18 and 27): a date let go over the text
/// under the rows, or after the finger had rested on ≡, jumped back. In a table ≡ is the only way to move
/// a row, and where the finger is outside the rows, the nearest end of them counts.
struct PinnedRows<Row: View, Header: View>: UIViewRepresentable {
    let rows: [PinnedRow]
    let direction: LayoutDirection
    /// Under the rows.
    var footer: String?
    /// The title of a button that removes them all; without it, only the rows.
    var clearAll: String?
    var identifier: String?
    /// Between the rows and the table's sides; without it, iOS's own. Beside another column iOS 27 left none
    /// on that side.
    var margin: CGFloat?
    let model: AppModel
    @ViewBuilder let row: (PinnedRow) -> Row
    @ViewBuilder let header: () -> Header

    func makeCoordinator() -> PinnedRowsSource<Row, Header> { PinnedRowsSource(self) }

    func makeUIView(context: Context) -> UITableView {
        let table = UITableView(frame: .zero, style: .insetGrouped)
        table.register(PinnedCell.self, forCellReuseIdentifier: "pin")
        table.register(UITableViewCell.self, forCellReuseIdentifier: "clearAll")
        table.register(UITableViewHeaderFooterView.self, forHeaderFooterViewReuseIdentifier: "text")
        table.backgroundColor = .clear
        table.sectionHeaderTopPadding = 8
        table.accessibilityIdentifier = identifier
        turn(table)
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.isEditing = true
        // ≡ moves with the finger at once: otherwise the table first waits whether the finger scrolls, and
        // a quick drag is lost.
        table.delaysContentTouches = false
        if let margin {
            table.preservesSuperviewLayoutMargins = false
            table.insetsLayoutMarginsFromSafeArea = false
            table.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: margin, bottom: 0, trailing: margin)
        }
        return table
    }

    func updateUIView(_ table: UITableView, context: Context) {
        turn(table)
        context.coordinator.update(self, table)
    }

    /// The direction of the app's language, not of the iPhone's.
    private func turn(_ view: UIView) {
        view.semanticContentAttribute = direction == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
    }

    func turned(_ cell: UITableViewCell) {
        turn(cell)
        turn(cell.contentView)
        cell.selectionStyle = .none
    }

    func content(_ r: PinnedRow) -> some UIContentConfiguration {
        UIHostingConfiguration { row(r).environment(\.layoutDirection, direction) }
    }

    /// Looks like the header of a List's section, as in the lists beside it.
    func headerText() -> some UIContentConfiguration {
        var font = Font.footnote, letters: Text.Case? = .uppercase
        if #available(iOS 26, *) { font = .headline; letters = nil }
        return text(header().environment(model).textCase(letters), font)
    }

    func text(_ view: some View, _ font: Font) -> some UIContentConfiguration {
        UIHostingConfiguration {
            // Not `.secondary`: a header is in that colour already, and it would be made paler twice.
            view.font(font).foregroundStyle(Color(.secondaryLabel))
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, direction)
        }
    }
}

final class PinnedCell: UITableViewCell {
    var date = ""
}

/// What `PinnedRows` shows and does. The first section has the dates; the second the button that removes them.
@MainActor
final class PinnedRowsSource<Row: View, Header: View>: NSObject, UITableViewDataSource, UITableViewDelegate {
    private var view: PinnedRows<Row, Header>
    private var rows: [PinnedRow]

    init(_ view: PinnedRows<Row, Header>) {
        self.view = view
        rows = view.rows
    }

    func update(_ new: PinnedRows<Row, Header>, _ table: UITableView) {
        let footer = view.footer
        view = new
        // Days pinned or unpinned in the month above. A row moved or removed here is in `rows` already.
        let change = new.rows.map(\.date).difference(from: rows.map(\.date))
        if change.isEmpty {
            rows = new.rows
        } else {
            table.performBatchUpdates {
                rows = new.rows
                for c in change {
                    switch c {
                    case .remove(let i, _, _): table.deleteRows(at: [IndexPath(row: i, section: 0)], with: .fade)
                    case .insert(let i, _, _): table.insertRows(at: [IndexPath(row: i, section: 0)], with: .fade)
                    }
                }
            }
        }
        // The days from the row before, names and columns, without a reload, which would end a drag. By
        // date, as a row being dragged past others is not at its place in `rows`.
        table.visibleCells.forEach(fill)
        table.headerView(forSection: 0)?.contentConfiguration = view.headerText()
        // Only when a second date comes or goes, never during a drag.
        if footer != view.footer { table.reloadSections([0], with: .automatic) }
    }

    private func fill(_ cell: UITableViewCell) {
        guard let cell = cell as? PinnedCell, let r = rows.first(where: { $0.date == cell.date }) else { return }
        cell.contentConfiguration = view.content(r)
    }

    /// A row that was made ready beside the screen may be from before the last change.
    func tableView(_ table: UITableView, willDisplay cell: UITableViewCell, forRowAt path: IndexPath) { fill(cell) }

    func numberOfSections(in table: UITableView) -> Int { view.clearAll == nil ? 1 : 2 }

    func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? rows.count : 1 }

    func tableView(_ table: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        if path.section == 0 {
            let cell = table.dequeueReusableCell(withIdentifier: "pin", for: path)
            view.turned(cell)
            (cell as? PinnedCell)?.date = rows[path.row].date
            cell.contentConfiguration = view.content(rows[path.row])
            return cell
        }
        let cell = table.dequeueReusableCell(withIdentifier: "clearAll", for: path)
        view.turned(cell)
        let title = view.clearAll ?? "", model = view.model
        cell.contentConfiguration = UIHostingConfiguration {
            Button(title, role: .destructive) { withAnimation { model.clearPins() } }
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("clearAll")
        }
        return cell
    }

    func tableView(_ table: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard section == 0 else { return nil }
        let header = table.dequeueReusableHeaderFooterView(withIdentifier: "text")
        header?.contentConfiguration = view.headerText()
        return header
    }

    func tableView(_ table: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard section == 0, let hint = view.footer else { return nil }
        let footer = table.dequeueReusableHeaderFooterView(withIdentifier: "text")
        footer?.contentConfiguration = view.text(Text(hint), .footnote)
        return footer
    }

    // MARK: moving and removing

    func tableView(_ table: UITableView, canEditRowAt path: IndexPath) -> Bool { path.section == 0 }
    func tableView(_ table: UITableView, canMoveRowAt path: IndexPath) -> Bool { path.section == 0 }

    func tableView(_ table: UITableView, editingStyleForRowAt path: IndexPath) -> UITableViewCell.EditingStyle {
        path.section == 0 ? .delete : .none
    }

    func tableView(_ table: UITableView, targetIndexPathForMoveFromRowAt from: IndexPath,
                   toProposedIndexPath to: IndexPath) -> IndexPath {
        to.section == 0 ? to : IndexPath(row: rows.count - 1, section: 0)
    }

    func tableView(_ table: UITableView, moveRowAt from: IndexPath, to: IndexPath) {
        // Should a date jump back again: whether iOS reported a drop.
        Logger(subsystem: "org.gahshomar.Gahshomar", category: "pins").notice("row \(from.row) dropped at \(to.row)")
        guard from != to else { return }
        rows.insert(rows.remove(at: from.row), at: to.row)
        // The place is counted before the row is taken out.
        view.model.movePins(from: [from.row], to: to.row > from.row ? to.row + 1 : to.row)
    }

    func tableView(_ table: UITableView, commit style: UITableViewCell.EditingStyle, forRowAt path: IndexPath) {
        guard style == .delete, path.section == 0 else { return }
        rows.remove(at: path.row)
        table.deleteRows(at: [path], with: .automatic)
        view.model.removePins(at: [path.row])
    }
}
