import GahshomarKit
import XCTest

/// The Mac app: behaviour in Persian and English, the screenshots for the visual review (written to
/// $SCREENSHOT_DIR when set, and attached to the test results), and a layout sweep over window
/// widths. The clock is fixed at 18 Dec 2026 (27 Azar 1405) so dates are predictable.
final class MacUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        // CI runs the layout sweep in a step of its own (LAYOUT=1) and the other tests in another.
        // The system-dark pictures run in a step of their own too (SYSTEM_DARK=1), after CI turns
        // the whole Mac dark.
        let env = ProcessInfo.processInfo.environment
        let layoutRun = env["LAYOUT"] == "1", darkRun = env["SYSTEM_DARK"] == "1"
        try XCTSkipIf(name.contains("testLayouts") != layoutRun, "runs in the other CI step")
        try XCTSkipIf(name.contains("testSystemDark") != darkRun, "runs in the system-dark CI step")
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    // MARK: helpers

    @discardableResult
    func launch(_ lang: AppLang, dark: Bool = false, demo: Bool = true, tour: Bool = false, widgets: Bool = false,
                months: Bool = false, size: String = "1180x680", extra: [String] = []) -> Strings {
        app = XCUIApplication()
        app.launchArguments = [
            "-GahshomarReset", "YES",
            "-GahshomarToday", "2026-12-18",
            "-AppleLanguages", "(\(lang.rawValue))",
            "-AppleLocale", lang == .fa ? "fa_IR" : "en_US",
            "-GahshomarAppearance", dark ? "dark" : "light",
            "-GahshomarWindow", size,
            "-NSQuitAlwaysKeepsWindows", "NO",
            "-ApplePersistenceIgnoreState", "YES",
        ]
        if demo { app.launchArguments += ["-GahshomarDemo", "YES"] }
        if !tour { app.launchArguments += ["-GahshomarNoTour", "YES"] }
        if widgets { app.launchArguments += ["-GahshomarWidgets", "YES"] }
        if months { app.launchArguments += ["-GahshomarWidgetMonths", "YES"] }
        app.launchArguments += extra
        // Names the launch in the test log, which the video captions read (mac-captions.py).
        let what = [lang == .fa ? "Persian" : "English", dark ? "dark" : "light", widgets ? "widgets" : size,
                    tour ? "first run" : nil].compactMap { $0 }.joined(separator: ", ")
        XCTContext.runActivity(named: "Open the app: \(what)") { _ in app.launch() }
        app.activate()
        XCTAssertTrue(el(widgets ? "widgetGallery" : "grid").waitForExistence(timeout: 20), "the window did not open")
        settle()
        return lang.strings
    }

    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    var window: XCUIElement { app.windows.containing(.any, identifier: "grid").firstMatch }

    func click(_ id: String) {
        let e = el(id)
        XCTAssertTrue(e.waitForExistence(timeout: 5), "no \(id)")
        e.click()
    }

    func settle() { usleep(600_000) }

    /// Saves a screenshot of `element` (the main window by default; the whole screen when nil).
    func snap(_ name: String, of element: XCUIElement? = nil, screen: Bool = false) {
        let shot: XCUIScreenshot = screen ? XCUIScreen.main.screenshot() : (element ?? window).screenshot()
        let a = XCTAttachment(screenshot: shot)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }

    func text(_ id: String) -> String {
        let e = el(id)
        _ = e.waitForExistence(timeout: 3)
        return [e.label, e.value as? String ?? "", e.title].first { !$0.isEmpty } ?? ""
    }

    func pressEscape() { app.typeKey(.escape, modifierFlags: []) }

    // MARK: screens for the visual review

    /// Every screen, in Persian (light) and English (dark), like the mockups; the main window in the
    /// other two combinations too, at the 2-pane and 3-pane widths.
    func testScreens() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true), (.fa, true), (.en, false)] {
            let tag = "\(lang.rawValue)-\(dark ? "dark" : "light")"
            launch(lang, dark: dark)
            // The mockup's selection: Yalda night.
            click("day-2026-12-21")
            settle()
            snap("main-\(tag)")
            app.terminate()
            launch(lang, dark: dark, size: "1560x680")
            click("day-2026-12-21")
            settle()
            snap("wide-\(tag)")
            guard (lang == .fa) != dark else { continue }

            click("monthButton")
            XCTAssertTrue(el("month-12").waitForExistence(timeout: 3))
            settle()
            snap("months-\(tag)")
            pressEscape()

            click("newEvent")
            XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
            el("eventTitle").typeText(lang == .fa ? "تولد سارا" : "Sara’s birthday")
            settle()
            snap("editor-\(tag)")
            click("eventMonth")
            XCTAssertTrue(el("month-12").waitForExistence(timeout: 3), "the editor's 3x4 months")
            settle()
            snap("editor-months-\(tag)")
            pressEscape()
            click("cancel")

            click("export")
            XCTAssertTrue(el("exportSummary").waitForExistence(timeout: 3))
            settle()
            snap("export-\(tag)")
            click("close")

            app.typeKey(",", modifierFlags: .command)
            XCTAssertTrue(el("language").waitForExistence(timeout: 5))
            settle()
            snap("settings-\(tag)", of: app.windows.containing(.any, identifier: "language").firstMatch)
            app.typeKey("w", modifierFlags: .command)

            if !dark { menuBarPictures(tag) } // dark ones: testSystemDark, with the whole Mac dark
            app.terminate()

            // Every step of the tour.
            launch(lang, dark: dark, demo: false, tour: true)
            let s = lang.strings
            XCTAssertTrue(app.buttons[s.tourNext].waitForExistence(timeout: 8), "no tour")
            var step = 1
            while step < 12 {
                settle()
                snap("tour-\(tag)-\(step)")
                if app.buttons[s.tourDone].exists { app.buttons[s.tourDone].firstMatch.click(); break }
                let next = app.buttons[s.tourNext].firstMatch
                XCTAssertTrue(next.waitForExistence(timeout: 5), "tour step \(step + 1) did not show")
                next.click()
                step += 1
            }
            XCTAssertGreaterThan(step, 3, "the tour has its steps")
        }
    }

    /// The menu bar item, its panel (also with its 3x4 months open) and the Dock tile: whole-screen
    /// pictures, so the system's own appearance shows.
    func menuBarPictures(_ tag: String) {
        openMenuBarPanel()
        snap("menubar-\(tag)", screen: true)
        click("panelMonth")
        settle()
        snap("menubar-months-\(tag)", screen: true)
        pressEscape()
        pressEscape()
    }

    /// The menu bar and Dock pictures in dark mode: CI turns the whole Mac dark for this test.
    func testSystemDark() {
        for lang in AppLang.allCases {
            launch(lang, dark: true)
            menuBarPictures("\(lang.rawValue)-dark")
            app.terminate()
        }
    }

    /// The desktop widgets in both languages and appearances, the month and the 12 months.
    func testWidgets() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true), (.fa, true), (.en, false)] {
            let tag = "\(lang.rawValue)-\(dark ? "dark" : "light")"
            launch(lang, dark: dark, widgets: true, size: "700x520")
            XCTAssertTrue(app.staticTexts[lang == .fa ? "۲۷" : "27"].firstMatch.exists)
            snap("widgets-\(tag)", of: app.windows.firstMatch)
            app.terminate()
            launch(lang, dark: dark, widgets: true, months: true, size: "700x520")
            snap("widgets-months-\(tag)", of: app.windows.firstMatch)
            app.terminate()
        }
    }

    // MARK: behaviour

    func openMenuBarPanel() {
        let item = app.statusItems.firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no menu bar item")
        item.click()
        XCTAssertTrue(el("panelDate").waitForExistence(timeout: 5), "the menu bar panel did not open")
        settle()
    }

    /// The menu bar item and its panel show only the Persian date; the panel browses on its own.
    func testMenuBar() {
        for lang in AppLang.allCases {
            launch(lang)
            let item = app.statusItems.firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            XCTAssertTrue(item.title.contains(lang == .fa ? "آذر" : "Azar") || item.label.contains(lang == .fa ? "آذر" : "Azar"),
                          "menu bar item: \(item.title) / \(item.label)")
            openMenuBarPanel()
            XCTAssertEqual(text("panelDate"), lang == .fa ? "جمعه ۲۷ آذر ۱۴۰۵" : "Friday 27 Azar 1405")
            click("panelDay-2026-12-21")
            XCTAssertEqual(text("panelDate"), lang == .fa ? "دوشنبه ۳۰ آذر ۱۴۰۵" : "Monday 30 Azar 1405")
            click("panelNext")
            XCTAssertTrue(el("panelDay-2027-01-21").exists, "next month (Dey 1405) shown")
            click("panelToday")
            XCTAssertTrue(el("panelDay-2026-12-18").exists)
            // The main window did not move.
            XCTAssertEqual(text("selectedDay"), lang == .fa ? "۲۷ آذر ۱۴۰۵" : "December 18, 2026")
            click("panelOpen")
            app.terminate()
        }
    }

    func testFirstLaunchFollowsLanguage() {
        launch(.fa, demo: false)
        XCTAssertEqual(text("selectedDay"), "۲۷ آذر ۱۴۰۵")
        app.terminate()
        launch(.en, demo: false)
        XCTAssertEqual(text("selectedDay"), "December 18, 2026")
    }

    func testCalendarSwitchAndMonths() {
        let t = launch(.en)
        XCTAssertEqual(text("selectedDay"), "December 18, 2026")
        app.radioButtons[t.persian].firstMatch.click()
        XCTAssertEqual(text("selectedDay"), "27 Azar 1405")
        click("monthButton")
        click("month-1")
        XCTAssertTrue(el("day-2026-03-21").waitForExistence(timeout: 3), "Farvardin 1405 shown")
        click("nextMonth")
        XCTAssertTrue(el("day-2026-04-21").waitForExistence(timeout: 3), "Ordibehesht shown")
        click("today")
        XCTAssertEqual(text("selectedDay"), "27 Azar 1405")
        app.typeKey("2", modifierFlags: .command)
        XCTAssertEqual(text("selectedDay"), "December 18, 2026")
    }

    func testSelectingADayConverts() {
        launch(.en)
        click("day-2026-12-21")
        XCTAssertEqual(text("selectedDay"), "December 21, 2026")
        XCTAssertTrue(text("otherDate").contains("30 Azar 1405"))
        // The arrow keys move the selection.
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertEqual(text("selectedDay"), "December 22, 2026")
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertEqual(text("selectedDay"), "December 29, 2026")
        click("otherDate")
        XCTAssertEqual(text("selectedDay"), "8 Dey 1405")
    }

    func testPins() {
        launch(.en)
        XCTAssertTrue(el("pin-2026-12-18").exists)
        XCTAssertTrue(el("pin-2027-03-21").exists)
        click("day-2026-12-21")
        click("pinButton")
        XCTAssertTrue(el("pin-2026-12-21").waitForExistence(timeout: 3))
        let label = el("pin-2026-12-21").label
        XCTAssertTrue(label.contains("December 21, 2026") && label.contains("30 Azar 1405"), label)
        click("pinButton")
        XCTAssertTrue(el("pin-2026-12-21").waitForNonExistence(timeout: 3))
        click("clearAll")
        XCTAssertTrue(el("noPins").waitForExistence(timeout: 3))
    }

    func testAddEditDeleteEvent() {
        launch(.en)
        click("day-2026-12-24")
        click("newEventSide")
        el("eventTitle").typeText("Nima’s birthday")
        el("eventYear").click()
        el("eventYear").typeText("1380")
        XCTAssertTrue(text("eventPreview").contains("December 24, 2026"), text("eventPreview"))
        click("save")
        XCTAssertTrue(el("eventTitle").waitForNonExistence(timeout: 3))
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Nima’s birthday")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3), "the new event is in the day's list")
        row.click()
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
        XCTAssertEqual(el("eventTitle").value as? String, "Nima’s birthday")
        click("deleteEvent")
        XCTAssertTrue(row.waitForNonExistence(timeout: 3))
    }

    func testExportSummary() {
        launch(.en)
        click("export")
        XCTAssertTrue(text("exportSummary").contains("3 events, 60 dates"), text("exportSummary"))
        click("exportEvent-demo-sara")
        XCTAssertTrue(text("exportSummary").contains("2 events, 40 dates"), text("exportSummary"))
        XCTAssertTrue(el("saveIcs").isEnabled)
        click("close")
    }

    func testSettings() {
        launch(.en)
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(el("language").waitForExistence(timeout: 5))
        el("language").click()
        app.menuItems["فارسی"].click()
        // The selected day keeps its calendar; only the language changes.
        let persian = NSPredicate { _, _ in self.text("selectedDay").range(of: "[۰-۹]", options: .regularExpression) != nil }
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: persian, evaluatedWith: nil)], timeout: 5), .completed,
                       "the main window turns Persian: \(text("selectedDay"))")
        el("monthNames").click()
        app.menuItems[AppLang.fa.strings.namesAfghan].firstMatch.click()
        el("occasions").click()
        app.typeKey("w", modifierFlags: .command)
        click("day-2026-12-21")
        XCTAssertFalse(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "یلدا")).firstMatch.exists,
                       "occasions hidden")
    }
}
