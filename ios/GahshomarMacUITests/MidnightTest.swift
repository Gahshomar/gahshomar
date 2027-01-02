import AppKit
import GahshomarKit
import XCTest

/// The Mac app over midnight (qa/decisions.yml mac-turns-at-midnight): with its window open and untouched, then
/// with the window closed, then in another time zone. ios/scripts/midnight-test.sh sets the Mac's clock and starts
/// this alone, with MIDNIGHT=1. The days are the clock's own. Each line of the result starts with MIDNIGHT.
extension MacUITests {
    /// The app looks at the clock every minute as well, so a place that turns later than this is stale.
    private static let most: TimeInterval = 75

    func testMidnight() throws {
        continueAfterFailure = true // the three parts do not need each other
        let store = MemoryStore()
        Demo.seed(store, lang: .en)
        let data = GlanceData(store: store, languages: ["en"]) // what the app shows after GahshomarReset and GahshomarDemo

        app = XCUIApplication()
        app.launchArguments = ["-GahshomarReset", "YES", "-GahshomarDemo", "YES", "-GahshomarNoTour", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-GahshomarAppearance", "light",
                               "-GahshomarWindow", "1180x680", "-NSQuitAlwaysKeepsWindows", "NO", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        app.activate()
        guard el("grid").waitForExistence(timeout: 60) else { return XCTFail("the window did not open") }
        settle()

        // 1. The window open and untouched: the last touch is the app's start.
        let first = DayTimeline.days(ahead: 0)[0].iso
        checkWindow(data, on: first, not: nil, "1-open-before")
        XCTAssertTrue(menuBarText().contains(data.fmt.dayMonth(first, .persian)), "before midnight the menu bar says \(menuBarText())")
        var dock = dockPicture()
        guard let second = passMidnight("clock-1", from: first) else { return }
        follow("window open", data, to: second.iso, since: second.midnight, window: true, dock: dock)
        checkWindow(data, on: second.iso, not: first, "1-open-after")
        snap("midnight-1-open-after-screen", screen: true) // the menu bar and the Dock

        // 2. The window closed: only the menu bar item and the Dock are left.
        app.activate()
        window.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(el("grid").waitForNonExistence(timeout: 10), "the window did not close")
        XCTAssertNotEqual(app.state, .notRunning, "the app ended with its window")
        XCTAssertTrue(menuBarText().contains(data.fmt.dayMonth(second.iso, .persian)), "before midnight the menu bar says \(menuBarText())")
        dock = dockPicture()
        snap("midnight-2-closed-before-screen", screen: true)
        guard let third = passMidnight("clock-2", from: second.iso) else { return }
        follow("window closed", data, to: third.iso, since: third.midnight, window: false, dock: dock)
        snap("midnight-2-closed-after-screen", screen: true)
        openMenuBarPanel()
        XCTAssertEqual(text("panelDate"), data.fmt.weekday(third.iso) + " " + data.fmt.long(third.iso, .persian), "the menu bar's panel")
        snap("midnight-2-panel-screen", screen: true)
        click("panelOpen")
        XCTAssertTrue(el("grid").waitForExistence(timeout: 20), "the window did not open again")
        settle()
        checkWindow(data, on: third.iso, not: second.iso, "2-open-again")

        // 3. Another time zone with the window open: just after midnight it is still the day before in Honolulu.
        let there = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        let before = DayTimeline.days(ahead: 0, in: there)[0].iso
        guard before != third.iso else { return say("::warning title=MIDNIGHT: the time zone is not checked::It is \(third.iso) in Honolulu too") }
        dock = dockPicture()
        // Whether macOS tells its programs of the new zone at all: this test is one of them. The zone is read
        // only after that, so that reading it cannot be what is heard.
        let told = XCTNSNotificationExpectation(name: .NSSystemTimeZoneDidChange)
        say("MIDNIGHT asks for zone")
        let heard = XCTWaiter().wait(for: [told], timeout: 60) == .completed
        let changed = Date()
        NSTimeZone.resetSystemTimeZone() // this process may keep the old one otherwise
        guard NSTimeZone.system.secondsFromGMT() == there.secondsFromGMT() else {
            return say("::warning title=MIDNIGHT: the time zone is not checked::The Mac's time zone could not be changed: \(NSTimeZone.system)")
        }
        let followed = follow("another time zone", data, to: before, since: changed, window: true, dock: dock,
                              excuse: heard ? nil : "::warning title=MIDNIGHT: the time zone is not checked::macOS did not tell this test of the new time zone")
        if followed || heard { checkWindow(data, on: before, not: third.iso, "3-zone") }
        snap("midnight-3-zone-screen", screen: true)
    }

    /// A line of the result, as a step of the test: xcodebuild prints those at once, and midnight-test.sh reads
    /// them there. This runner is in a sandbox and cannot write a file for it.
    private func say(_ line: String) { XCTContext.runActivity(named: line) { _ in } }

    /// Asks midnight-test.sh for 23:58 and lives through midnight without a touch. The new day; nil when the clock was not set.
    private func passMidnight(_ clock: String, from old: String) -> (iso: String, midnight: Date)? {
        let days = DayTimeline.days(ahead: 1)
        guard days[0].iso == old else {
            XCTFail("it is \(days[0].iso) already, not \(old)")
            return nil
        }
        let midnight = days[1].date
        say("MIDNIGHT asks for \(clock)")
        // Counted, not timed: the clock jumps.
        for _ in 0..<60 where Date() < midnight.addingTimeInterval(-120) { sleep(1) }
        guard Date() >= midnight.addingTimeInterval(-120), Date() < midnight.addingTimeInterval(-30) else {
            XCTFail("midnight-test.sh did not set the clock to 23:58 in time: \(Date())")
            return nil
        }
        while Date() < midnight { usleep(200_000) }
        return (days[1].iso, midnight)
    }

    /// Waits until each place is on that day and says how late it was. One that is not in time fails, or with an
    /// `excuse` is a warning. Whether all were in time.
    @discardableResult
    private func follow(_ part: String, _ data: GlanceData, to iso: String, since moment: Date, window: Bool, dock: [Bool]?, excuse: String? = nil) -> Bool {
        var waiting: [(name: String, turned: () -> Bool)] = [("the menu bar", { self.menuBarText().contains(data.fmt.dayMonth(iso, .persian)) })]
        if window { waiting.append(("the window", { self.text("selectedDay").contains(data.fmt.long(iso, .gregorian)) })) }
        // No words in a picture: it has to be another one. The app draws it from the same day as the menu bar.
        if let dock { waiting.append(("the Dock", { self.dockDiffers(dock, self.dockPixels()) })) }
        repeat {
            waiting = waiting.filter { place in
                guard place.turned() else { return true }
                say("MIDNIGHT: \(part): \(place.name) is on \(iso), seen \(Int(Date().timeIntervalSince(moment))) s later")
                return false
            }
            usleep(300_000)
        } while !waiting.isEmpty && Date() < moment.addingTimeInterval(Self.most)
        for place in waiting {
            let late = "\(part): \(place.name) is not on \(iso) after \(Int(Self.most)) s"
            if let excuse { say("\(excuse), and \(late)") } else { XCTFail(late) }
        }
        return waiting.isEmpty
    }

    /// The whole window is that day's: weekday and both dates, the first item of Coming up with its days left, and
    /// the mark of today in the month.
    private func checkWindow(_ data: GlanceData, on iso: String, not old: String?, _ picture: String) {
        snap("midnight-\(picture)")
        guard let column = try? el("dayColumn").snapshot() else { return XCTFail("\(picture): no day column") }
        let all = words(column)
        XCTAssertTrue(all.contains(data.fmt.weekday(iso)), "\(picture): no \(data.fmt.weekday(iso)) in \(all)")
        for date in [data.fmt.long(iso, .gregorian), data.fmt.long(iso, .persian)] {
            XCTAssertTrue(all.contains { $0.contains(date) }, "\(picture): no \(date) in \(all)")
        }
        let row = parts(column).filter { $0.identifier.hasPrefix("row-") }.min { $0.frame.minY < $1.frame.minY }
        let said = row.map(words) ?? []
        if let next = data.upcoming(from: iso, count: 1).first {
            for word in [next.title, data.left(next.days)] {
                XCTAssertTrue(said.contains { $0.contains(word) }, "\(picture): the first of Coming up is \(said), without \"\(word)\"")
            }
        } else {
            XCTFail("\(picture): nothing is coming up on \(iso)")
        }
        XCTAssertTrue(hasTodaysMark(iso), "\(picture): \(iso) has no mark of today")
        if let old { XCTAssertFalse(hasTodaysMark(old), "\(picture): \(old) still has the mark of today") }
        say("MIDNIGHT: picture \(picture): \(iso), \(said.joined(separator: ", "))")
    }

    private func parts(_ s: XCUIElementSnapshot) -> [XCUIElementSnapshot] { [s] + s.children.flatMap { parts($0) } }

    private func words(_ s: XCUIElementSnapshot) -> [String] {
        parts(s).flatMap { [$0.label, $0.value as? String ?? "", $0.title] }.filter { !$0.isEmpty }
    }

    private func menuBarText() -> String {
        let item = app.statusItems.firstMatch
        guard item.exists else { return "" }
        return [item.title, item.label, item.value as? String ?? ""].joined(separator: " / ")
    }

    /// Whether that day's number stands in the filled circle of today, 22 points wide. It is only drawn, not said
    /// to VoiceOver. A day that is only selected has a black or white circle and a pale ground, an event a small dot.
    private func hasTodaysMark(_ iso: String) -> Bool {
        let cell = el("day-\(iso)"), frame = window.frame
        guard cell.exists, let all = cgImage(window.screenshot()) else { return false }
        let scale = CGFloat(all.width) / frame.width
        let r = cell.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
        guard let part = all.cropping(to: CGRect(x: r.minX * scale, y: r.minY * scale, width: r.width * scale, height: r.height * scale).integral) else { return false }
        let strong = points(part).filter { p in
            let high = max(p.r, p.g, p.b), low = min(p.r, p.g, p.b)
            return high > 80 && (high - low) * 2 > high
        }
        return CGFloat(strong.count) / (scale * scale) > 150
    }

    /// The Dock's picture of the app, to compare with later; nil, with a warning, when that would say nothing:
    /// the Dock cannot be read, or its picture is never twice the same.
    private func dockPicture() -> [Bool]? {
        let one = dockPixels()
        sleep(2)
        let two = dockPixels()
        if let one, let two, one.count == two.count, !dockDiffers(one, two) { return two }
        say("::warning title=MIDNIGHT: the Dock is not checked::" + (one == nil ? "The app is not found in it" : "Two pictures of it just after each other are not the same"))
        return nil
    }

    /// The middle of the app's tile, with the number, as dark and light points: macOS dims the screen during a test.
    private func dockPixels() -> [Bool]? {
        let dock = XCUIApplication(bundleIdentifier: "com.apple.dock")
        guard dock.state != .notRunning else { return nil }
        let tile = dock.dockItems["Gahshomar"].firstMatch
        guard tile.exists, let all = cgImage(tile.screenshot()),
              let middle = all.cropping(to: CGRect(x: 0, y: 0, width: all.width, height: all.height).insetBy(dx: CGFloat(all.width) / 4, dy: CGFloat(all.height) / 4).integral)
        else { return nil }
        let grey = points(middle).map { $0.r + $0.g + $0.b }
        guard let low = grey.min(), let high = grey.max(), high > low else { return nil }
        return grey.map { $0 * 2 > low + high }
    }

    /// Two numbers that follow each other differ least as 25 and 26 do: in 18 points at the Dock's usual size, by a
    /// drawing of them in fonts like the Mac's.
    private func dockDiffers(_ a: [Bool], _ b: [Bool]?) -> Bool {
        guard let b else { return false }
        return a.count == b.count && zip(a, b).filter { $0 != $1 }.count > 6
    }

    private func cgImage(_ shot: XCUIScreenshot) -> CGImage? { shot.image.cgImage(forProposedRect: nil, context: nil, hints: nil) }

    private func points(_ image: CGImage) -> [(r: Int, g: Int, b: Int)] {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drew = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drew else { return [] }
        return (0..<(w * h)).map { i in (r: Int(bytes[i * 4]), g: Int(bytes[i * 4 + 1]), b: Int(bytes[i * 4 + 2])) }
    }
}
