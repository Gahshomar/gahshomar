import GahshomarKit
import SwiftUI

@main
struct GahshomarApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel
    @State private var tour = Tour()
    @Environment(\.scenePhase) private var phase
    private let appearance: ColorScheme?
    private let widgetGallery: Bool
    private let width: Double?
    /// Only for the UI test of the search.
    private let searchProbe: SearchProbe?

    init() {
        let args = LaunchOptions()
        if args.reset {
            UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "org.gahshomar.Gahshomar")
            Shared.defaults.removePersistentDomain(forName: Shared.appGroup)
        }
        let store = DefaultsStore(Shared.defaults)
        let languages = Locale.preferredLanguages
        if args.demo {
            Demo.seed(store, lang: AppLang.detect(languages).lang)
        }
        if args.reset, let pins = args.pins {
            store.set("[" + pins.map { "\"\($0)\"" }.joined(separator: ",") + "]", forKey: AppModel.Keys.pins)
        }
        let clock: () -> String = args.today.map { d in { d } } ?? AppModel.localToday
        let m = AppModel(store: store, languages: languages, clock: clock)
        if args.noTour { m.tourSeen = true }
        if let day = args.select { m.select(day) }
        _model = State(initialValue: m)
        appearance = args.appearance
        widgetGallery = args.widgets
        if let qa = UserDefaults.standard.string(forKey: "GahshomarQuickAction") {
            QuickAction.pending = QuickAction(rawValue: "org.gahshomar." + qa) // UI tests
        }
        width = args.width
        if let word = args.searchProbe { searchProbe = SearchProbe(word) } else { searchProbe = nil }
        Self.turnBars(m.prefs.lang)
        PhoneWatchSync.shared.start()
        GahshomarShortcuts.tellNames()
    }

    /// Navigation bars made from now on run in this language's direction. On their own they follow the
    /// language the app was started in, not the one chosen since.
    static func turnBars(_ lang: AppLang) {
        let direction: UISemanticContentAttribute = lang.isRTL ? .forceRightToLeft : .forceLeftToRight
        UINavigationBar.appearance().semanticContentAttribute = direction
    }

    /// The same for the direction that UIKit hands on to what is put over the app. An alert's text does
    /// not follow it: it keeps its side until the app is opened anew.
    private static func turnScenes(_ lang: AppLang) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.traitOverrides.layoutDirection = lang.isRTL ? .rightToLeft : .leftToRight
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if widgetGallery, UserDefaults.standard.bool(forKey: "GahshomarWidgetStates") {
                    SmallWidgetStates()
                } else if widgetGallery {
                    WidgetGallery(today: model.today)
                } else {
                    RootView()
                }
            }
                .environment(model)
                .environment(tour)
                .environment(searchProbe)
                .inLanguage(model.prefs.lang)
                .preferredColorScheme(appearance)
                .onChange(of: model.prefs.lang, initial: true) { _, l in
                    Self.turnScenes(l)
                    // Told at once: told only when the app was left, Control Center could still be in the
                    // old language ten seconds later (iOS 26 and 27).
                    MidnightRefresh.reload()
                }
                // A new day or a changed clock while the app is open. For a suspended app iOS keeps this until
                // the app comes back: then the control is asked to reload.
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    MidnightRefresh.reload()
                }
                .modifier(TestWidth(width: width))
                .overlay(alignment: .bottom) {
                    if let searchProbe { SearchProbeLine(probe: searchProbe) }
                }
        }
        // iOS lists "Days Until Event" once for each event, by its name. Told at once, not when the app is
        // left: a deleted event was still found then (iOS 27). Later only while iOS has not answered (NameTeller).
        .onChange(of: model.events.map(model.fmt.title)) { _, _ in GahshomarShortcuts.tellNames() }
        .onChange(of: phase) { _, p in
            if p == .active { model.refreshToday() }
            // The widgets show the events and settings too.
            if p == .background {
                QuickAction.update(model)
                // Time to finish: suspended half way, the search would find nothing.
                let time = BackgroundTime()
                time.begin()
                Spotlight.index(model, picture: { SearchPicture.png($0, model.fmt) }, done: {
                    Task { @MainActor in time.end() }
                })
                PhoneWatchSync.shared.send(DefaultsStore(Shared.defaults))
                MidnightRefresh.reload()
                MidnightRefresh.schedule()
            }
        }
        .backgroundTask(.appRefresh(MidnightRefresh.id)) {
            MidnightRefresh.schedule()
            MidnightRefresh.reload()
        }
    }
}

extension View {
    /// The language chosen in the app, with its direction. Sheets and popovers need it again: they start
    /// with the direction of the language the app was opened in.
    func inLanguage(_ lang: AppLang) -> some View {
        environment(\.layoutDirection, lang.isRTL ? .rightToLeft : .leftToRight)
            .environment(\.locale, lang.locale)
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
    /// Lays the app out in a strip this many points wide at the window's left edge, with the size
    /// class iPadOS gives a Split View or Slide Over window of that width (layout tests).
    let width: Double?
    /// A word of an event's title: the app says on screen whether it is in the device's search (SearchProbe.swift).
    let searchProbe: String?

    init(_ d: UserDefaults = .standard) {
        reset = d.bool(forKey: "GahshomarReset")
        demo = d.bool(forKey: "GahshomarDemo")
        noTour = d.bool(forKey: "GahshomarNoTour")
        pins = d.string(forKey: "GahshomarPins")?.split(separator: ",").map(String.init)
        today = d.string(forKey: "GahshomarToday")
        select = d.string(forKey: "GahshomarSelect")
        widgets = d.bool(forKey: "GahshomarWidgets")
        width = d.double(forKey: "GahshomarWidth") > 0 ? d.double(forKey: "GahshomarWidth") : nil
        searchProbe = d.string(forKey: "GahshomarSearchProbe")
        switch d.string(forKey: "GahshomarAppearance") {
        case "dark": appearance = .dark
        case "light": appearance = .light
        default: appearance = nil
        }
    }
}

/// See `LaunchOptions.width`. iPadOS gives the regular width class from about 678 points (half of
/// a 13-inch iPad in landscape) and the compact one below (Slide Over, a third, half of an 11-inch).
struct TestWidth: ViewModifier {
    let width: Double?

    func body(content: Content) -> some View {
        if let w = width {
            HStack(spacing: 0) {
                content
                    .frame(width: w)
                    .environment(\.horizontalSizeClass, w >= 678 ? .regular : .compact)
                    .clipped()
                Rectangle().fill(Color(.systemGray3)).ignoresSafeArea()
            }
            .environment(\.layoutDirection, .leftToRight)
        } else {
            content
        }
    }
}

/// Time that iOS gives the app to finish something after it is left, until `end` or until iOS wants it back.
@MainActor
private final class BackgroundTime {
    private var task = UIBackgroundTaskIdentifier.invalid

    func begin() {
        task = UIApplication.shared.beginBackgroundTask { self.end() }
    }

    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
