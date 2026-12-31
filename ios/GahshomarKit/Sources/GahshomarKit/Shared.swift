import Foundation
import GahshomarCore

/// What the app and its widgets share: the app's store lives in an App Group so the widgets see
/// the same events and settings.
public enum Shared {
    public static let appGroup = "group.org.gahshomar.Gahshomar"

    /// The shared defaults (the app's own when the App Group is not available, as in unsigned builds).
    public static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
}

/// The line that iOS puts beside its own short date above the Lock Screen's clock:
/// "Thu 21 | 31 Ordibehesht 1405" (qa/decisions.yml glance-persian-only).
public enum LockLine {
    /// The date with the "|" on the side of the system's date. iOS lays the line out in the iPhone's
    /// language, and the app can have another one. Each part therefore says its own direction with
    /// characters that are not drawn: a mark and an isolate of the iPhone's direction around the
    /// line, so that the "|" comes first in that direction however iOS finds the direction of the
    /// text, and an isolate of the app's direction around the date, which keeps its day, month and
    /// year in order. Without them a Persian date has the "|" at its right end, so on an iPhone in
    /// English it stood after both dates and not between them.
    public static func text(_ date: String, rtl: Bool, systemRTL: Bool) -> String {
        let left = "\u{2066}", right = "\u{2067}", end = "\u{2069}"
        let line = systemRTL ? "\u{200F}" + right : "\u{200E}" + left
        return line + "| " + (rtl ? right : left) + date + end + end
    }

    /// The characters of direction, of which nothing is drawn: the two marks and the isolates.
    static let unseen: Set<Unicode.Scalar> = ["\u{200E}", "\u{200F}", "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}"]

    /// The text as it is read, without the characters of direction: "| 31 Ordibehesht 1405".
    public static func visible(_ text: String) -> String {
        var seen = String.UnicodeScalarView()
        seen.append(contentsOf: text.unicodeScalars.filter { !unseen.contains($0) })
        return String(seen)
    }

    /// Whether the iPhone's own screens run from right to left. `Locale` answers with the language
    /// chosen for this app, so this asks for the setting that all apps share.
    public static var systemIsRTL: Bool {
        #if canImport(Darwin)
        let all = CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication,
                                         kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
        #else
        let all: [String]? = nil
        #endif
        if let all, !all.isEmpty { return isRTL(all) }
        return isRTL(Locale.preferredLanguages)
    }

    /// Whether iOS's own screens run from right to left for these preferred languages. iOS has its
    /// screens in Arabic, Hebrew and Urdu, and not in Persian (Apple's list of system languages,
    /// read 2026-12-31): with Persian first, the iPhone is in the next language of the list and the
    /// Lock Screen runs as that one does. So other languages written from right to left are passed over.
    static func isRTL(_ languages: [String]) -> Bool {
        for tag in languages {
            guard let base = tag.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) else { continue }
            if ["ar", "he", "iw", "ur"].contains(base) { return true }
            if Locale.Language(identifier: tag).characterDirection != .rightToLeft { return false }
        }
        return false
    }
}

/// A read-only view of the app's data for the widgets.
public struct GlanceData {
    public let lang: AppLang
    public let fmt: Fmt
    public let weekStart: Weekday
    public let occasions: Bool
    public let book: EventBook

    public init(store: AppStore = DefaultsStore(Shared.defaults), languages: [String] = Locale.preferredLanguages) {
        let p = Prefs.read(store.string(forKey: AppModel.Keys.prefs), defaults: Prefs.defaults(for: languages))
        lang = p.lang
        fmt = Fmt(lang: p.lang, names: p.names)
        weekStart = .from(index: p.week)
        occasions = p.occasions
        book = store.string(forKey: AppModel.Keys.events).flatMap { try? EventBook.fromJson(json: $0) } ?? EventBook()
    }

    public struct Upcoming: Identifiable, Sendable {
        public let id: String
        public let kind: ItemKind
        public let title: String
        /// "28 Azar · Tomorrow", "30 Azar · in 3 days" (Persian date only).
        public let when: String
        /// Days from today.
        public let days: Int

        public init(id: String, kind: ItemKind, title: String, when: String, days: Int) {
            self.id = id
            self.kind = kind
            self.title = title
            self.when = when
            self.days = days
        }
    }

    /// The next `count` events and occasions from `today`, each once, within `days` days
    /// (Coming up's 60 by default).
    public func upcoming(from today: String, count: Int, days: UInt32 = comingUpDays()) -> [Upcoming] {
        let items = (try? book.upcoming(from: today, days: days, occasions: occasions)) ?? []
        var seen = Set<String>()
        var out: [Upcoming] = []
        for it in items where out.count < count {
            let key = (it.kind == .event ? "e:" : "o:") + it.id
            if !seen.insert(key).inserted { continue }
            let n = Int((try? daysBetween(from: today, to: it.date)) ?? 0)
            let title = it.kind == .event ? (book.get(id: it.id).map(fmt.title) ?? "") : fmt.occasion(it.id)
            out.append(Upcoming(id: key, kind: it.kind, title: title, when: fmt.dayMonth(it.date, .persian) + fmt.sep + left(n), days: n))
        }
        return out
    }
    /// "Today", "Tomorrow", "in 3 days".
    public func left(_ days: Int) -> String {
        let t = lang.strings
        return days == 0 ? t.todayW : days == 1 ? t.tomorrow : t.inDays(fmt.days(days))
    }
}
