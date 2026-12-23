import AppKit
import GahshomarKit
import SwiftUI

/// The menu bar's menus: File (new event, export), View (calendar), Go (months, today),
/// Help (tour). Every action also has a control in the window.
struct AppCommands: Commands {
    let model: AppModel
    let tour: Tour
    let ui: WindowState
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        let t = model.t
        // The standard About window, with the full name; the menu and the Dock keep the short one.
        CommandGroup(replacing: .appInfo) {
            Button(model.prefs.lang == .fa ? "دربارهٔ \(t.app)" : "About \(t.app)") {
                NSApp.activate()
                NSApp.orderFrontStandardAboutPanel(options: [.applicationName: t.fullName])
            }
        }
        CommandGroup(replacing: .newItem) {
            Button(t.newEvent + "…") {
                openWindow(id: "main")
                ui.sheet = .editor(model.draftEvent(), isNew: true)
            }
            .keyboardShortcut("n")
            Button(t.addToCalendar + "…") {
                openWindow(id: "main")
                ui.sheet = .export
            }
            .keyboardShortcut("e")
        }
        CommandGroup(after: .sidebar) {
            calendarToggle(t.persian, .persian).keyboardShortcut("1")
            calendarToggle(t.gregorian, .gregorian).keyboardShortcut("2")
            Divider()
        }
        CommandMenu(model.prefs.lang == .fa ? "برو" : "Go") {
            Button(t.today) { withAnimation { model.goToday() } }
                .keyboardShortcut("t")
            Button(t.previousMonth) { withAnimation { model.previousMonth() } }
                .keyboardShortcut(.leftArrow)
            Button(t.nextMonth) { withAnimation { model.nextMonth() } }
                .keyboardShortcut(.rightArrow)
            Divider()
            Button(model.isPinned ? t.unpin : t.pin) { model.togglePin() }
                .keyboardShortcut("d")
        }
        CommandGroup(replacing: .help) {
            Button(t.tourAgain) {
                openWindow(id: "main")
                model.goToday()
                tour.start()
            }
        }
    }

    private func calendarToggle(_ title: String, _ c: CalendarKind) -> some View {
        Toggle(title, isOn: Binding(get: { model.cal == c }, set: { _ in withAnimation { model.setCalendar(c) } }))
    }
}
