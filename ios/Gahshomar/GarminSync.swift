import ConnectIQ
import Foundation
import GahshomarKit
import Observation

/// Sends the events and settings to the Gahshomar app on Garmin watches (Connect IQ Mobile SDK).
/// The person picks the watches once in Garmin Connect, which hands them back through the
/// `gahshomar-ciq` URL scheme; the app then talks to them over Bluetooth. Without Garmin Connect,
/// a chosen watch or the watch app, this does nothing.
@Observable
final class GarminSync: NSObject, IQDeviceEventDelegate {
    static let shared = GarminSync()
    static let urlScheme = "gahshomar-ciq"
    private static let devicesKey = "garmin.devices"

    /// The chosen watches' names, for Settings.
    private(set) var watchNames: [String] = []
    @ObservationIgnored private var devices: [IQDevice] = []
    @ObservationIgnored private var started = false
    /// Watches that were not connected when the last message was made: they get it on connecting.
    @ObservationIgnored private var waiting = Set<UUID>()
    /// Connected watches whose Bluetooth services are found: only these can take a message.
    @ObservationIgnored private var ready = Set<UUID>()
    @ObservationIgnored private var message: [String: Any] = [:]

    /// At launch: only when watches were chosen before, so nobody else is asked for Bluetooth.
    func resume() {
        let list = Self.restore()
        guard !list.isEmpty else { return }
        start()
        use(list)
        send()
    }

    private func start() {
        guard !started else { return }
        started = true
        ConnectIQ.sharedInstance().initialize(withUrlScheme: Self.urlScheme, uiOverrideDelegate: nil)
    }

    /// Opens Garmin Connect to choose watches (it shows a prompt to install Garmin Connect when missing).
    func chooseWatches() {
        start()
        ConnectIQ.sharedInstance().showDeviceSelection()
    }

    /// Garmin Connect's answer to `chooseWatches()`. Returns false for other links.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard url.scheme == Self.urlScheme else { return false }
        start()
        guard let list = ConnectIQ.sharedInstance().parseDeviceSelectionResponse(from: url) as? [IQDevice] else { return true }
        use(list)
        Self.save(list)
        send()
        return true
    }

    func send(_ store: AppStore = DefaultsStore(Shared.defaults)) {
        guard started, !devices.isEmpty else { return }
        message = Garmin.message(store: store)
        waiting = Set(devices.map(\.uuid))
        for d in devices where ready.contains(d.uuid) {
            deliver(to: d)
        }
    }

    private func deliver(to device: IQDevice) {
        guard waiting.remove(device.uuid) != nil else { return }
        // To the released watch app and its beta: a message to one that is not installed just fails.
        for id in [Garmin.appId, Garmin.betaAppId].compactMap(UUID.init(uuidString:)) {
            // The store id only matters for opening the store page, which the app never does.
            let app = IQApp(uuid: id, store: id, device: device)
            ConnectIQ.sharedInstance().sendMessage(message, to: app, progress: nil) { _ in }
        }
    }

    private func use(_ list: [IQDevice]) {
        ConnectIQ.sharedInstance().unregister(forAllDeviceEvents: self)
        devices = list
        ready = []
        watchNames = list.map { $0.friendlyName ?? $0.modelName ?? "Garmin" }
        for d in list { ConnectIQ.sharedInstance().register(forDeviceEvents: d, delegate: self) }
    }

    func deviceStatusChanged(_ device: IQDevice, status: IQDeviceStatus) {
        if status != .connected { ready.remove(device.uuid) }
    }

    func deviceCharacteristicsDiscovered(_ device: IQDevice) {
        ready.insert(device.uuid)
        deliver(to: device)
    }

    private static func save(_ list: [IQDevice]) {
        let data = try? NSKeyedArchiver.archivedData(withRootObject: list as NSArray, requiringSecureCoding: true)
        UserDefaults.standard.set(data, forKey: devicesKey)
    }

    private static func restore() -> [IQDevice] {
        guard let data = UserDefaults.standard.data(forKey: devicesKey),
              let list = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSArray.self, IQDevice.self, NSString.self, NSUUID.self], from: data)
        else { return [] }
        return list as? [IQDevice] ?? []
    }
}
