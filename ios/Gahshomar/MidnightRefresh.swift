import BackgroundTasks
import SwiftUI
import WidgetKit

/// Puts the new day on the Control Center control. iOS updates a widget by its timeline, but a control only
/// when it is used, when the app asks or by a push from a server (WidgetKit, "Updating controls locally and
/// remotely"), so it would go on showing yesterday. Without a server three ways are left, and iOS
/// guarantees the time of none (qa/decisions.yml control-turns-after-midnight):
/// - a widget's timeline, asked for at midnight and a few times more that night (DayProvider), if a
///   Gahshomar widget is in use;
/// - this background refresh: iOS only promises that it does not run before the time asked for;
/// - the app itself, when it is opened or comes back (GahshomarApp).
enum MidnightRefresh {
    /// Also in Info.plist (BGTaskSchedulerPermittedIdentifiers in project.yml).
    static let id = "org.gahshomar.Gahshomar.midnight"

    static func schedule(after now: Date = Date()) {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Calendar.current.nextDate(
            after: now, matching: DateComponents(hour: 0, minute: 0, second: 5), matchingPolicy: .nextTime)
        // Fails in the simulator and when the person has turned background refresh off.
        try? BGTaskScheduler.shared.submit(request)
    }

    static func reload() {
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadAllControls() }
    }
}
