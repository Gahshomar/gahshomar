import Foundation
import GahshomarKit
import Observation
import WatchConnectivity
import WidgetKit

/// Receives the events, pins and settings the iPhone app sends, keeps them, and redraws the
/// complications.
@MainActor
@Observable
final class WatchSync: NSObject, WCSessionDelegate {
    private(set) var revision = 0

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let strings = session.receivedApplicationContext.compactMapValues { $0 as? String }
        Task { @MainActor in self.store(strings) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let strings = context.compactMapValues { $0 as? String }
        Task { @MainActor in self.store(strings) }
    }

    private func store(_ values: [String: String]) {
        guard !values.isEmpty else { return }
        let d = Shared.defaults
        for (k, v) in values { d.set(v, forKey: k) }
        revision += 1
        WidgetCenter.shared.reloadAllTimelines()
    }
}
