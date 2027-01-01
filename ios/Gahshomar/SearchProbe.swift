import CoreSpotlight
import GahshomarKit
import SwiftUI

/// For the UI test of the iPhone's search only, with the launch argument `-GahshomarSearchProbe Viola`:
/// whether the app's entries are in the index, in one line that the test can read. Without the argument
/// none of this is made. What the app asked and was told comes from `Spotlight.report`; `query` is what the
/// app itself finds when it asks the index for a title with the word, as the search answers that a write
/// went well minutes before anything can be found (ios.yml run 52894549735, 2026-12-31).
@MainActor
@Observable
final class SearchProbe {
    private(set) var line = ""
    @ObservationIgnored private let word: String
    @ObservationIgnored private var found = "none"
    @ObservationIgnored private var query: CSSearchQuery?
    @ObservationIgnored private var number = 0
    @ObservationIgnored private var asked = Date.distantPast

    init(_ word: String) {
        self.word = word
        Spotlight.report = Spotlight.Report()
    }

    /// Asks anew every two seconds, as long as the app is on screen.
    func watch() async {
        while !Task.isCancelled {
            // One question at a time; one without an answer for half a minute is given up.
            if query == nil || Date().timeIntervalSince(asked) > 30 { ask() }
            show()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func show() {
        let now = Spotlight.report?.line(for: word, query: found) ?? ""
        if now != line { line = now }
    }

    private func ask() {
        query?.cancel()
        number += 1
        asked = Date()
        let mine = number
        query = Self.start(word) { answer in
            Task { @MainActor in self.take(answer, of: mine) }
        }
    }

    private func take(_ answer: String, of question: Int) {
        guard question == number else { return } // given up meanwhile
        found = answer
        query = nil
        show()
    }

    /// Not on the main actor: the search calls the two handlers on a queue of its own.
    private nonisolated static func start(_ word: String, answer: @escaping @Sendable (String) -> Void) -> CSSearchQuery {
        let hits = Hits()
        let query = CSSearchQuery(queryString: "title == \"*\(word)*\"c", queryContext: CSSearchQueryContext())
        query.foundItemsHandler = { items in hits.add(items.count) }
        query.completionHandler = { error in
            if let error { answer("failed (\(error))") } else { answer(String(hits.count)) }
        }
        query.start()
        return query
    }

    private final class Hits: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func add(_ more: Int) { lock.lock(); n += more; lock.unlock() }
        var count: Int { lock.lock(); defer { lock.unlock() }; return n }
    }
}

/// The line itself. Clear, so that it is in no picture; the test reads it by its identifier.
struct SearchProbeLine: View {
    let probe: SearchProbe

    var body: some View {
        Text(verbatim: probe.line.isEmpty ? "starting" : probe.line)
            .font(.system(size: 8))
            .lineLimit(1)
            .foregroundStyle(.clear)
            .allowsHitTesting(false)
            .accessibilityIdentifier("searchProbe")
            .task { await probe.watch() }
    }
}
