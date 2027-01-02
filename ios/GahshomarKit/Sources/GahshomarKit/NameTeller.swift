import Foundation

/// Tells iOS and macOS that the events' names have changed (for "Days Until Event" in Shortcuts) without piling
/// up requests. The system answers a request by asking the app for the names (EventQuery.suggestedEntities).
/// While it has not, a further change needs no further request: the answer, when it comes, has the newest names.
///
/// Why: on the iPhone SE simulator iOS 18.5 was still going through all installed apps, answered none of the
/// three requests of a launch, a new event and its deletion, and gave each up after 30 seconds. With the third
/// one the app no longer answered the UI test (ios.yml run 53325556152, 2027-01-02).
///
/// Should no answer come, the next change is told 30 seconds after the request all the same, and the ones after
/// that every ten minutes: iOS needed seven minutes that day.
public final class NameTeller: @unchecked Sendable {
    private let lock = NSLock()
    private let now: @Sendable () -> TimeInterval
    private let later: @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void
    private let ask: @Sendable () -> Void
    /// Requests since the last answer, and when the newest was made.
    private var unanswered = 0
    private var asked: TimeInterval = 0
    /// A change waits for its turn.
    private var waiting = false

    /// - Parameters:
    ///   - now: seconds of a clock that is never set back.
    ///   - later: runs something after so many seconds, away from the main thread.
    ///   - ask: the request to the system.
    public init(now: @escaping @Sendable () -> TimeInterval,
                later: @escaping @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void,
                ask: @escaping @Sendable () -> Void) {
        self.now = now
        self.later = later
        self.ask = ask
    }

    /// The names may have changed.
    public func tell() {
        lock.lock()
        defer { lock.unlock() }
        if waiting { return }
        let time = now()
        let left = unanswered == 0 ? 0 : asked + (unanswered == 1 ? 30 : 600) - time
        if left > 0 {
            waiting = true
            later(left) { self.takeTurn() }
        } else {
            unanswered += 1
            asked = time
            later(0, ask)
        }
    }

    /// The system asks for the names. To be called before they are read: a change after that is told anew.
    public func answered() {
        lock.lock()
        defer { lock.unlock() }
        unanswered = 0
        waiting = false
    }

    private func takeTurn() {
        lock.lock()
        let mine = waiting
        waiting = false
        lock.unlock()
        if mine { tell() }
    }
}
