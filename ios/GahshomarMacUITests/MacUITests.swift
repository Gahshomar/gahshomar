import AppKit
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
        // testMidnight needs the Mac's clock set (ios/scripts/midnight-test.sh).
        try XCTSkipIf(name.contains("testMidnight") != (env["MIDNIGHT"] == "1"), "runs in the midnight CI step")
        try XCTSkipIf(name.contains("testLayouts") != layoutRun, "runs in the other CI step")
        try XCTSkipIf(name.contains("testSystemDark") != darkRun, "runs in the system-dark CI step")
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    // MARK: helpers

    /// For the website's and the stores' pictures: dates of one's own, 6 and 8 days apart
    /// (rule pinned-dates-own-dates).
    static let ownDates = "2026-12-28,2027-01-03,2027-01-11"

    @discardableResult
    func launch(_ lang: AppLang, dark: Bool = false, demo: Bool = true, tour: Bool = false, widgets: Bool = false,
                months: Bool = false, pins: String = "2026-12-18,2027-03-21", size: String = "1180x680", today: String = "2026-12-18",
                extra: [String] = []) -> Strings {
        app = XCUIApplication()
        app.launchArguments = [
            "-GahshomarReset", "YES",
            "-GahshomarToday", today,
            "-AppleLanguages", "(\(lang.rawValue))",
            "-AppleLocale", lang == .fa ? "fa_IR" : "en_US",
            "-GahshomarAppearance", dark ? "dark" : "light",
            "-GahshomarWindow", size,
            "-NSQuitAlwaysKeepsWindows", "NO",
            "-ApplePersistenceIgnoreState", "YES",
        ]
        if demo { app.launchArguments += ["-GahshomarDemo", "YES"] }
        // The tour shows the first run as it is: only today is pinned.
        if !tour { app.launchArguments += ["-GahshomarNoTour", "YES", "-GahshomarPins", pins] }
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

    /// The toolbar's controls draw their text: on macOS 27 the year was there for the tests, but the
    /// picture had only its arrows. Counts the points across each control that have something drawn on
    /// them: an arrow alone is 8 points wide, every text here at least 22.
    func checkToolbarText(_ t: Strings) {
        let frame = window.frame
        guard let all = window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return XCTFail("no picture") }
        let scale = CGFloat(all.width) / frame.width
        let controls = [t.persian: app.radioButtons[t.persian].firstMatch, t.gregorian: app.radioButtons[t.gregorian].firstMatch,
                        "month": el("monthButton"), "year": el("yearButton"), "Today": el("today")]
        for (name, control) in controls {
            // The middle of the control, without its outline.
            let r = control.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
            let middle = r.insetBy(dx: 0, dy: r.height / 5)
            let drawn = drawnWidth(all, CGRect(x: middle.minX * scale, y: middle.minY * scale,
                                               width: middle.width * scale, height: middle.height * scale).integral) / scale
            XCTAssertGreaterThan(drawn, 14, "the toolbar shows no text on \(name)")
        }
    }

    /// How many columns of pixels in `rect` have one that stands out from the background, the most
    /// common grey.
    func drawnWidth(_ image: CGImage, _ rect: CGRect) -> CGFloat {
        guard let part = image.cropping(to: rect) else { return 0 }
        let w = part.width, h = part.height
        var grey = [UInt8](repeating: 0, count: w * h)
        let drew = grey.withUnsafeMutableBytes { bytes -> Bool in
            guard let c = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            c.draw(part, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drew else { return 0 }
        var counts = [Int](repeating: 0, count: 256)
        for g in grey { counts[Int(g)] += 1 }
        let background = counts.firstIndex(of: counts.max()!)!
        return CGFloat((0..<w).filter { x in (0..<h).contains { y in abs(Int(grey[y * w + x]) - background) > 40 } }.count)
    }

    func pressEscape() { app.typeKey(.escape, modifierFlags: []) }

    // MARK: screens for the visual review

    /// Every screen, in Persian (light) and English (dark), like the mockups; the main window in the
    /// other two combinations too, at the 2-pane and 3-pane widths.
    func testScreens() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true), (.fa, true), (.en, false)] {
            let tag = "\(lang.rawValue)-\(dark ? "dark" : "light")"
            launch(lang, dark: dark, pins: Self.ownDates)
            // The mockup's selection: Yalda night.
            click("day-2026-12-21")
            settle()
            snap("main-\(tag)")
            checkToolbarText(lang.strings)
            app.terminate()
            launch(lang, dark: dark, pins: Self.ownDates, size: "1560x680")
            click("day-2026-12-21")
            settle()
            snap("wide-\(tag)")
            guard (lang == .fa) != dark else { continue }

            click("monthButton")
            XCTAssertTrue(el("month-12").waitForExistence(timeout: 3))
            settle()
            snap("months-\(tag)")
            pressEscape()

            click("yearButton")
            settle()
            snap("years-\(tag)", screen: true)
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
            // All but Settings, which is in the app's menu on the Mac.
            let steps = TourStep.allCases.filter { $0 != .settings }
            for (i, step) in steps.enumerated() {
                let title = el("tour-\(step.rawValue)")
                XCTAssertTrue(title.waitForExistence(timeout: 8), "tour step \(i + 1) did not open")
                XCTAssertEqual(text("tour-\(step.rawValue)"), s.tour(step).title)
                settle()
                snap("tour-\(tag)-\(i + 1)", screen: true) // a popover can reach past the window
                click(step == steps.last ? "tourDone" : "tourNext")
                XCTAssertTrue(title.waitForNonExistence(timeout: 5), "tour step \(i + 1) stayed open")
            }
            // Only today is pinned, with a line about pinning another date, which goes with the second.
            XCTAssertTrue(el("pin-2026-12-18").exists && el("onePin").exists, "no line under the only pinned date")
            XCTAssertFalse(el("pin-2027-03-21").exists)
            snap("first-run-\(tag)")
            click("day-2026-12-20")
            click("pinButton")
            XCTAssertTrue(el("pin-2026-12-20").waitForExistence(timeout: 3) && el("onePin").waitForNonExistence(timeout: 3), "the line stays under two dates")
            // Again from Settings, with the keyboard: Return goes on, and Escape ends the last step.
            func again() {
                app.typeKey(",", modifierFlags: .command)
                click("tourAgain")
            }
            again()
            for (i, step) in steps.enumerated() {
                let title = el("tour-\(step.rawValue)")
                XCTAssertTrue(title.waitForExistence(timeout: 8), "Return did not open tour step \(i + 1)")
                if step == steps.last { pressEscape() } else { app.typeKey(.return, modifierFlags: []) }
                XCTAssertTrue(title.waitForNonExistence(timeout: 5), "tour step \(i + 1) stayed open")
            }
            // Escape on the first step skips the rest, also after a click in the window.
            again()
            let first = el("tour-\(steps[0].rawValue)")
            XCTAssertTrue(first.waitForExistence(timeout: 8), "the tour did not open again")
            click("day-2026-12-24") // the main window has the keyboard now
            XCTAssertTrue(first.exists, "a click in the window closed the tour")
            pressEscape()
            XCTAssertTrue(first.waitForNonExistence(timeout: 5), "Escape did not end the tour")
            XCTAssertFalse(el("tour-\(steps[1].rawValue)").waitForExistence(timeout: 2), "Escape went on to the next step")
        }
    }

    /// The steps of the how-to video, in the order a person does them: the video is made from these
    /// pictures, because macOS dims its screen while a test runs.
    func testHowTo() {
        for lang in [AppLang.en, .fa] {
            let t = launch(lang)
            func step(_ name: String) {
                settle()
                snap("howto-\(name)-\(lang.rawValue)")
            }
            let today = text("selectedDay")
            step("today")
            app.radioButtons[lang == .fa ? t.gregorian : t.persian].firstMatch.click()
            XCTAssertNotEqual(text("selectedDay"), today, "the other calendar did not open")
            step("switched")
            app.radioButtons[lang == .fa ? t.persian : t.gregorian].firstMatch.click()
            XCTAssertEqual(text("selectedDay"), today)

            click("day-2026-12-21")
            click("pinButton")
            XCTAssertTrue(el("pin-2026-12-21").waitForExistence(timeout: 3))
            step("pinned")

            click("day-2026-12-20") // in this month in both calendars
            click("newEventSide")
            XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
            let title = lang == .fa ? "تولد آرش" : "Arash’s birthday"
            el("eventTitle").typeText(title)
            step("editor")
            click("save")
            XCTAssertTrue(el("eventTitle").waitForNonExistence(timeout: 3))
            let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 3), "the new event is not in the day's list")
            step("saved")
            app.terminate()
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
            launch(lang, dark: true, pins: Self.ownDates)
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
            // The 2 x 2 widget has the year, and counts the events that it has no room for.
            for part in lang == .fa ? ["۱۴۰۵", "۲ رویداد دیگر"] : ["1405", "2 more"] {
                XCTAssertTrue(el("widgetSmall").descendants(matching: .any)
                    .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", part, part)).firstMatch.exists, "no \(part)")
            }
            snap("widgets-\(tag)", of: app.windows.firstMatch)
            // A clicked day of the month widget shows both its dates; before that, today's.
            func gregorian(_ day: Int) -> XCUIElement {
                app.staticTexts[lang == .fa ? "\(day == 18 ? "۱۸" : "۲۱") دسامبر ۲۰۲۶" : "December \(day), 2026"].firstMatch
            }
            XCTAssertTrue(gregorian(18).exists, "today's Gregorian date is not shown")
            let shown = app.staticTexts[lang == .fa ? "دوشنبه ۳۰ آذر ۱۴۰۵" : "Monday 30 Azar 1405"]
            XCTAssertFalse(shown.exists)
            click("widgetDay-2026-12-21")
            XCTAssertTrue(shown.waitForExistence(timeout: 5), "the clicked day's date is not shown")
            XCTAssertTrue(gregorian(21).exists, "the clicked day's Gregorian date is not shown")
            settle()
            snap("widgets-day-\(tag)", of: app.windows.firstMatch)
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

    /// Gahshomar > About Gahshomar opens the standard About window, with the app's full name.
    func testAbout() {
        for lang in AppLang.allCases {
            let t = launch(lang)
            // The app's own menu, after the Apple menu (which has an "About This Mac").
            let menu = app.menuBars.menuBarItems.element(boundBy: 1)
            menu.click()
            let about = menu.menuItems.matching(NSPredicate(format: "title CONTAINS %@", lang == .fa ? "دربارهٔ" : "About")).firstMatch
            XCTAssertTrue(about.waitForExistence(timeout: 3), "no About in the app's menu")
            about.click()
            let name = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", t.fullName, t.fullName)).firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5), "the About window does not show the full name")
            settle()
            snap("about-\(lang.rawValue)", screen: true)
            app.terminate()
        }
    }

    /// The menu bar item shows only the Persian date, its panel the selected day in both calendars; the
    /// panel browses on its own.
    func testMenuBar() {
        for lang in AppLang.allCases {
            launch(lang)
            let item = app.statusItems.firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            let date = lang == .fa ? "۲۷ آذر" : "27 Azar"
            XCTAssertTrue(item.title.contains(date) || item.label.contains(date),
                          "menu bar item: \(item.title) / \(item.label)")
            openMenuBarPanel()
            XCTAssertEqual(text("panelDate"), lang == .fa ? "جمعه ۲۷ آذر ۱۴۰۵" : "Friday 27 Azar 1405")
            XCTAssertEqual(text("panelOtherDate"), lang == .fa ? "۱۸ دسامبر ۲۰۲۶" : "December 18, 2026")
            click("panelDay-2026-12-21")
            XCTAssertEqual(text("panelDate"), lang == .fa ? "دوشنبه ۳۰ آذر ۱۴۰۵" : "Monday 30 Azar 1405")
            XCTAssertEqual(text("panelOtherDate"), lang == .fa ? "۲۱ دسامبر ۲۰۲۶" : "December 21, 2026")
            click("panelNext")
            XCTAssertTrue(el("panelDay-2027-01-21").exists, "next month (Dey 1405) shown")
            click("panelToday")
            XCTAssertTrue(el("panelDay-2026-12-18").exists)
            // The switch shows the selected day's month: December, not the November of 1 Azar.
            el("panelCalendar").radioButtons.element(boundBy: 1).click()
            XCTAssertTrue(el("panelDay-2026-12-31").waitForExistence(timeout: 3), "December 2026 not shown")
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
        click("yearButton")
        let later = app.menuItems["2028"].firstMatch
        XCTAssertTrue(later.waitForExistence(timeout: 3), "the list of years did not open")
        later.click()
        XCTAssertTrue(el("day-2028-12-15").waitForExistence(timeout: 3), "December 2028 shown")
        XCTAssertEqual(el("yearButton").value as? String, "2028")
    }

    /// A day before 1304 has the core's sentence under its two dates, that a document of the time may
    /// differ by a day; today has none.
    func testOldDateNote() {
        for lang in [AppLang.en, .fa] {
            // The coup of 3 Esfand 1299, Monday 21 February 1921.
            launch(lang, extra: ["-GahshomarSelect", "1921-02-21"])
            XCTAssertTrue(text("selectedDay").contains(lang == .fa ? "۱۲۹۹" : "1921"), text("selectedDay"))
            XCTAssertTrue(text("dateNote").contains(lang == .fa ? "یک روز فرق کند" : "may differ by a day"), text("dateNote"))
            XCTAssertGreaterThanOrEqual(el("dateNote").frame.minY, el("otherDate").frame.maxY - 1, "the note is not under the two dates")
            snap("old-date-\(lang.rawValue)")
            click("today")
            XCTAssertTrue(el("dateNote").waitForNonExistence(timeout: 5), "today has the note of old dates")
        }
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
        el("eventTitle").typeText("Violin exam")
        el("eventYear").click()
        el("eventYear").typeText("1380")
        XCTAssertTrue(text("eventPreview").contains("December 24, 2026"), text("eventPreview"))
        click("save")
        XCTAssertTrue(el("eventTitle").waitForNonExistence(timeout: 3))
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Violin exam")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3), "the new event is in the day's list")
        row.click()
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
        XCTAssertEqual(el("eventTitle").value as? String, "Violin exam")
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

    /// Clicking a pinned row shows that day, and dragging one changes the order.
    func testReorderPins() {
        launch(.en)
        let first = el("pin-2026-12-18"), second = el("pin-2027-03-21")
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        XCTAssertTrue(el("day-2027-03-21").waitForExistence(timeout: 3), "a click does not show the pinned day")
        XCTAssertEqual(text("selectedDay"), "March 21, 2027")
        settle()
        snap("pins-selected")
        click("nextMonth")
        click("nextMonth")
        XCTAssertTrue(el("day-2027-03-21").waitForNonExistence(timeout: 3))
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        XCTAssertTrue(el("day-2027-03-21").waitForExistence(timeout: 3), "a double click does not go back to the pinned day")
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        settle()
        XCTAssertLessThan(first.frame.midY, second.frame.midY)
        XCTContext.runActivity(named: "Drag the first pinned date below the second") { _ in
            let from = first.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            let to = second.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.95))
            from.click(forDuration: 0.6, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.6)
        }
        settle()
        XCTAssertGreaterThan(el("pin-2026-12-18").frame.midY, el("pin-2027-03-21").frame.midY, "the pinned date did not move")
        snap("pins-reordered")
        app.terminate()
        launch(.fa, dark: true)
        el("pin-2027-03-21").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        settle()
        snap("pins-selected-fa-dark")
    }

    // MARK: closing and reopening

    /// Quits the app and opens it again on the data it saved, as after an update. The system
    /// language stays English, so a language the app did not save would be lost too.
    func reopen(size: String) {
        app.terminate()
        app.launchArguments = ["-GahshomarToday", "2026-12-18", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-GahshomarAppearance", "light", "-GahshomarWindow", size,
                               "-NSQuitAlwaysKeepsWindows", "NO", "-ApplePersistenceIgnoreState", "YES"]
        XCTContext.runActivity(named: "Open the app: again, on what it saved") { _ in app.launch() }
        app.activate()
        XCTAssertTrue(el("grid").waitForExistence(timeout: 20), "the window did not open again")
        settle()
    }

    /// Opens Settings, runs `change` and closes Settings again.
    func inSettings(_ change: () -> Void) {
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(el("language").waitForExistence(timeout: 5))
        change()
        settle()
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(el("language").waitForNonExistence(timeout: 5))
    }

    func choose(_ option: String, in picker: String) {
        click(picker)
        let item = app.menuItems[option].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), "no option \(option)")
        item.click()
    }

    /// Drags the divider at `x` by `dx` points.
    func dragDivider(at x: CGFloat, by dx: CGFloat, _ what: String) {
        let w = window, f = w.frame
        XCTContext.runActivity(named: "Drag the divider: \(what)") { _ in
            let from = w.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x - f.minX, dy: f.height / 2))
            from.click(forDuration: 0.3, thenDragTo: from.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        settle()
    }

    /// The pinned dates from top to bottom, of the ones this test pins.
    func pinOrder() -> [String] {
        ["2026-12-18", "2026-12-21", "2027-03-21"].map { ($0, el("pin-\($0)")) }.filter { $0.1.exists }
            .sorted { $0.1.frame.midY < $1.1.frame.midY }.map(\.0)
    }

    /// Pinned dates (order, removals, an emptied table), events (added, changed, deleted), every
    /// setting, the calendar and the panes' widths are the same after the app was closed
    /// (qa/decisions.yml: pinned-dates-kept, events-and-settings-kept).
    func testKeptAfterReopening() {
        let size = "1560x680" // three panes, so both dividers are there
        let t = launch(.en, demo: false, size: size)
        func row(_ title: String) -> XCUIElement {
            app.buttons.containing(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        }

        // Every setting away from its English default (the language comes last).
        app.radioButtons[t.persian].firstMatch.click()
        inSettings {
            choose("Saturday", in: "weekStart")
            choose(t.namesAfghan, in: "monthNames")
            click("occasions")
        }

        // An event of one's own.
        click("day-2026-12-21")
        click("newEventSide")
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
        el("eventTitle").typeText("Violin")
        click("save")
        XCTAssertTrue(row("Violin").waitForExistence(timeout: 3))

        // Today and Nowruz are pinned (see launch); pin a third, then today again, so it comes last.
        click("pinButton")
        click("day-2026-12-18")
        click("pinButton")
        XCTAssertTrue(el("pin-2026-12-18").waitForNonExistence(timeout: 3))
        click("pinButton")
        settle()
        XCTAssertEqual(pinOrder(), ["2027-03-21", "2026-12-21", "2026-12-18"])

        // Both panes wider.
        let day = el("dayColumn").frame.minX, calendar = el("calendarPane").frame.maxX
        dragDivider(at: day - 2, by: -60, "a wider day column")
        dragDivider(at: calendar - 1, by: 40, "a wider month")
        let dayWide = el("dayColumn").frame.minX, calendarWide = el("calendarPane").frame.maxX
        XCTAssertLessThan(dayWide, day - 30, "the day column did not get wider")
        XCTAssertGreaterThan(calendarWide, calendar + 20, "the month did not get wider")
        snap("kept-before")

        reopen(size: size)
        snap("kept-after-reopening")
        XCTAssertEqual(text("selectedDay"), "27 Qaws 1405", "the calendar or the month names are lost")
        XCTAssertLessThan(el("day-2026-12-19").frame.minX, el("day-2026-12-18").frame.minX, "the week does not start on Saturday")
        XCTAssertEqual(el("dayColumn").frame.minX, dayWide, accuracy: 2)
        XCTAssertEqual(el("calendarPane").frame.maxX, calendarWide, accuracy: 2)
        XCTAssertEqual(pinOrder(), ["2027-03-21", "2026-12-21", "2026-12-18"], "the pinned dates or their order are lost")
        click("day-2026-12-21")
        XCTAssertTrue(row("Violin").waitForExistence(timeout: 3), "the event is gone")
        XCTAssertFalse(row("Yalda").exists, "cultural occasions are on again")

        // Change the event, and remove a pinned date.
        row("Violin").click()
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
        el("eventTitle").click()
        app.typeKey("a", modifierFlags: .command)
        el("eventTitle").typeText("Violin exam")
        click("save")
        XCTAssertTrue(row("Violin exam").waitForExistence(timeout: 3))
        click("pinButton")
        XCTAssertTrue(el("pin-2026-12-21").waitForNonExistence(timeout: 3))

        reopen(size: size)
        XCTAssertEqual(pinOrder(), ["2027-03-21", "2026-12-18"], "the removed date is back")
        click("clearAll")
        XCTAssertTrue(el("noPins").waitForExistence(timeout: 3))
        click("day-2026-12-21")
        XCTAssertTrue(row("Violin exam").waitForExistence(timeout: 3), "the changed title is lost")
        row("Violin exam").click()
        click("deleteEvent")
        XCTAssertTrue(row("Violin exam").waitForNonExistence(timeout: 3))
        inSettings { choose("فارسی", in: "language") }

        reopen(size: size)
        XCTAssertEqual(text("selectedDay"), "۲۷ قوس ۱۴۰۵", "the language is lost")
        XCTAssertTrue(el("noPins").exists, "the emptied table is not empty")
        click("day-2026-12-21")
        XCTAssertFalse(row("Violin").exists, "the deleted event is back")
        XCTAssertFalse(row("یلدا").exists, "cultural occasions are on again")
        snap("kept-after-reopening-fa")
    }
}
