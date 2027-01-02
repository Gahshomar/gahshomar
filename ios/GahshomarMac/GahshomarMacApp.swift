import AppKit
import GahshomarKit
import SwiftUI
import WidgetKit
import os

/// The Mac app: one main window (month, pinned dates, selected day), a Settings window, a menu bar
/// extra that shows today's Persian date, and a Dock tile with today's Persian day while it runs.
@main
enum Main {
    static func main() {
        GahshomarMacApp.prepare()
        GahshomarMacApp.main()
    }
}

struct GahshomarMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel
    @State private var tour = Tour()
    @State private var ui = WindowState()
    private let options = LaunchOptions()

    /// Runs before AppKit starts: AppKit reads the writing direction once, when the app is created,
    /// so Persian must be known here for the window buttons and toolbar to sit right to left.
    static func prepare() {
        let args = LaunchOptions()
        // A test's reset happens in init; here it only means "no saved language".
        let saved = args.reset ? nil : Shared.defaults.string(forKey: AppModel.Keys.prefs)
        rightToLeftAtLaunch = Prefs.read(saved, defaults: .defaults(for: Locale.preferredLanguages)).lang.isRTL
        setWritingDirection(rightToLeft: rightToLeftAtLaunch)
    }

    private static var rightToLeftAtLaunch = false

    /// AppKit reads these from the app's saved preferences (registered defaults are not enough), so
    /// they are stored; a language changed in Settings turns the window around from the next launch.
    static func setWritingDirection(rightToLeft: Bool) {
        for key in ["NSForceRightToLeftWritingDirection", "AppleTextDirection"] {
            if rightToLeft { UserDefaults.standard.set(true, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }

    init() {
        let args = options
        if args.reset {
            UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "org.gahshomar.Gahshomar")
            Shared.defaults.removePersistentDomain(forName: Shared.appGroup)
            Self.setWritingDirection(rightToLeft: Self.rightToLeftAtLaunch)
        }
        let store = DefaultsStore(Shared.defaults)
        let languages = Locale.preferredLanguages
        if args.demo { Demo.seed(store, lang: AppLang.detect(languages).lang) }
        if args.reset, let pins = args.pins {
            store.set("[" + pins.map { "\"\($0)\"" }.joined(separator: ",") + "]", forKey: AppModel.Keys.pins)
        }
        let clock: () -> String = args.today.map { d in { d } } ?? AppModel.localToday
        let m = AppModel(store: store, languages: languages, clock: clock)
        if args.noTour { m.tourSeen = true }
        if let day = args.select { m.select(day) }
        _model = State(initialValue: m)
        AppDelegate.model = m
    }

    var body: some Scene {
        let t = model.t
        Window(t.app, id: "main") {
            Group {
                if options.widgets { WidgetGallery(today: model.today) } else { MainView() }
            }
            .modifier(AppEnvironment(model: model, tour: tour, ui: ui, appearance: options.appearance))
            .background(WindowConfigurator(size: options.windowSize))
        }
        .defaultSize(width: 1180, height: 680)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands { AppCommands(model: model, tour: tour, ui: ui) }

        Settings {
            SettingsView()
                .modifier(AppEnvironment(model: model, tour: tour, ui: ui, appearance: options.appearance))
        }

        MenuBarExtra {
            MenuBarPanel()
                .modifier(AppEnvironment(model: model, tour: tour, ui: ui, appearance: options.appearance))
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

/// What every window gets: the model, the language's direction and locale, light or dark (tests).
struct AppEnvironment: ViewModifier {
    let model: AppModel
    let tour: Tour
    let ui: WindowState
    let appearance: ColorScheme?

    func body(content: Content) -> some View {
        content
            .environment(model)
            .environment(tour)
            .environment(ui)
            .environment(\.layoutDirection, model.prefs.lang.isRTL ? .rightToLeft : .leftToRight)
            .environment(\.locale, model.prefs.lang.locale)
            .preferredColorScheme(appearance)
    }
}

/// Which sheet the main window shows (the menu bar panel and the menus open them too).
@MainActor
@Observable
final class WindowState {
    enum Sheet: Identifiable {
        case editor(YearlyEvent, isNew: Bool)
        case export

        var id: String {
            switch self {
            case let .editor(e, _): "editor-\(e.id)"
            case .export: "export"
            }
        }
    }

    var sheet: Sheet?
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var model: AppModel?
    private var timer: Timer?
    /// The day that the desktop widgets were last asked to reload for.
    private var widgetsDay = ""

    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        GahshomarShortcuts.tellNames() // the events' names
        refresh()
        // A new day: at midnight, after sleep, and when the time zone or clock changes (qa/decisions.yml
        // mac-turns-at-midnight). The widgets' midnights are those of the time zone they were made in.
        let nc = NotificationCenter.default, wnc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in Task { @MainActor in self.refresh() } }
        for name in [NSNotification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            nc.addObserver(forName: name, object: nil, queue: .main) { _ in Task { @MainActor in self.refresh(widgets: true) } }
        }
        wnc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in self.refresh() }
        }
        // A light check every minute too, in case a notification was missed.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in Task { @MainActor in self.refresh() } }
    }

    @MainActor
    func applicationDidBecomeActive(_ notification: Notification) { refresh() }

    /// Closing the window leaves the menu bar extra running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @MainActor
    func applicationWillResignActive(_ notification: Notification) {
        guard let m = Self.model else { return }
        // The widgets and Spotlight show the events and settings too.
        WidgetCenter.shared.reloadAllTimelines()
        Spotlight.index(m)
        GahshomarShortcuts.tellNames()
    }

    @MainActor
    private func refresh(widgets: Bool = false) {
        guard let m = Self.model else { return }
        m.refreshToday()
        DockTile.update(m)
        guard widgets || m.today != widgetsDay else { return }
        widgetsDay = m.today
        // Only the day: for testMidnight (ios/scripts/midnight-test.sh).
        Logger(subsystem: "org.gahshomar.Gahshomar", category: "midnight").notice("app \(m.today, privacy: .public)")
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Launch arguments for UI tests and screenshots (`-GahshomarToday 2026-12-18` and so on).
/// None of them is set when a person opens the app.
struct LaunchOptions {
    let reset: Bool
    let demo: Bool
    let noTour: Bool
    /// Days pinned from the start, "2026-12-28,2027-01-03" (with `-GahshomarReset`).
    let pins: [String]?
    let today: String?
    /// The day the app opens on, "1921-02-21" (UI tests).
    let select: String?
    let appearance: ColorScheme?
    let widgets: Bool
    /// The main window's size, "1180x640" (layout tests and screenshots).
    let windowSize: CGSize?

    init(_ d: UserDefaults = .standard) {
        reset = d.bool(forKey: "GahshomarReset")
        demo = d.bool(forKey: "GahshomarDemo")
        noTour = d.bool(forKey: "GahshomarNoTour")
        pins = d.string(forKey: "GahshomarPins")?.split(separator: ",").map(String.init)
        today = d.string(forKey: "GahshomarToday")
        select = d.string(forKey: "GahshomarSelect")
        widgets = d.bool(forKey: "GahshomarWidgets")
        switch d.string(forKey: "GahshomarAppearance") {
        case "dark": appearance = .dark
        case "light": appearance = .light
        default: appearance = nil
        }
        let parts = (d.string(forKey: "GahshomarWindow") ?? "").split(separator: "x").compactMap { Double($0) }
        windowSize = parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }
}

/// Gives the main window its minimum size and, for tests, an exact size and place.
struct WindowConfigurator: NSViewRepresentable {
    let size: CGSize?

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.minSize = NSSize(width: Layout.minWindowWidth, height: 560)
            w.setFrameAutosaveName("main")
            if let size {
                // Exactly this size, even past a small screen's edge (CI's display is small); a
                // window set in code is not pulled back onto the screen.
                let screen = w.screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)
                w.setFrame(NSRect(x: screen.minX, y: screen.maxY - size.height, width: size.width, height: size.height), display: true)
            }
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
