import Foundation
import GahshomarKit
import OSLog
import WatchConnectivity

/// Sends the events, pins and settings to the Apple Watch app (the latest copy wins).
final class PhoneWatchSync: NSObject, WCSessionDelegate {
    static let shared = PhoneWatchSync()
    private let log = Logger(subsystem: "org.gahshomar.Gahshomar", category: "watch")

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ store: AppStore = DefaultsStore(Shared.defaults)) {
        guard WCSession.isSupported() else { return }
        let watch = WCSession.default
        // Read by ios/scripts/watch-sync-test.sh.
        log.notice("active \(watch.activationState == .activated), paired \(watch.isPaired), app on the watch \(watch.isWatchAppInstalled)")
        guard watch.activationState == .activated, watch.isPaired, watch.isWatchAppInstalled else { return }
        var context: [String: Any] = [:]
        for k in [AppModel.Keys.events, AppModel.Keys.prefs, AppModel.Keys.pins] {
            if let v = store.string(forKey: k) { context[k] = v }
        }
        do {
            try watch.updateApplicationContext(context)
            // The size is logged on the watch too (ios/GahshomarWatch/WatchSync.swift), so the two
            // logs tell which copy the watch got.
            let events = (context[AppModel.Keys.events] as? String)?.utf8.count ?? -1
            log.notice("sent \(context.count) values, events of \(events) bytes")
        } catch {
            log.error("not sent: \(error.localizedDescription, privacy: .public)")
        }
    }

    // Also send as soon as the session is up, and when the watch app gets installed, so the
    // watch does not wait for the iPhone app's next trip to the background.
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if state == .activated { send() }
    }
    func sessionWatchStateDidChange(_ session: WCSession) { send() }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
}
