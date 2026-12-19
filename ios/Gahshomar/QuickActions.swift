import GahshomarKit
import SwiftUI
import UIKit

/// Home Screen quick actions (touch and hold the app icon): New Yearly Event, Today, and Pinned
/// Dates with their count. Set again each time the app goes to the background.
enum QuickAction: String {
    case newEvent = "org.gahshomar.new", today = "org.gahshomar.today", pinned = "org.gahshomar.pinned"

    static let notification = Notification.Name("GahshomarQuickAction")
    /// An action chosen while the app was not running, handled once the main screen shows.
    @MainActor static var pending: QuickAction?

    @MainActor static func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard let a = QuickAction(rawValue: item.type) else { return false }
        pending = a
        NotificationCenter.default.post(name: notification, object: nil)
        return true
    }

    @MainActor static func update(_ model: AppModel) {
        let t = model.t, f = model.fmt, n = model.pins.count
        let dates = model.prefs.lang == .fa ? "\(f.num(n)) تاریخ" : (n == 1 ? "1 date" : "\(n) dates")
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(type: newEvent.rawValue, localizedTitle: t.newEvent, localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: "plus"), userInfo: nil),
            UIApplicationShortcutItem(type: today.rawValue, localizedTitle: t.today, localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: "calendar"), userInfo: nil),
            UIApplicationShortcutItem(type: pinned.rawValue, localizedTitle: t.pinnedTitle, localizedSubtitle: dates,
                                      icon: UIApplicationShortcutIcon(systemImageName: "pin"), userInfo: nil),
        ]
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { _ = MainActor.assumeIsolated { QuickAction.handle(item) } }
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(MainActor.assumeIsolated { QuickAction.handle(shortcutItem) })
    }
}
