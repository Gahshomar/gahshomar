import GahshomarKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        let t = model.t
        NavigationStack {
            Form {
                Section {
                    Picker(t.language, selection: Binding(get: { model.prefs.lang }, set: { l in
                        model.setLanguage(l)
                        // System parts of the app (share sheet, file picker) follow from the next launch.
                        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
                    })) {
                        ForEach(AppLang.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    .accessibilityIdentifier("language")
                    Picker(t.weekStartsOn, selection: Binding(get: { model.prefs.week }, set: { model.setWeekStart($0) })) {
                        ForEach([6, 0, 1], id: \.self) { Text(t.weekdays[$0] ?? "").tag($0) }
                    }
                    .accessibilityIdentifier("weekStart")
                    Picker(t.monthNames, selection: Binding(get: { model.prefs.afghanNames }, set: { model.setAfghanNames($0) })) {
                        Text(t.namesIranian).tag(false)
                        Text(t.namesAfghan).tag(true)
                    }
                    .accessibilityIdentifier("monthNames")
                }
                Section(t.show) {
                    Toggle(isOn: Binding(get: { model.prefs.occasions }, set: { model.setOccasions($0) })) {
                        HStack(spacing: 8) {
                            Circle().fill(Color.purple).frame(width: 8, height: 8)
                            Text(t.occasions)
                        }
                    }
                    .accessibilityIdentifier("occasions")
                }
                Section {
                    Button(t.chooseGarmin) { GarminSync.shared.chooseWatches() }
                        .accessibilityIdentifier("chooseGarmin")
                    ForEach(GarminSync.shared.watchNames, id: \.self) { name in
                        Text(name)
                    }
                } header: {
                    Text(t.garmin)
                } footer: {
                    Text(t.garminNote)
                }
                Section {
                    if let url = Self.backupFile(model.backupJSON()) {
                        ShareLink(item: url) { Text(t.downloadBackup) }
                            .accessibilityIdentifier("backup")
                    }
                    Button(t.restore) { importing = true }
                        .accessibilityIdentifier("restore")
                } header: {
                    Text(t.yourEvents)
                } footer: {
                    Text(t.backupNote)
                }
                Section(t.help) {
                    Button(t.tourAgain) {
                        dismiss()
                        Task {
                            try? await Task.sleep(for: .milliseconds(500))
                            tour.start()
                        }
                    }
                    .accessibilityIdentifier("tourAgain")
                }
            }
            .navigationTitle(t.settings)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.done) { dismiss() }.accessibilityIdentifier("done")
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                guard case let .success(url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                if let n = model.restore(text) {
                    message = t.restored(model.fmt.num(n))
                } else {
                    message = t.notBackup
                }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(t.done) { message = nil }
            }
        }
    }

    static func backupFile(_ json: String) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("backup", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("gahshomar-backup.json")
        return (try? json.write(to: url, atomically: true, encoding: .utf8)) != nil ? url : nil
    }
}
