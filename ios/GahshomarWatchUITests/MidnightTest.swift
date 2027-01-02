import GahshomarKit
import XCTest

/// The Apple Watch app over midnight (qa/decisions.yml apple-watch-turns-at-midnight): open and untouched, then
/// in the background, then in another time zone. ios/scripts/midnight-test.sh sets the Mac's clock and starts
/// this alone, with MIDNIGHT=1. The days are the clock's own. Each line of the result starts with MIDNIGHT.
/// The watch app has no month, so there is no mark on today to look at.
extension WatchUITests {
    func testMidnight() throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipIf(environment["MIDNIGHT"] != "1", "runs with ios/scripts/midnight-test.sh")
        let folder = try XCTUnwrap(environment["MIDNIGHT_APP"], "start this with ios/scripts/midnight-test.sh")
        continueAfterFailure = true // the three parts do not need each other

        let store = MemoryStore()
        Demo.seed(store, lang: .en)
        let data = GlanceData(store: store, languages: ["en"]) // what the app shows after GahshomarReset and GahshomarDemo
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "HH:mm:ss"
        func date(_ iso: String) -> XCUIElement { app.staticTexts[data.fmt.long(iso, .persian)].firstMatch }

        /// The whole of Today is that day's: weekday, date, and first in Coming up the right item with its days left.
        func check(_ iso: String, _ picture: String) {
            let next = data.upcoming(from: iso, count: 2)
            let words = [data.fmt.weekday(iso), data.fmt.long(iso, .persian)] + next.prefix(1).flatMap { [$0.title, $0.when] }
            for w in words { XCTAssertTrue(app.staticTexts[w].firstMatch.exists, "\(picture): \"\(w)\" is missing on \(iso)") }
            if next.count == 2 {
                XCTAssertLessThan(app.staticTexts[next[0].title].firstMatch.frame.minY, app.staticTexts[next[1].title].firstMatch.frame.minY,
                                  "\(picture): \(next[0].title) is not the first in Coming up")
            }
            snap("midnight-\(picture)")
            print("MIDNIGHT: \(picture), at \(clock.string(from: Date())): \(words.joined(separator: ", ")) (\(iso))")
        }
        /// How many seconds after `moment` that day was seen; nil when it was not there within a minute.
        func seen(_ iso: String, after moment: Date) -> Int? {
            repeat {
                if date(iso).exists { return Int(Date().timeIntervalSince(moment)) }
                usleep(300_000)
            } while Date() < moment.addingTimeInterval(60)
            return nil
        }
        /// Asks midnight-test.sh for something on the Mac, and waits up to a minute. Whether it was done.
        func ask(_ what: String) throws -> Bool {
            try what.write(toFile: "\(folder)/\(what)", atomically: true, encoding: .utf8)
            for _ in 0..<60 where !FileManager.default.fileExists(atPath: "\(folder)/\(what).done") { sleep(1) }
            return FileManager.default.fileExists(atPath: "\(folder)/\(what).done")
        }

        // 1. Open and untouched.
        let days = DayTimeline.days(ahead: 1)
        let first = days[0].iso, second = days[1].iso, midnight = days[1].date
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-GahshomarReset", "YES", "-GahshomarDemo", "YES"]
        app.launch()
        XCTAssertTrue(date(first).waitForExistence(timeout: 60), "the app does not show \(first)")
        while Date() < midnight.addingTimeInterval(-120) { sleep(1) }
        app.activate()
        check(first, "1-open-before")
        // The last touch is at about 45 seconds before midnight: by Apple's documentation an app stays in
        // front for usually two minutes after one. Two swipes took about 5 seconds in ios.yml run 53226767981.
        while Date() < midnight.addingTimeInterval(-45) { usleep(200_000) }
        app.swipeUp()
        for _ in 0..<5 where !(date(first).exists && date(first).isHittable) { app.swipeDown() }
        XCTAssertTrue(date(first).exists && !date(second).exists, "just before midnight the app is not on \(first)")
        guard Date() < midnight else { return XCTFail("the Mac was too slow: midnight came before the test was ready") }
        while Date() < midnight { usleep(200_000) }
        // In front as well: what an app shows may still be readable when it was put away.
        if let late = seen(second, after: midnight), app.state == .runningForeground {
            print("MIDNIGHT: open and untouched: the new day was seen \(late) s after midnight")
            check(second, "1-open-after")
            XCTAssertFalse(date(first).exists, "the old day is still there")
        } else {
            snap("midnight-1-open-after")
            XCTFail(app.state == .runningForeground ? "open and untouched, the app is still on \(first) a minute after midnight"
                : "the app is not in front any more (state \(app.state.rawValue)): this says nothing about an open app")
        }

        // 2. In the background over the next midnight, then shown again. The clock goes to 23:58 of the same day,
        // so that change alone cannot bring the new day.
        if app.state != .runningForeground { app.activate() }
        XCTAssertNotNil(seen(second, after: Date()), "before the background the app is not on \(second)")
        let width = Int(app.windows.firstMatch.frame.width)
        // In ios.yml run 53259387268 one press, 0.2 s after an activate(), left the app in front for the 15 seconds
        // that were waited. So: not right after something else, again if need be, and then another app in front.
        for press in 1...3 where app.state == .runningForeground {
            sleep(3)
            XCUIDevice.shared.press(.home)
            for _ in 0..<10 where app.state == .runningForeground { sleep(1) }
            print("MIDNIGHT: after press \(press) of Home the app's state is \(app.state.rawValue) (4 in front)")
        }
        if app.state == .runningForeground, try ask("away") {
            for _ in 0..<20 where app.state == .runningForeground { sleep(1) }
            print("MIDNIGHT: after another app was opened the app's state is \(app.state.rawValue) (4 in front)")
        }
        snap("midnight-2-away", width: width)
        guard try ask("clock") else { return XCTFail("midnight-test.sh did not set the clock for the second midnight") }
        let next = DayTimeline.days(ahead: 1)
        let third = next[1].iso
        guard next[0].iso == second, Date() < next[1].date else { return XCTFail("the Mac's clock is not before the second midnight: \(Date())") }
        // Just before midnight too: one that leaves the front only later was not in the background over midnight.
        while Date() < next[1].date.addingTimeInterval(-3) { usleep(200_000) }
        let eve = app.state
        let away = eve == .runningBackground || eve == .runningBackgroundSuspended
        print("MIDNIGHT: just before the second midnight the app's state is \(eve.rawValue) (4 in front)")
        XCTAssertNotEqual(eve, .runningForeground, "the app was not in the background before midnight")
        while Date() < next[1].date.addingTimeInterval(20) { sleep(1) }
        XCTAssertNotEqual(app.state, .runningForeground, "the app did not stay in the background")
        // An app that was ended is started anew by activate() and reads the day then: that shows nothing.
        let state = app.state
        let waited = state == .runningBackground || state == .runningBackgroundSuspended
        print("MIDNIGHT: before it is shown again the app's state is \(state.rawValue) (1 not running, 2 suspended, 3 in the background)")
        let shown = Date()
        app.activate()
        if let late = seen(third, after: shown) {
            if away && waited {
                print("MIDNIGHT: shown again after midnight: the new day was seen \(late) s later")
            } else {
                print("::warning title=MIDNIGHT: the background is not checked::The app did not stay in the background over midnight (state \(eve.rawValue) before, \(state.rawValue) after)")
            }
            check(third, "2-shown-again")
        } else {
            snap("midnight-2-shown-again")
            XCTFail("shown again after midnight, the app is not on \(third)")
        }

        // 3. Another time zone with the app open: just after midnight it is still the day before in Honolulu.
        let there = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        let before = DayTimeline.days(ahead: 0, in: there)[0].iso
        guard before != third else { return print("::warning title=MIDNIGHT: the time zone is not checked::It is \(third) in Honolulu too") }
        // Whether this simulator tells its programs of the Mac's new zone at all: this test is one of them.
        let told = XCTNSNotificationExpectation(name: .NSSystemTimeZoneDidChange)
        let asked = Date()
        if try ask("zone") {
            let follows = XCTWaiter().wait(for: [told], timeout: 30) == .completed
            if let late = seen(before, after: asked), app.state == .runningForeground {
                print("MIDNIGHT: another time zone: its day was seen \(late) s later")
                check(before, "3-zone")
            } else {
                snap("midnight-3-zone")
                if app.state != .runningForeground {
                    XCTFail("the app is not in front any more (state \(app.state.rawValue)) after the time zone was changed")
                } else if follows {
                    XCTFail("the time zone changed and the app is not on \(before)")
                } else {
                    print("::warning title=MIDNIGHT: the time zone is not checked::This simulator does not tell its programs of the Mac's new time zone")
                }
            }
        } else {
            print("::warning title=MIDNIGHT: the time zone is not checked::The Mac's time zone could not be changed")
        }

        // The converter opens on the same day as Today.
        let today = date(before).exists ? before : third
        swipeToConverter()
        XCTAssertEqual(el("converted").label, data.fmt.long(today, .gregorian), "the converter is not on \(today)")
        snap("midnight-4-converter")
        XCTAssertLessThan(Date(), next[1].date.addingTimeInterval(15 * 60), "the Mac's clock was changed during the test")
    }
}
