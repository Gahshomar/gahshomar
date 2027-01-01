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

    /// The items that have to leave the search: those in the app's record of what it put there
    /// that it no longer has.
    static func gone(from record: [String], now: [String]) -> [String] {
        record.filter { !now.contains($0) }
    }

    /// The record once `deleted` have left the search. One of them that the app has put back since
    /// (`newest` is what it wrote last: the occasions switched off and on again before the search
    /// answered) is in the search again and stays in the record, or nothing would take it out later.
    static func record(_ record: [String], without deleted: [String], newest: [String]) -> [String] {
        record.filter { !deleted.contains($0) || newest.contains($0) }
    }

    /// What the last call of `index` asked of the device's search, and the answers.
    public struct Report: Equatable, Sendable {
        /// Which call of `index` this is about, counted since the app was opened; 0 before the first.
        public private(set) var call = 0
        /// The titles it asked to write; none before the first call.
        public private(set) var asked: [String] = []
        /// "none" (not asked), "waiting", "ok" or "failed" with the error.
        public private(set) var write = "none"
        public private(set) var deletion = "none"
        /// The newest write's number. Only its own answer counts: one of an earlier write can come late.
        private var newestWrite = 0

        public init() {}

        /// A new call of `index`: nothing is asked yet, and answers to earlier calls no longer count.
        mutating func begin() {
            call += 1
            newestWrite += 1
            asked = []
            write = "none"
            deletion = "none"
        }

        /// Said where the write is asked for, not before: an app that waits with it has asked for nothing.
        /// Returns the write's number, for its answer.
        mutating func ask(_ titles: [String]) -> Int {
            newestWrite += 1
            asked = titles
            write = "waiting"
            return newestWrite
        }

        /// The answer to the write with this number.
        mutating func written(_ number: Int, _ answer: String) {
            if number == newestWrite { write = answer }
        }

        /// Returns the number of the call that the deletion belongs to, for its answer.
        mutating func askDeletion() -> Int {
            deletion = "waiting"
            return call
        }

        /// The answer to the deletion of this call.
        mutating func deleted(_ number: Int, _ answer: String) {
            if number == call { deletion = answer }
        }

        /// "call=1 asked=1 write=ok deletion=waiting query=0": how many of the titles have `word`, the answers,
        /// and what the app finds itself. The UI test reads it (testSearch).
        public func line(for word: String, query: String) -> String {
            "call=\(call) asked=\(asked.filter { $0.contains(word) }.count) write=\(write) deletion=\(deletion) query=\(query)"
                .replacingOccurrences(of: "\n", with: " ")
        }

        static func answer(_ error: Error?) -> String { error.map { "failed (\($0))" } ?? "ok" }
    }

    /// Only for the UI test of the search, which sets it; nil for everyone else, and then nothing is kept.
    @MainActor public static var report: Report?

    #if canImport(CoreSpotlight)
    public static let activityType = CSSearchableItemActionType
    private static let domain = "org.gahshomar.events"
    private static let recordKey = "search.items"
    /// What the last call of `index` wrote.
    @MainActor private static var newest: [String] = []

    /// `picture` draws a date as an item's image (PNG); without it the device shows the app's icon.
    /// `done` is called once the index is written and what is gone has left it.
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
        newest = now
        report?.begin()
        let titles = found.compactMap(\.attributeSet.title)
        // `done` waits for both the write and the deletion.
        let both = DispatchGroup()
        both.enter()
        // `number` is the write's in the report, nil without one.
        let write: @Sendable (String, Int?) -> Void = { when, number in
            index.indexSearchableItems(found) { error in
                log.notice("search has \(found.count) items (\(when, privacy: .public)), error: \(String(describing: error), privacy: .public)")
                if let number {
                    let answer = Report.answer(error)
                    Task { @MainActor in report?.written(number, answer) }
                }
                both.leave()
            }
        }
        if let before = UserDefaults.standard.stringArray(forKey: recordKey) {
            let out = gone(from: before, now: now)
            UserDefaults.standard.set(out + now, forKey: recordKey)
            // What is gone is taken out first and does not wait for the write. It was asked for only once
            // the search had confirmed the write of all the items, and that can take long: on the test
            // simulator 6 and 13 seconds, and once it had not come after a minute, so a deleted event was
            // never taken out and was still found (ios.yml run 52725719787, 2026-12-30). It is also asked
            // for before any later call can write the same item again, not after.
            if !out.isEmpty {
                both.enter()
                let call = report?.askDeletion()
                index.deleteSearchableItems(withIdentifiers: out) { error in
                    let answer = Report.answer(error)
                    Task { @MainActor in
                        if let call { report?.deleted(call, answer) }
                        if let error { log.error("search keeps deleted items: \(error, privacy: .public)") } else {
                            let kept = UserDefaults.standard
                            kept.set(record(kept.stringArray(forKey: recordKey) ?? [], without: out, newest: newest), forKey: recordKey)
                        }
                        both.leave()
                    }
                }
            }
            write("asked with the deletion", report?.ask(titles))
        } else {
            // The same the first time: the write is asked for straight after the deletion, not only in
            // the deletion's answer. The app is left by then, and if that answer came after iOS had taken
            // the app's time back, nothing was written until the app was opened again: a first event was
            // not found in the search in 3.6 minutes (iOS 27, ios.yml run 52809953857, 2026-12-30; the
            // cause is likely, not proven, and the lines below tell it the next time).
            // Here the deletion and the write are of the same items, and nothing says that the search
            // does them in the order they were asked. So the items are written once more in the
            // deletion's answer (same ids: it writes over them): had the deletion come second and taken
            // them out, they are back. Not if a later call has written other items since: that call
            // writes its own again, and these could hold an event deleted in between.
            log.notice("search: first time, all of the app's items make way for \(found.count)")
            both.enter()
            let call = report?.askDeletion()
            index.deleteSearchableItems(withDomainIdentifiers: [domain]) { error in
                log.notice("search: the old items made way, error: \(String(describing: error), privacy: .public)")
                let answer = Report.answer(error)
                Task { @MainActor in
                    if let call { report?.deleted(call, answer) }
                    if error == nil, newest == now {
                        UserDefaults.standard.set(now, forKey: recordKey)
                        both.enter()
                        write("again, after the old items made way", report?.ask(titles))
                    }
                    both.leave()
                }
            }
            write("asked with the deletion", report?.ask(titles))
        }
        both.notify(queue: .main) { done() }
    }

    /// The date of the item chosen in the device's search.
    public static func date(of activity: NSUserActivity) -> String? {
        (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String).flatMap(date(ofItem:))
    }
    #endif
}
