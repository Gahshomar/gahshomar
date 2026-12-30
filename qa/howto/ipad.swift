import GahshomarKit
import XCTest

/// The pictures for the how-to video of the iPad app: a picture after every step and the places of the touches,
/// as in qa/howto/iphone.swift, whose `Walk` this uses. On an iPad Pro 13 on its side, where the app shows the
/// calendar, the pinned dates and the day beside each other. Not a check of the app:
/// .github/workflows/ios-howto.yml runs it only when this file changes (last: with the app of 30 December 2026).
extension GahshomarUITests {
    private var padLang: AppLang { ProcessInfo.processInfo.environment["HOWTO_LANG"] == "fa" ? .fa : .en }

    @discardableResult
    private func launchOnItsSide(_ lang: AppLang) -> Strings {
        XCUIDevice.shared.orientation = .landscapeLeft
        let t = launch(lang)
        sleep(2)
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "the iPad is not on its side")
        return t
    }

    /// Through the app: convert, jump, pin three dates, switch, a birthday, and into the iPad's calendar.
    func testTabletHowTo() {
        let lang = padLang, fa = lang == .fa
        XCUIApplication().resetAuthorizationStatus(for: .calendar)
        let t = launchOnItsSide(lang), walk = Walk(self, lang, "ipad")
        // Nothing is pinned: the video pins three dates.
        el("clearAll").tap()
        el("today").tap()
        sleep(2)
        walk.take("start")

        walk.tap("yalda", el("day-2026-12-21"))
        walk.mark("yalda-date", el("selectedDay").frame)
        walk.mark("yalda-other", el("otherDate").frame)
        walk.tap("before", el("today"))

        // Pictures of the month picker that has one text size and equal buttons (#267, #274).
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
        // Under the month, where nothing is: the wheel closes.
        let grid = el("grid").frame
        walk.tap("closed", at: CGPoint(x: grid.midX, y: app.frame.height * 0.85), in: app)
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
        for (day, gap) in [("2027-01-03", fa ? "۶" : "6"), ("2027-01-11", fa ? "۸" : "8")] {
            XCTAssertTrue(el("pin-\(day)").label.contains(gap), el("pin-\(day)").label)
        }
        walk.mark("row1", pinRow("2026-12-28"))
        walk.mark("row2", pinRow("2027-01-03"))
        walk.mark("row3", pinRow("2027-01-11"))
        walk.mark("pinned-table", el("pinnedTable").frame)

        walk.tap("today", el("today"))
        walk.tap("other", app.buttons[fa ? t.gregorian : t.persian].firstMatch)
        walk.tap("main", app.buttons[fa ? t.persian : t.gregorian].firstMatch)

        walk.tap("day", el("day-2026-12-24"))
        walk.tap("new", el("newEventSide"), wait: 2)
        let parts: [String] = fa ? ["تول", "د آ", "رش"] : ["Ara", "sh’s birt", "hday"]
        for (i, part) in parts.enumerated() {
            app.typeText(part)
            usleep(700_000)
            walk.take("type\(i + 1)")
        }
        walk.tap("saved", el("save"), wait: 2)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", fa ? "تولد آرش" : "Arash’s birthday")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        walk.mark("saved-row", row.frame)
        walk.mark("saved-day", el("day-2026-12-24").frame)

        let allow = Self.springboard.alerts.buttons.matching(NSPredicate(format: "label == 'Allow Full Access'")).firstMatch
        // The iPad's simulator sometimes does not show the question though the app asked (2026-12-25, as in
        // GahshomarUITests.openCalendars): open the app again on the same events and ask again.
        for attempt in 1...3 where !allow.exists {
            if attempt > 1 {
                print("How-to: iPadOS did not show its question, attempt \(attempt)")
                app.terminate()
                app.resetAuthorizationStatus(for: .calendar)
                for flag in ["-GahshomarReset", "-GahshomarDemo"] { // the examples and the new birthday stay
                    if let i = app.launchArguments.firstIndex(of: flag) { app.launchArguments[i + 1] = "NO" }
                }
                app.launch()
                el("day-2026-12-24").tap()
                sleep(2)
                XCTAssertTrue(row.waitForExistence(timeout: 5), "the birthday was not kept")
            }
            XCTAssertTrue(el("export").isHittable, "Add to My Calendar is not on the screen")
            walk.tap("export", el("export"), wait: 2)
            walk.mark("asked", el("toCalendar").frame)
            el("toCalendar").tap()
            _ = allow.waitForExistence(timeout: 40)
        }
        XCTAssertTrue(allow.exists, "iPadOS did not ask about the calendars")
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

    /// The new birthday in Apple's Calendar, which testTabletHowTo put there.
    func testTabletHowToCalendar() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let walk = Walk(self, padLang, "ipad-calendar")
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
    func testTabletHowToLanguage() {
        launchOnItsSide(.en)
        el("clearAll").tap() // as in the scenes before
        el("today").tap()
        sleep(2)
        let turn = Walk(self, .en, "ipad-language")
        turn.take("e0")
        turn.tap("settings", el("settings"), wait: 2)
        turn.tap("choose", el("language"))
        turn.tap("persian", app.buttons["فارسی"].firstMatch, wait: 2)
        turn.tap("e1", el("done"), wait: 2)
    }

    /// The widget put on the Home Screen the way a person does it. All of it is the system's own and changes
    /// with iPadOS: what is not found ends the walk with a picture and the names of what is there.
    func testTabletHowToWidget() throws {
        let walk = Walk(self, padLang, "ipad-widget")
        launchOnItsSide(padLang)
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
        let edit = button("label ==[c] 'Edit'")
        // The simulator's own widgets (News, Reminders, Calendar) stay white: they go before the first picture.
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2)
        sleep(2)
        for _ in 0..<3 {
            let old = home.icons.matching(NSPredicate(format: "value BEGINSWITH 'Widget'")).firstMatch
            guard edit.exists, old.exists else { break }
            home.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: old.frame.minX + 8, dy: old.frame.minY + 8)).tap()
            sleep(2)
            let remove = home.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove'")).firstMatch
            guard remove.waitForExistence(timeout: 5) else {
                walk.take("not-removed")
                print("How-to widget: the old widget did not go\n\(home.debugDescription)")
                break
            }
            remove.tap()
            sleep(2)
        }
        XCUIDevice.shared.press(.home) // no longer editing
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(2)
        // An empty place: between the icons and the Dock, or else further up.
        for (x, y) in [(0.5, 0.72), (0.88, 0.72), (0.5, 0.5)] where !edit.exists {
            walk.take("home")
            walk.mark("edit", CGRect(x: home.frame.width * x, y: home.frame.height * y, width: 0, height: 0))
            home.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).press(forDuration: 2)
            sleep(2)
            walk.take("edit")
        }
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
        let put = button("label CONTAINS[c] 'Add Widget'")
        guard put.waitForExistence(timeout: 5) else { throw stop("Add Widget under the widget") }
        // The sizes lie beside each other above the button.
        let from = CGPoint(x: put.frame.midX + 120, y: home.frame.midY), to = CGPoint(x: put.frame.midX - 120, y: home.frame.midY)
        walk.mark("swipe-from", CGRect(origin: from, size: .zero))
        walk.mark("swipe-to", CGRect(origin: to, size: .zero))
        func point(_ p: CGPoint) -> XCUICoordinate {
            home.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
        }
        for size in ["medium", "large"] {
            point(from).press(forDuration: 0.05, thenDragTo: point(to))
            sleep(4)
            walk.take(size)
        }
        walk.tap("placed", put, wait: 15)
        let done = button("label ==[c] 'Done'")
        if done.waitForExistence(timeout: 5) { walk.tap("widget", done, wait: 4) } else { throw stop("Done") }
        let mine = home.icons.matching(NSPredicate(format: "value BEGINSWITH 'Widget'")).firstMatch
        if mine.exists { walk.mark("widget-frame", mine.frame) }
        print("How-to widget, at the end:\n\(home.debugDescription)")
    }
}
