import GahshomarKit
import SwiftUI
import TipKit
import WidgetKit

@main
struct GahshomarApp: App {
    @State private var model: AppModel
    @State private var tour = Tour()
    @Environment(\.scenePhase) private var phase
    private let appearance: ColorScheme?
    private let widgetGallery: Bool

    init() {
        let args = LaunchOptions()
        if args.reset {
            UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "org.gahshomar.Gahshomar")
            Shared.defaults.removePersistentDomain(forName: Shared.appGroup)
            try? Tips.resetDatastore()
        }
        let store = DefaultsStore(Shared.defaults)
        let languages = Locale.preferredLanguages
        if args.demo {
            Demo.seed(store, lang: AppLang.detect(languages).lang)
        }
        let clock: () -> String = args.today.map { d in { d } } ?? AppModel.localToday
        let m = AppModel(store: store, languages: languages, clock: clock)
        if args.noTour { m.tourSeen = true }
        _model = State(initialValue: m)
        appearance = args.appearance
        widgetGallery = args.widgets
        try? Tips.configure([.displayFrequency(.immediate)])
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if widgetGallery { WidgetGallery(today: model.today) } else { RootView() }
            }
                .environment(model)
                .environment(tour)
                .environment(\.layoutDirection, model.prefs.lang.isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, model.prefs.lang.locale)
                .preferredColorScheme(appearance)
        }
        .onChange(of: phase) { _, p in
            if p == .active { model.refreshToday() }
            // The widgets show the events and settings too.
            if p == .background { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}

/// Launch arguments for UI tests and screenshots (`-GahshomarToday 2026-12-18` and so on).
/// None of them is set when a person opens the app.
struct LaunchOptions {
    let reset: Bool
    let demo: Bool
    let noTour: Bool
    let today: String?
    let appearance: ColorScheme?
    let widgets: Bool

    init(_ d: UserDefaults = .standard) {
        reset = d.bool(forKey: "GahshomarReset")
        demo = d.bool(forKey: "GahshomarDemo")
        noTour = d.bool(forKey: "GahshomarNoTour")
        today = d.string(forKey: "GahshomarToday")
        widgets = d.bool(forKey: "GahshomarWidgets")
        switch d.string(forKey: "GahshomarAppearance") {
        case "dark": appearance = .dark
        case "light": appearance = .light
        default: appearance = nil
        }
    }
}
