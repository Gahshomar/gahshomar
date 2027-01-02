import GahshomarKit
import XCTest

/// The new day after midnight, with the app closed: on the Control Center control, the Home Screen widget and
/// the Lock Screen's line (qa/decisions.yml control-turns-after-midnight). ios/scripts/midnight-test.sh sets
/// the Mac's clock to 23:40 and starts this alone, with MIDNIGHT=1, after testControlCenter and
/// testLockScreen have put the control and the line in place. The days are the clock's own.
/// Each line of the result starts with MIDNIGHT.
extension GahshomarUITests {
    /// A place where iOS shows the date: how to get there, and what is there when it shows a given day.
    private struct Surface {
        let name: String
        let open: () -> Void
        let showing: (String) -> XCUIElement
    }

    func testMidnight() throws {
        guard #available(iOS 18.0, *) else { throw XCTSkip("controls came with iOS 18") }
        // Where midnight-test.sh says whether the Mac has a process of the app, and is asked to end it.
        let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["MIDNIGHT_APP"], "start this with ios/scripts/midnight-test.sh")
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let f = Fmt(lang: .en, names: .iranian)
        let days = DayTimeline.days(ahead: 1)
        let old = days[0].iso, new = days[1].iso, midnight = days[1].date
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "HH:mm:ss"
        func now() -> String { clock.string(from: Date()) }
        func home() {
            XCUIDevice.shared.press(.home)
            sleep(2)
            XCUIDevice.shared.press(.home) // the first page
            sleep(2)
        }
        func notChecked(_ name: String, _ why: String) {
            print("::warning title=MIDNIGHT: \(name) not checked::\(why)")
        }
        func anything(_ format: String, _ words: String) -> NSPredicate { NSPredicate(format: format, words) }

        launch(.en, today: old)
        home() // leaving the app tells the control and the widgets its language and day
        let missing = placeWidget(on: system)
        if missing != nil { home() }

        // The app has to be closed, or this shows nothing of a closed app. XCTest is asked first. What counts is
        // the Mac's list of processes, which midnight-test.sh reads every second: XCTest's own state of the app
        // comes from the simulator that may just have failed to answer. After 10 seconds the script ends the app itself.
        func onTheMac() -> String {
            let words = ((try? String(contentsOfFile: folder + "/app", encoding: .utf8)) ?? "").split(whereSeparator: { $0 == " " || $0 == "\n" })
            guard words.count == 2, let at = TimeInterval(String(words[1])) else { return "nothing" }
            let age = Date().timeIntervalSince1970 - at
            return age < 60 ? String(words[0]) : "nothing for \(Int(age)) seconds"
        }
        if let words = askToClose(app) {
            print("::warning title=MIDNIGHT: XCTest could not close the app::\(words). midnight-test.sh closes it if it still runs.")
        }
        try "close".write(toFile: folder + "/close", atomically: true, encoding: .utf8)
        let patience = Date().addingTimeInterval(120)
        while onTheMac() != "closed", Date() < patience { sleep(1) }
        let closing = onTheMac()
        guard closing == "closed" else {
            XCTFail("the app could not be closed, so this test says nothing about midnight. The Mac says of it: \(closing)")
            return
        }
        let closedAt = now()
        print("MIDNIGHT: the app is closed, at \(closedAt): the Mac has no process of it any more")

        // When Control Center is opened for the first time after midnight, in the form of the simulator's log:
        // midnight-test.sh compares it with the time at which the control was given the new day.
        let exact = DateFormatter()
        exact.locale = clock.locale
        exact.dateFormat = "HH:mm:ss.SSS"
        var opened = false
        func sayOpening() {
            if opened || Date() < midnight { return }
            opened = true
            print("MIDNIGHT: opening Control Center on \(new) at \(exact.string(from: Date()))")
        }

        let all = system.descendants(matching: .any)
        let control = Surface(name: "control", open: { home(); self.openControlCenter(system, justBefore: sayOpening) }, showing: { day in
            all.matching(anything("identifier == 'org.gahshomar.control' AND label CONTAINS[c] %@", f.weekday(day))).firstMatch
        })
        let large = Surface(name: "large control", open: { home(); self.openControlCenter(system, justBefore: sayOpening) }, showing: { day in
            all.matching(anything("identifier == 'org.gahshomar.control.large' AND label CONTAINS[c] %@", f.weekday(day))).firstMatch
        })
        // An icon whose value is "Widget" (iOS 27, ios-howto.yml run 52911801182).
        let widget = all.matching(NSPredicate(format: "(value == 'Widget' AND label == 'Gahshomar') OR identifier ENDSWITH ':org.gahshomar.today'")).firstMatch
        let homeScreen = Surface(name: "Home Screen widget", open: home, showing: { day in
            widget.descendants(matching: .any).matching(anything("label CONTAINS[c] %@", f.weekday(day))).firstMatch
        })
        let line = all.matching(NSPredicate(format: "identifier ENDSWITH ':org.gahshomar.lock'")).firstMatch
        let lock = Selector(("pressLockButton"))
        let lockScreen = Surface(name: "Lock Screen line", open: {
            home()
            guard XCUIDevice.shared.responds(to: lock) else { return }
            _ = XCUIDevice.shared.perform(lock)
            sleep(2)
            _ = XCUIDevice.shared.perform(lock) // the first turns the screen off, the second on again
            sleep(3)
        }, showing: { day in
            line.descendants(matching: .any).matching(anything("label CONTAINS %@", f.long(day, .persian))).firstMatch
        })

        // Before: each of them says the old day.
        var left: [Surface] = []
        for s in [control, large, homeScreen, lockScreen] {
            s.open()
            let found = s.showing(old).waitForExistence(timeout: 30)
            snap("midnight-before-\(s.name.replacingOccurrences(of: " ", with: "-"))")
            if found {
                print("MIDNIGHT: \(s.name) before, at \(now()): \(s.showing(old).label) (\(old))")
                left.append(s)
            } else {
                let why = s.name == homeScreen.name ? missing.map { "; it could not be placed: no \($0)" } ?? "" : ""
                notChecked(s.name, "it is not there, or does not show \(old)\(why)")
                print("\(s.name):\n\(system.debugDescription)")
            }
        }
        home()
        guard left.contains(where: { $0.name == control.name }) else { throw XCTSkip("no control to check") }
        XCTAssertLessThan(Date(), midnight.addingTimeInterval(-90), "the Mac was too slow: midnight came before the test was ready")

        // Over midnight on the Home Screen, with nothing touched and the app closed.
        while Date() < midnight.addingTimeInterval(120) { sleep(5) }
        // Network time that puts the Mac's clock right would jump over midnight.
        let jumped = "the Mac's clock was changed during the test: it did not live through midnight"
        XCTAssertLessThan(Date(), midnight.addingTimeInterval(5 * 60), jumped)
        // "closed" stays only while the app was never seen running again.
        let over = onTheMac()
        guard over == "closed" else {
            XCTFail("the app was not closed over midnight, so this test says nothing about it. The Mac says of it: \(over)")
            return
        }
        print("MIDNIGHT: the app was closed over midnight: the Mac saw no process of it from \(closedAt) to \(now())")
        print("MIDNIGHT: first look on \(new) at \(now())")
        // Until after the second reload at 00:10 (DayTimeline.reloadMinutes), about once a minute.
        while !left.isEmpty {
            left = left.filter { s in
                s.open()
                let turned = s.showing(new).waitForExistence(timeout: 5)
                if turned { print("MIDNIGHT: \(s.name) turned, seen at \(now()): \(s.showing(new).label) (\(new))") }
                let last = Date() > midnight.addingTimeInterval(12 * 60)
                if turned || last { snap("midnight-after-\(s.name.replacingOccurrences(of: " ", with: "-"))") }
                return !turned
            }
            if left.isEmpty || Date() > midnight.addingTimeInterval(12 * 60) { break }
            home()
            sleep(40)
        }
        XCTAssertLessThan(Date(), midnight.addingTimeInterval(30 * 60), jumped)
        home()
        for s in left { print("MIDNIGHT: \(s.name) NOT turned at \(now()), it should show \(new)") }
        XCTAssertTrue(left.isEmpty, "twelve minutes after midnight the new day is missing on: \(left.map(\.name).joined(separator: ", "))")
    }

    /// The 2 x 2 widget onto the Home Screen's first page, as a person does it (the steps of
    /// qa/howto/iphone.swift). They are iOS's own and change with it: nil when it is placed, or else what
    /// was not found.
    private func placeWidget(on home: XCUIApplication) -> String? {
        func found(_ what: String, _ e: XCUIElement) -> Bool {
            if e.waitForExistence(timeout: 6) { return true }
            snap("midnight-widget-stopped")
            print("Home Screen widget: no \(what)\n\(home.debugDescription)")
            return false
        }
        func button(_ format: String) -> XCUIElement { home.buttons.matching(NSPredicate(format: format)).firstMatch }
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 2)
        sleep(2)
        let edit = button("label ==[c] 'Edit'")
        guard found("Edit", edit) else { return "Edit" }
        edit.tap()
        let add = button("label CONTAINS[c] 'Add Widget'")
        guard found("Add Widget", add) else { return "Add Widget" }
        add.tap()
        sleep(4)
        let search = home.searchFields.firstMatch
        guard found("search field", search) else { return "search field" }
        // Tapping what cannot be tapped, or typing without a keyboard, would end the whole test.
        guard search.isHittable else { return "search field that can be tapped" }
        search.tap()
        guard found("keyboard", home.keyboards.firstMatch) else { return "keyboard" }
        search.typeText("Gahshomar")
        sleep(3)
        // The app's own row in the results, not the icon behind them.
        let row = home.cells.matching(NSPredicate(format: "label CONTAINS 'Gahshomar'")).firstMatch
        let text = home.staticTexts.matching(NSPredicate(format: "label == 'Gahshomar'")).firstMatch
        let result = row.waitForExistence(timeout: 5) ? row : text
        guard found("Gahshomar in the results", result) else { return "Gahshomar in the results" }
        result.tap()
        sleep(8)
        let put = button("label CONTAINS[c] 'Add Widget'")
        guard found("Add Widget under the widget", put) else { return "Add Widget under the widget" }
        put.tap()
        sleep(5)
        let done = button("label ==[c] 'Done'")
        guard found("Done", done) else { return "Done" }
        done.tap()
        sleep(3)
        return nil
    }
}
