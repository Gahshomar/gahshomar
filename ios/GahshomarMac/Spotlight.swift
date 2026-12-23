import CoreSpotlight
import Foundation
import GahshomarKit
import UniformTypeIdentifiers

/// Spotlight finds your yearly events and the cultural occasions (search "Yalda"); choosing one opens
/// Gahshomar on its next date. The index is rewritten whenever the app goes to the background.
enum Spotlight {
    static let activityType = CSSearchableItemActionType
    private static let domain = "org.gahshomar.events"

    @MainActor
    static func index(_ model: AppModel) {
        let f = model.fmt, t = model.t
        let items = (try? model.book.upcoming(from: model.today, days: 366, occasions: model.prefs.occasions)) ?? []
        var seen = Set<String>()
        var out: [CSSearchableItem] = []
        for it in items {
            let key = (it.kind == .event ? "e:" : "o:") + it.id
            guard seen.insert(key).inserted else { continue }
            let title = it.kind == .event ? (model.event(it.id).map(f.title) ?? "") : f.occasion(it.id)
            let attrs = CSSearchableItemAttributeSet(contentType: .content)
            attrs.title = title
            let n = Int((try? daysBetween(from: model.today, to: it.date)) ?? 0)
            let when = n == 0 ? t.todayW : n == 1 ? t.tomorrow : t.inDays(f.days(n))
            attrs.contentDescription = f.weekday(it.date) + " " + f.long(it.date, .persian) + f.sep + f.long(it.date, .gregorian)
                + f.sep + when + f.sep + (it.kind == .event ? t.events : t.occasion)
            attrs.keywords = [title, "Gahshomar", "گاه‌شمار"]
            out.append(CSSearchableItem(uniqueIdentifier: key + "@" + it.date, domainIdentifier: domain, attributeSet: attrs))
        }
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: [domain]) { _ in
            index.indexSearchableItems(out) { _ in }
        }
    }

    /// The date of the item chosen in Spotlight.
    static func date(of activity: NSUserActivity) -> String? {
        guard let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
              let at = id.range(of: "@") else { return nil }
        return String(id[at.upperBound...])
    }
}
