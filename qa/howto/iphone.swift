import GahshomarKit
import XCTest

/// The pictures for the how-to video of the iPhone app: one after every step of a walk through the app,
/// and the place of each touch, in points (howto-<lang>-<part>-taps.json, next to the pictures). Not a check of
/// the app: .github/workflows/ios-howto.yml puts this file beside ios/GahshomarUITests, on the newest iOS,
/// only when this file changes (last: the app after the size guide). The Mac's clock is set to 18 Dec 2026 first, so the widgets agree.
final class Walk {
    let test: GahshomarUITests, name: String
    private(set) var places: [String: [Double]] = [:]

    init(_ test: GahshomarUITests, _ lang: AppLang, _ part: String = "walk") {
        (self.test, name) = (test, "howto-\(lang.rawValue)-\(part)")
    }

    func take(_ state: String) { test.snap("\(name)-\(state)") }

    /// Where something is, by the middle and the size: a touch, or what the video lights up.
    func mark(_ what: String, _ frame: CGRect) {
        places[what] = [frame.midX, frame.midY, frame.width, frame.height].map { Double($0) }
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"],
              let json = try? JSONSerialization.data(withJSONObject: places, options: [.sortedKeys]) else { return }
        try? json.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name)-taps.json"))
    }

    /// Touches e, waits for the movement to end, and takes the picture of what it led to.
    func tap(_ state: String, _ e: XCUIElement, wait: Double = 1.2) {
        XCTAssertTrue(e.waitForExistence(timeout: 10), "\(name): nothing to touch for \(state)")
        mark(state, e.frame)
        e.tap()
        Thread.sleep(forTimeInterval: wait)
        take(state)
    }

    /// Touches a point of the screen.
    func tap(_ state: String, at p: CGPoint, in app: XCUIApplication, wait: Double = 1.2) {
        mark(state, CGRect(origin: p, size: .zero))
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)).tap()
        Thread.sleep(forTimeInterval: wait)
        take(state)
    }
}

extension GahshomarUITests {
    private var howToLang: AppLang { ProcessInfo.processInfo.environment["HOWTO_LANG"] == "fa" ? .fa : .en }

    private func containing(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Through the app: convert, jump, pin three dates, switch, a birthday, and into the iPhone's calendar.
    func testHowTo() {
        let lang = howToLang, fa = lang == .fa
        XCUIApplication().resetAuthorizationStatus(for: .calendar)
        let t = launch(lang), walk = Walk(self, lang)
        // Nothing is pinned: the video pins three dates.
        openPinnedTab()
        el("clearAll").tap()
        openCalendarTab()
        el("today").tap()
        sleep(2)
        walk.take("start")

        walk.tap("yalda", el("day-2026-12-21"))
        walk.mark("yalda-date", el("selectedDay").frame)
        walk.mark("yalda-other", el("otherDate").frame)
        walk.tap("before", el("today"))

        walk.tap("months", el("monthButton"))
        walk.tap("month", el(fa ? "month-1" : "month-3"))
        walk.tap("years", el("yearButton"))
        // The year under this one: a touch turns the wheel to it.
        let wheel = app.pickerWheels.firstMatch.frame, year = fa ? "۱۴۰۶" : "2027"
        walk.mark("wheel", wheel)
        walk.tap("year", at: CGPoint(x: wheel.midX, y: wheel.midY + 31), in: app, wait: 2)
        if !el("yearButton").label.contains(year) {
            print("How-to: the touch did not turn the wheel to \(year): \(el("yearButton").label)")
            app.pickerWheels.firstMatch.adjust(toPickerWheelValue: year)
            sleep(2)
            walk.take("year")
        }
        // Beside the wheel, where nothing else is: it closes.
        walk.tap("closed", at: CGPoint(x: app.frame.midX, y: app.frame.height * 0.8), in: app)
        XCTAssertTrue(el("yearWheel").waitForNonExistence(timeout: 3), "the wheel is still open")
        walk.tap("nowruz", el("day-2027-03-21"))
        walk.mark("nowruz-date", el("selectedDay").frame)
        walk.mark("nowruz-other", el("otherDate").frame)

        // Three dates of one's own. In Persian all three lie in the month after this one.
        // While only one is pinned, the app says what a second one is for (Strings.onePin).
        walk.tap("again", el("today"))
        if fa { walk.tap("next", el("nextMonth")) }
        walk.tap("first", el("day-2026-12-28"))
        walk.tap("pin1", el("pinButton"))
        if !fa { walk.tap("next", el("nextMonth")) }
        walk.tap("second", el("day-2027-01-03"))
        walk.tap("pin2", el("pinButton"))
        walk.tap("third", el("day-2027-01-11"))
        walk.tap("pinned", el("pinButton"))
        walk.tap("table", pinnedTab)
        for (day, gap) in [("2027-01-03", fa ? "۶" : "6"), ("2027-01-11", fa ? "۸" : "8")] {
            XCTAssertTrue(el("pin-\(day)").label.contains(gap), el("pin-\(day)").label)
        }
        walk.mark("row1", pinRow("2026-12-28"))
        walk.mark("row2", pinRow("2027-01-03"))
        walk.mark("row3", pinRow("2027-01-11"))
        walk.tap("calendar", calendarTab)

        walk.tap("today", el("today"))
        walk.tap("other", app.buttons[fa ? t.gregorian : t.persian].firstMatch)
        walk.tap("main", app.buttons[fa ? t.persian : t.gregorian].firstMatch)

        walk.tap("day", el("day-2026-12-24"))
        walk.tap("new", el("newEvent"), wait: 2)
        let parts: [String] = fa ? ["تول", "د آ", "رش"] : ["Ara", "sh’s birt", "hday"]
        for (i, part) in parts.enumerated() {
            app.typeText(part)
            usleep(700_000)
            walk.take("type\(i + 1)")
        }
        walk.tap("saved", el("save"), wait: 2)
        let row = containing(fa ? "تولد آرش" : "Arash’s birthday", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        walk.mark("saved-row", row.frame)

        walk.tap("more", el("more"))
        walk.tap("export", el("export"), wait: 2)
        let allow = Self.springboard.alerts.buttons.matching(NSPredicate(format: "label == 'Allow Full Access'")).firstMatch
        walk.mark("asked", el("toCalendar").frame)
        el("toCalendar").tap()
        XCTAssertTrue(allow.waitForExistence(timeout: 40), "iOS did not ask about the calendars")
        sleep(2)
        walk.take("asked")
        walk.tap("calendars", allow, wait: 3)
        walk.tap("added", el("calendar-new"), wait: 6)
        XCTAssertTrue(app.alerts[t.added].waitForExistence(timeout: 20), app.debugDescription)
        walk.mark("added-note", app.alerts[t.added].frame)
        walk.take("added")
        walk.tap("told", app.alerts.buttons[t.close].firstMatch)
        walk.tap("done", el("close"))
    }

    /// The new birthday in Apple's Calendar, which testHowTo put there.
    func testHowToCalendar() { appleCalendar(Walk(self, howToLang, "calendar")) }

    /// Apple's Calendar on the day of the new birthday, past its greeting and questions.
    func appleCalendar(_ walk: Walk) {
        let calendar = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
        var day = DateComponents()
        (day.year, day.month, day.day, day.hour) = (2026, 12, 24, 12)
        let seconds = Calendar(identifier: .gregorian).date(from: day)!.timeIntervalSinceReferenceDate
        for _ in 0..<2 { // the first time it greets and asks
            // Not terminate(): Calendar hangs after its greeting, and the test would end there.
            XCUIDevice.shared.press(.home)
            sleep(2)
            XCUIDevice.shared.system.open(URL(string: "calshow:\(Int(seconds))")!)
            let next = calendar.buttons["Continue"].firstMatch
            if next.waitForExistence(timeout: 5) { next.tap() }
            let no = Self.springboard.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
            for _ in 0..<2 where no.waitForExistence(timeout: 5) { no.tap(); sleep(1) }
            sleep(3)
        }
        walk.take("apple")
        print("How-to calendar:\n\(calendar.debugDescription)")
    }

    /// The app turned Persian, starting in English.
    func testHowToLanguage() {
        launch(.en)
        openPinnedTab() // nothing pinned, as at the start of the video
        el("clearAll").tap()
        openCalendarTab()
        el("today").tap()
        sleep(2)
        let turn = Walk(self, .en, "language")
        turn.take("e0")
        turn.tap("e-more", el("more"))
        turn.tap("settings", el("settings"), wait: 2)
        turn.tap("choose", el("language"))
        turn.tap("persian", app.buttons["فارسی"].firstMatch, wait: 2)
        turn.tap("e1", el("done"), wait: 2)
    }

    /// The widget put on the Home Screen the way a person does it. All of it is the system's own and changes
    /// with iOS: what is not found ends the walk with a picture and the names of what is there.
    func testHowToWidget() throws {
        let lang = howToLang, walk = Walk(self, lang, "widget")
        launch(lang)
        sleep(2)
        let home = Self.springboard
        func stop(_ what: String) -> XCTSkip {
            walk.take("stopped")
            print("How-to widget: no \(what)\n\(home.debugDescription)")
            return XCTSkip("no \(what)")
        }
        func button(_ format: String) -> XCUIElement {
            home.buttons.matching(NSPredicate(format: format)).firstMatch
        }
        XCUIDevice.shared.press(.home)
        sleep(2)
        XCUIDevice.shared.press(.home) // the first page
        sleep(2)
        walk.take("home")
        let empty = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
        walk.mark("edit", CGRect(x: home.frame.width * 0.5, y: home.frame.height * 0.62, width: 0, height: 0))
        empty.press(forDuration: 2)
        sleep(2)
        walk.take("edit")
        let edit = button("label ==[c] 'Edit'")
        guard edit.waitForExistence(timeout: 5) else { throw stop("Edit") }
        walk.tap("menu", edit)
        let add = button("label CONTAINS[c] 'Add Widget'")
        guard add.waitForExistence(timeout: 5) else { throw stop("Add Widget") }
        walk.tap("gallery", add, wait: 4)
        let search = home.searchFields.firstMatch
        guard search.waitForExistence(timeout: 5) else { throw stop("search field") }
        walk.tap("search", search, wait: 2)
        home.typeText("Gahshomar")
        sleep(3)
        walk.take("found")
        // The app's own row in the results, not the icon behind them.
        let result = home.cells.matching(NSPredicate(format: "label CONTAINS 'Gahshomar'")).firstMatch
        let text = home.staticTexts.matching(NSPredicate(format: "label == 'Gahshomar'")).firstMatch
        guard result.waitForExistence(timeout: 5) || text.exists else { throw stop("Gahshomar in the results") }
        // iOS shows grey bars or an empty square until the widget has loaded.
        walk.tap("small", result.exists ? result : text, wait: 20)
        print("How-to widget gallery:\n\(home.debugDescription)")
        let place = home.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45))
        for size in ["medium", "large"] {
            place.press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.45)))
            sleep(4)
            walk.take(size)
        }
        let put = button("label CONTAINS[c] 'Add Widget'")
        guard put.waitForExistence(timeout: 5) else { throw stop("Add Widget under the widget") }
        walk.tap("placed", put, wait: 15)
        let done = button("label ==[c] 'Done'")
        if done.waitForExistence(timeout: 5) { walk.tap("widget", done, wait: 4) } else { throw stop("Done") }
        print("How-to widget, at the end:\n\(home.debugDescription)")
    }
}
