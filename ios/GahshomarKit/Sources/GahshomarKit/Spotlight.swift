import Foundation
import GahshomarCore
#if canImport(CoreSpotlight)
import CoreSpotlight
import os
import UniformTypeIdentifiers
#endif

/// The device's search finds your yearly events and, while they are switched on, the cultural
/// occasions (search "Yalda"); choosing one opens Gahshomar on its next date. The index is brought up
/// to date whenever the app is left, so changed and deleted events do not stay in it.
public enum Spotlight {
    public struct Item: Equatable, Sendable {
        public let id: String
        public let title: String
        /// "Monday 30 Azar 1405 · Occasion". Not how many days are left: that would be wrong the next
        /// day, as the device shows it without asking the app.
        public let detail: String
        /// Its next date.
        public let date: String
    }

    /// Each event and occasion once, on its next date within a year.
    @MainActor
    static func items(_ model: AppModel) -> [Item] {
        let f = model.fmt, t = model.t
        let next = (try? model.book.upcoming(from: model.today, days: 366, occasions: model.prefs.occasions)) ?? []
        var seen = Set<String>()
        return next.compactMap { it in
            let key = (it.kind == .event ? "e:" : "o:") + it.id
            guard seen.insert(key).inserted else { return nil }
            let title = it.kind == .event ? (model.event(it.id).map(f.title) ?? "") : f.occasion(it.id)
            let kind = it.kind == .event ? t.yearlyEvent : t.occasion
            return Item(id: key + "@" + it.date, title: title,
                        detail: f.weekday(it.date) + " " + f.long(it.date, .persian) + f.sep + kind, date: it.date)
        }
    }

    /// The date in an item's id.
    static func date(ofItem id: String) -> String? {
        id.range(of: "@", options: .backwards).map { String(id[$0.upperBound...]) }
    }

    #if canImport(CoreSpotlight)
    public static let activityType = CSSearchableItemActionType
    private static let domain = "org.gahshomar.events"
    private static let recordKey = "search.items"

    /// `picture` draws a date as an item's image (PNG); without it the device shows the app's icon.
    /// `done` is called, on any thread, when the index is written.
    @MainActor
    public static func index(_ model: AppModel, picture: ((String) -> Data?)? = nil, done: @escaping @Sendable () -> Void = {}) {
        let found = items(model).map { it in
            let attrs = CSSearchableItemAttributeSet(contentType: .content)
            attrs.title = it.title
            // Developers report items not found without it since iOS 17 (developer.apple.com/forums/thread/734996).
            attrs.displayName = it.title
            attrs.contentDescription = it.detail
            attrs.keywords = [it.title, "Gahshomar", "گاه‌شمار"]
            attrs.thumbnailData = picture?(it.date)
            return CSSearchableItem(uniqueIdentifier: it.id, domainIdentifier: domain, attributeSet: attrs)
        }
        let index = CSSearchableIndex.default(), log = Logger(subsystem: "org.gahshomar.Gahshomar", category: "search")
        // What was in it before: only what is gone since is taken out, so that the rest can be found all
        // the time. Without a record (the first time) all of the app's items make way. An item leaves the
        // record only once it has left the index; if that fails or the app ends first, the next time does it.
        let now = found.map(\.uniqueIdentifier)
        let write: @Sendable ([String]) -> Void = { gone in
            index.indexSearchableItems(found) { error in
                log.notice("search has \(found.count) items, error: \(String(describing: error), privacy: .public)")
                if gone.isEmpty { done(); return }
                index.deleteSearchableItems(withIdentifiers: gone) { error in
                    DispatchQueue.main.async {
                        if let error { log.error("search keeps deleted items: \(error, privacy: .public)") } else {
                            let kept = UserDefaults.standard
                            kept.set((kept.stringArray(forKey: recordKey) ?? []).filter { !gone.contains($0) }, forKey: recordKey)
                        }
                        done()
                    }
                }
            }
        }
        if let before = UserDefaults.standard.stringArray(forKey: recordKey) {
            let gone = before.filter { !now.contains($0) }
            UserDefaults.standard.set(gone + now, forKey: recordKey)
            write(gone)
        } else {
            index.deleteSearchableItems(withDomainIdentifiers: [domain]) { error in
                DispatchQueue.main.async {
                    if error == nil { UserDefaults.standard.set(now, forKey: recordKey) }
                    write([])
                }
            }
        }
    }

    /// The date of the item chosen in the device's search.
    public static func date(of activity: NSUserActivity) -> String? {
        (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String).flatMap(date(ofItem:))
    }
    #endif
}
