import GahshomarKit
import SwiftUI
import UniformTypeIdentifiers

/// "Add to My Calendar": writes the chosen events, one all-day event per year, as an .ics file the
/// user saves and then imports into Calendar, Google Calendar or Outlook.
struct ExportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>?
    @State private var years = 20
    @State private var reminders = true
    @State private var saving = false

    var body: some View {
        let t = model.t, f = model.fmt
        let events = model.events
        let ids = picked ?? Set(events.map(\.id))
        let export = ids.isEmpty ? nil : model.exportICS(ids: events.map(\.id).filter(ids.contains), years: years, reminders: reminders)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(t.exportTitle).font(.headline)
                Text(t.exportIntro).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 4)
            .layoutPriority(1) // the intro keeps its lines; the form below scrolls
            Form {
                Section(t.events) {
                    ForEach(events, id: \.id) { e in
                        Toggle(isOn: Binding(get: { ids.contains(e.id) }, set: { on in
                            var s = ids
                            if on { s.insert(e.id) } else { s.remove(e.id) }
                            picked = s
                        })) {
                            HStack {
                                Circle().fill(Color.orange).frame(width: 7, height: 7)
                                Text(f.title(e))
                                Spacer()
                                Text(everyText(event: e, lang: f.lang.core, names: f.names)).foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .accessibilityIdentifier("exportEvent-\(e.id)")
                    }
                }
                Section {
                    Picker(t.yearsAhead, selection: $years) {
                        ForEach([5, 10, 20, 30, 50], id: \.self) { Text(t.yearsN(f.num($0))).tag($0) }
                    }
                    .accessibilityIdentifier("exportYears")
                    Toggle(t.includeReminders, isOn: $reminders)
                        .accessibilityIdentifier("exportReminders")
                } footer: {
                    Group {
                        if let export {
                            Text(t.exportSummary(f.num(Int(export.events)), f.num(Int(export.dates)), f.long(export.until, model.cal)))
                                .fontWeight(.semibold)
                        } else {
                            Text(t.pickOne).foregroundStyle(.red)
                        }
                    }
                    .accessibilityIdentifier("exportSummary")
                }
                Section(t.steps) {
                    ForEach(Array(t.exportSteps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(f.num(i + 1) + ".").foregroundStyle(.secondary).monospacedDigit()
                            (Text(s.0).bold() + Text(" " + s.1)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Button(t.close) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("close")
                Spacer()
                Button(MacWords.saveIcs(t)) { saving = true }
                    .keyboardShortcut(.defaultAction)
                    .disabled(export == nil)
                    .accessibilityIdentifier("saveIcs")
            }
            .padding(20)
        }
        .frame(width: 520, height: 640)
        .fileExporter(isPresented: $saving, document: TextFile(text: export?.text ?? "", type: .ics),
                      contentType: .ics, defaultFilename: "Gahshomar.ics") { _ in }
    }
}

/// A text file to save with the system's Save panel (.ics export, backups).
struct TextFile: FileDocument {
    static var readableContentTypes: [UTType] { [.ics, .json] }
    let text: String
    let type: UTType

    init(text: String, type: UTType) {
        self.text = text
        self.type = type
    }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
        type = configuration.contentType
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

extension UTType {
    /// iCalendar (.ics).
    static var ics: UTType { UTType(filenameExtension: "ics", conformingTo: .calendarEvent) ?? .calendarEvent }
}

extension MacWords {
    static func saveIcs(_ t: Strings) -> String {
        t.app == AppLang.fa.strings.app ? "ذخیرهٔ فایل \u{2066}.ics\u{2069}" : "Save .ics File…"
    }
}
