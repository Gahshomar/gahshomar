import Foundation
import GahshomarKit
import WatchConnectivity

/// Sends the events, pins and settings to the Apple Watch app (the latest copy wins).
final class PhoneWatchSync: NSObject, WCSessionDelegate {
    static let shared = PhoneWatchSync()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ store: AppStore = DefaultsStore(Shared.defaults)) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        var context: [String: Any] = [:]
        for k in [AppModel.Keys.events, AppModel.Keys.prefs, AppModel.Keys.pins] {
            if let v = store.string(forKey: k) { context[k] = v }
        }
        try? WCSession.default.updateApplicationContext(context)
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
