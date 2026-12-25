import GahshomarKit
import SwiftUI

/// "Add to My Calendar": puts the chosen events, one all-day event per year, into a calendar on this
/// device. An .ics file of the same dates, for a computer, is the second choice.
struct ExportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>?
    @State private var years = 20
    @State private var reminders = true
    @State private var choosing: Choice?
    @State private var outcome: Outcome?
    @State private var told = false
    @State private var device = DeviceCalendars()

    /// What to add and the calendars to choose from.
    struct Choice: Identifiable {
        let id = UUID()
        let dates: [CalendarDate], spellings: [CalendarDate], targets: [DeviceCalendars.Target]
    }

    enum Outcome {
        case added(dates: Int, calendar: String), noAccess, failed(String)
    }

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
                            // Plain buttons otherwise ignore taps in the empty part of a wide row.
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(ids.contains(e.id) ? .isSelected : [])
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
                Section(t.fileNote) {
                    ForEach(Array(t.exportSteps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(f.num(i + 1)).foregroundStyle(.secondary).monospacedDigit()
                            (Text(s.0).bold() + Text(" " + s.1)).font(.subheadline)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button {
                        let picked = events.map(\.id).filter(ids.contains)
                        let dates = model.calendarDates(ids: picked, years: years, reminders: reminders)
                        let spellings = model.calendarDatesInAllLanguages(ids: picked, years: years, reminders: reminders)
                        Task { await choose(dates, spellings) }
                    } label: {
                        Label(t.toCalendar, systemImage: "calendar.badge.plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(ids.isEmpty)
                    .accessibilityIdentifier("toCalendar")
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
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("shareIcs")
                }
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .sheet(item: $choosing) { c in
                CalendarChoice(targets: c.targets) { target in
                    choosing = nil
                    Task { await add(c, to: target) }
                }
                .inLanguage(model.prefs.lang)
            }
            .alert(title(t), isPresented: $told, presenting: outcome) { o in
                if case .noAccess = o {
                    Button(t.openSettings) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Button(t.close, role: .cancel) {}.accessibilityIdentifier("outcomeClose")
            } message: { o in
                switch o {
                case let .added(n, name): Text(t.addedNote(f.num(n), name))
                case .noAccess: Text(t.noAccessNote)
                case let .failed(why): Text(why)
                }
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

    private func title(_ t: Strings) -> String {
        switch outcome {
        case .noAccess: t.noAccess
        case .failed: t.notAdded
        default: t.added
        }
    }

    private func choose(_ dates: [CalendarDate], _ spellings: [CalendarDate]) async {
        guard await device.allowed() else {
            outcome = .noAccess
            told = true
            return
        }
        choosing = Choice(dates: dates, spellings: spellings, targets: await device.targets(newName: model.t.app))
    }

    private func add(_ choice: Choice, to target: DeviceCalendars.Target) async {
        do {
            let count = try await device.write(choice.dates, spellings: choice.spellings, to: target, known: Set(model.events.map(\.id)), today: model.today)
            outcome = .added(dates: count, calendar: target.name)
        } catch {
            outcome = .failed(error.localizedDescription)
        }
        // The list closes first: iOS shows no alert over a sheet that is going away.
        try? await Task.sleep(for: .milliseconds(600))
        told = true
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

/// The calendars that dates can be added to, by account.
private struct CalendarChoice: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let targets: [DeviceCalendars.Target]
    let pick: (DeviceCalendars.Target) -> Void

    var body: some View {
        let t = model.t
        NavigationStack {
            List {
                Section {
                    ForEach(targets) { c in
                        Button { pick(c) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(c.name).foregroundStyle(.primary)
                                Text(c.calendar == nil ? t.newCalendar : c.account).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(c.calendar == nil ? "calendar-new" : "calendar-\(c.name)")
                    }
                } footer: {
                    Text(t.googleNote)
                }
            }
            .navigationTitle(t.chooseCalendar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t.cancel) { dismiss() }.accessibilityIdentifier("cancelCalendar") }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
