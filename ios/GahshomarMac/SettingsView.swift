import AppKit
import GahshomarKit
import SwiftUI
import UniformTypeIdentifiers
import WidgetKit

/// The Settings window (Gahshomar > Settings…, ⌘,).
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(\.openWindow) private var openWindow
    @State private var saving = false
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        let t = model.t
        Form {
            Section {
                Picker(t.language, selection: Binding(get: { model.prefs.lang }, set: { l in
                    model.setLanguage(l)
                    // The system's own parts (menus it adds, Save panels, the window's buttons) follow from the next launch.
                    UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
                    GahshomarMacApp.setWritingDirection(rightToLeft: l.isRTL)
                    WidgetCenter.shared.reloadAllTimelines()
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
                .toggleStyle(.switch)
                .accessibilityIdentifier("occasions")
            }
            Section(t.yourEvents) {
                HStack(alignment: .center, spacing: 8) {
                    Text(t.backupNote).foregroundStyle(.secondary).font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(t.downloadBackup) { saving = true }
                        .accessibilityIdentifier("backup")
                    Button(t.restore) { importing = true }
                        .accessibilityIdentifier("restore")
                }
            }
            Section(t.help) {
                HStack {
                    Spacer()
                    Button(t.tourAgain) {
                        NSApp.keyWindow?.close()
                        openWindow(id: "main")
                        model.goToday()
                        tour.start()
                    }
                    .accessibilityIdentifier("tourAgain")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle(t.settings)
        .fileExporter(isPresented: $saving, document: TextFile(text: model.backupJSON(), type: .json),
                      contentType: .json, defaultFilename: "gahshomar-backup.json") { _ in }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
            guard case let .success(url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            message = model.restore(text).map { t.restored(model.fmt.num($0)) } ?? t.notBackup
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(t.done) { message = nil }
        }
    }
}
