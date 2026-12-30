import Foundation
import GahshomarKit
import Observation
import OSLog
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
        let problem = error.map { ", error \($0.localizedDescription)" } ?? ""
        let when = "at the start (active \(state == .activated)\(problem))"
        Task { @MainActor in self.store(strings, when) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let strings = context.compactMapValues { $0 as? String }
        Task { @MainActor in self.store(strings, "while open") }
    }

    private func store(_ values: [String: String], _ when: String) {
        let new = PhoneData.receive(values, into: DefaultsStore(Shared.defaults))
        // Read by ios/scripts/watch-sync-test.sh: whether the iPhone's data reached the watch at all,
        // when, and whether it was new to it. The iPhone logs the same size when it sends
        // (ios/Gahshomar/WatchSync.swift): an old copy handed over again at the start mostly has another size.
        let events = values[AppModel.Keys.events]?.utf8.count ?? -1
        Logger(subsystem: "org.gahshomar.Gahshomar", category: "watch")
            .notice("from the iPhone \(when, privacy: .public): \(values.count) values, events of \(events) bytes, new \(new)")
        guard new else { return }
        revision += 1
        WidgetCenter.shared.reloadAllTimelines()
    }
}
