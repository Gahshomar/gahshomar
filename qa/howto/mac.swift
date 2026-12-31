import GahshomarKit
import XCTest

/// The pictures for the how-to video of the Mac app: the whole screen after every step of a walk through
/// the app, and the place of each click, in points ("window" is the app's window). macOS does not let the
/// tests write files: the workflow takes the pictures from the test results, and the places from the lines
/// that begin with HOWTO-CLICKS (into howto-<lang>-<part>-clicks.json). Not a check of the app:
/// .github/workflows/mac-howto.yml puts this file beside ios/GahshomarMacUITests, only when this file changes.
final class MacWalk {
    let test: MacUITests, name: String
    private(set) var places: [String: [Double]] = [:]

    init(_ test: MacUITests, _ lang: AppLang, _ part: String) {
        (self.test, name) = (test, "howto-\(lang.rawValue)-\(part)")
    }

    func take(_ state: String) { test.snap("\(name)-\(state)", screen: true) }

    /// Where something is, by the middle and the size: a click, or what the video lights up.
    func mark(_ what: String, _ frame: CGRect) {
        places[what] = [frame.midX, frame.midY, frame.width, frame.height].map { Double($0) }
        guard let json = try? JSONSerialization.data(withJSONObject: places, options: [.sortedKeys]) else { return }
        print("\nHOWTO-CLICKS \(name) \(String(decoding: json, as: UTF8.self))")
    }

    /// Clicks e, waits for the movement to end, and takes the picture of what it led to.
    func click(_ state: String, _ e: XCUIElement, wait: Double = 1.2) {
        XCTAssertTrue(e.waitForExistence(timeout: 10), "\(name): nothing to click for \(state)")
        mark(state, e.frame)
        e.click()
        Thread.sleep(forTimeInterval: wait)
        take(state)
    }
}

extension MacUITests {
    private var howToLang: AppLang { ProcessInfo.processInfo.environment["HOWTO_LANG"] == "fa" ? .fa : .en }

    /// Through the app: convert, jump, pin three dates, switch, a birthday, and the file for the calendar app.
    func testHowToWalk() {
        let lang = howToLang, fa = lang == .fa
        let t = launch(lang, size: "1180x760"), walk = MacWalk(self, lang, "walk")
        // Nothing is pinned: the video pins three dates.
        click("clearAll")
        click("today")
        sleep(1)
        walk.mark("window", window.frame)
        walk.take("start")

        walk.click("yalda", el("day-2026-12-21"))
        walk.mark("yalda-date", el("selectedDay").frame)
        walk.mark("yalda-other", el("otherDate").frame)
        walk.click("before", el("today"))

        // Pictures of the month picker that has one text size and equal buttons (#267).
        walk.click("months", el("monthButton"))
        walk.click("month", el(fa ? "month-1" : "month-3"))
        walk.click("years", el("yearButton"))
        walk.click("year", app.menuItems[fa ? "۱۴۰۶" : "2027"].firstMatch)
        walk.click("nowruz", el("day-2027-03-21"))
        walk.mark("nowruz-date", el("selectedDay").frame)
        // The second date stands alone, without its calendar's name.
        walk.mark("nowruz-other", el("otherDate").frame)

        // Three dates of one's own. In Persian all three lie in the month after this one.
        // While only one is pinned, the app says what a second one is for (Strings.onePin).
        walk.click("again", el("today"))
        if fa { walk.click("next", el("nextMonth")) }
        walk.click("first", el("day-2026-12-28"))
        walk.click("pin1", el("pinButton"))
        if !fa { walk.click("next", el("nextMonth")) }
        walk.click("second", el("day-2027-01-03"))
        walk.click("pin2", el("pinButton"))
        walk.click("third", el("day-2027-01-11"))
        walk.click("pinned", el("pinButton"))
        XCTAssertTrue(el("pin-2027-01-11").waitForExistence(timeout: 3))
        walk.mark("row1", el("pin-2026-12-28").frame)
        walk.mark("row2", el("pin-2027-01-03").frame)
        walk.mark("row3", el("pin-2027-01-11").frame)
        walk.mark("table", el("pinnedTable").frame)

        walk.click("today", el("today"))
        walk.click("other", app.radioButtons[fa ? t.gregorian : t.persian].firstMatch)
        walk.click("main", app.radioButtons[fa ? t.persian : t.gregorian].firstMatch)

        walk.click("day", el("day-2026-12-24"))
        walk.click("new", el("newEventSide"))
        walk.mark("title", el("eventTitle").frame)
        // While Persian is typed a small dialog can appear at the cursor and go away by itself. Without this
        // the test looks for a button in it and fails.
        let bubble = addUIInterruptionMonitor(withDescription: "a small dialog at the cursor") { _ in true }
        let parts: [String] = fa ? ["تول", "د آ", "رش"] : ["Ara", "sh’s birt", "hday"]
        for (i, part) in parts.enumerated() {
            el("eventTitle").typeText(part)
            usleep(700_000)
            walk.take("type\(i + 1)")
        }
        removeUIInterruptionMonitor(bubble)
        walk.click("saved", el("save"), wait: 2)
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", fa ? "تولد آرش" : "Arash’s birthday")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        walk.mark("saved-row", row.frame)

        walk.click("export", el("export"), wait: 2)
        walk.mark("export-summary", el("exportSummary").frame)
        walk.click("file", el("saveIcs"), wait: 4)
        // The system's own Save panel.
        print("How-to save panel:\n\(app.debugDescription)")
        let save = app.buttons["OKButton"].firstMatch
        let named = app.buttons.matching(NSPredicate(format: "title == 'Save' OR label == 'Save'")).firstMatch
        walk.click("file-saved", save.waitForExistence(timeout: 10) ? save : named, wait: 3)
        walk.click("closed", el("close"))
    }

    /// The date in the menu bar and what a click on it shows, with the app's window closed.
    func testHowToMenuBar() {
        let lang = howToLang
        launch(lang, size: "1180x760")
        let walk = MacWalk(self, lang, "bar")
        app.typeKey("w", modifierFlags: .command)
        sleep(2)
        walk.take("bar")
        walk.click("panel", app.statusItems.firstMatch, wait: 2)
        XCTAssertTrue(el("panelDate").waitForExistence(timeout: 5))
        XCTAssertTrue(el("panelOtherDate").exists) // the selected day in both calendars
    }

    /// The app turned Persian, starting in English.
    func testHowToLanguage() {
        launch(.en, size: "1180x760")
        click("clearAll") // as in the scenes before
        click("today")
        sleep(1)
        let turn = MacWalk(self, .en, "language")
        turn.mark("window", window.frame)
        turn.take("e0")
        let menu = app.menuBars.menuBarItems.element(boundBy: 1) // the app's own, after the Apple menu
        turn.click("e-menu", menu)
        turn.click("settings", menu.menuItems.matching(NSPredicate(format: "title BEGINSWITH 'Settings'")).firstMatch, wait: 2)
        turn.click("choose", el("language"))
        turn.click("persian", app.menuItems["فارسی"].firstMatch, wait: 2)
        let settings = app.windows.containing(.any, identifier: "language").firstMatch
        turn.mark("settings-window", settings.frame)
        turn.click("e1", settings.buttons[XCUIIdentifierCloseWindow].firstMatch, wait: 2)
    }
}
