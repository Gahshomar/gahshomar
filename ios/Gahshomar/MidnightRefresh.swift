import BackgroundTasks
import SwiftUI
import WidgetKit

/// Asks iOS to wake the app soon after midnight, to put the new day on the Control Center control.
/// iOS updates a widget by its timeline, but a control only when it is used or the app asks
/// (WidgetKit, "Updating controls locally and remotely"), so it would go on showing yesterday.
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
