import GahshomarKit
import SwiftUI

/// "Add to My Calendar": writes the chosen events, one all-day event per year, as an .ics file and
/// hands it to the share sheet (Calendar, Files, Mail…).
struct ExportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>?
    @State private var years = 20
    @State private var reminders = true

    var body: some View {
        let t = model.t, f = model.fmt
        let events = model.events
        let ids = picked ?? Set(events.map(\.id))
        let export = ids.isEmpty ? nil : model.exportICS(ids: events.map(\.id).filter(ids.contains), years: years, reminders: reminders)
        let file = export.flatMap { Self.write($0.text) }
        NavigationStack {
            Form {
                Section {
                    Text(t.exportIntro).font(.subheadline).foregroundStyle(.secondary)
                }
                Section(t.events) {
                    ForEach(events, id: \.id) { e in
                        Button {
                            var s = ids
                            if s.contains(e.id) { s.remove(e.id) } else { s.insert(e.id) }
                            picked = s
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: ids.contains(e.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(ids.contains(e.id) ? Color.accentColor : Color.secondary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(f.title(e)).foregroundStyle(.primary)
                                    Text(everyText(event: e, lang: f.lang.core, names: f.names))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            // The whole row is the button: with the plain style only drawn pixels
                            // take taps, so a tap between the texts (the row's middle on wide
                            // phones) did nothing.
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("exportEvent-\(e.id)")
                    }
                }
                Section {
                    Picker(t.yearsAhead, selection: $years) {
                        ForEach([5, 10, 20, 30, 50], id: \.self) { Text(t.yearsN(f.num($0))).tag($0) }
                    }
                    Toggle(t.includeReminders, isOn: $reminders)
                } footer: {
                    if let export {
                        Text(t.exportSummary(f.num(Int(export.events)), f.num(Int(export.dates)), f.long(export.until, model.cal)))
                            .fontWeight(.semibold)
                            .accessibilityIdentifier("exportSummary")
                    } else {
                        Text(t.pickOne).foregroundStyle(.red)
                    }
                }
                Section(t.steps) {
                    ForEach(Array(t.exportSteps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(f.num(i + 1)).foregroundStyle(.secondary).monospacedDigit()
                            (Text(s.0).bold() + Text(" " + s.1)).font(.subheadline)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Group {
                    if let file {
                        ShareLink(item: file) {
                            Label(t.shareIcs, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                        }
                    } else {
                        Button {} label: {
                            Label(t.shareIcs, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                        }
                        .disabled(true)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
                .background(.bar)
                .accessibilityIdentifier("shareIcs")
            }
            .navigationTitle(t.exportTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t.close) { dismiss() }.accessibilityIdentifier("close")
                }
            }
        }
    }

    /// The file the share sheet sends: Gahshomar.ics in a folder of its own.
    static func write(_ text: String) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("export", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("Gahshomar.ics")
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
