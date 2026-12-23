import GahshomarKit
import XCTest

/// The app in the iOS Simulator: behaviour in Persian and English, and the screenshots for the
/// visual review (written to $SCREENSHOT_DIR when set, and attached to the test results).
/// The clock is fixed at 18 Dec 2026 (27 Azar 1405) so dates are predictable.
final class GahshomarUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        // CI runs the layout checks on their own devices (LAYOUT=1), the other tests on an iPhone,
        // and testTablet on an iPad.
        let layoutRun = ProcessInfo.processInfo.environment["LAYOUT"] == "1"
        try XCTSkipIf(name.contains("testLayouts") != layoutRun, "runs in the other CI step")
        if layoutRun { return }
        let tablet = name.contains("testTablet")
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        try XCTSkipIf(tablet != isPad, "runs on the other device")
    }

    // MARK: helpers

    @discardableResult
    func launch(_ lang: AppLang, dark: Bool = false, demo: Bool = true, tour: Bool = false, widgets: Bool = false,
                width: Double? = nil, textSize: String? = nil, extra: [String] = []) -> Strings {
        app = XCUIApplication()
        app.launchArguments = [
            "-GahshomarReset", "YES",
            "-GahshomarToday", "2026-12-18",
            "-AppleLanguages", "(\(lang.rawValue))",
            "-AppleLocale", lang == .fa ? "fa_IR" : "en_US",
            "-GahshomarAppearance", dark ? "dark" : "light",
        ]
        if demo { app.launchArguments += ["-GahshomarDemo", "YES"] }
        if !tour { app.launchArguments += ["-GahshomarNoTour", "YES"] }
        if widgets { app.launchArguments += ["-GahshomarWidgets", "YES"] }
        if let width { app.launchArguments += ["-GahshomarWidth", String(width)] }
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launchArguments += extra
        app.launch()
        XCTAssertTrue(el(widgets ? "widgetGallery" : "today").waitForExistence(timeout: 15))
        return lang.strings
    }

    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func tap(_ id: String) {
        let e = el(id)
        XCTAssertTrue(reveal(e), "no \(id)")
        e.tap()
    }

    /// Waits for an element, scrolling down when it is below the fold (forms and lists only
    /// create their rows as they come into view, so on a small iPhone they may not exist yet).
    @discardableResult
    func reveal(_ e: XCUIElement) -> Bool {
        if e.waitForExistence(timeout: 3) { return true }
        for _ in 0..<4 {
            app.swipeUp()
            if e.waitForExistence(timeout: 1) { return true }
        }
        return e.exists
    }

    func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }

    /// Closes a popover by tapping outside it, and waits until the element in it is gone.
    func closePopover(_ id: String) {
        for _ in 0..<3 where el(id).exists {
            let dismiss = app.otherElements["PopoverDismissRegion"]
            if dismiss.exists { dismiss.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
            _ = el(id).waitForNonExistence(timeout: 2)
        }
    }

    func settle() { _ = app.wait(for: .runningForeground, timeout: 1); usleep(400_000) }

    // MARK: screens for the visual review

    /// Every screen, in Persian (light) and English (dark), like the mockups; the main screen in the
    /// other two combinations too.
    func testScreens() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true)] {
            let t = launch(lang, dark: dark)
            let tag = lang.rawValue + (dark ? "-dark" : "-light")
            settle()
            snap("main-\(tag)")

            tap("day-2026-12-21")
            settle()
            snap("selected-yalda-\(tag)")
            XCTAssertTrue(app.staticTexts[lang == .fa ? "شب یلدا" : "Yalda night"].exists)

            tap("monthButton")
            XCTAssertTrue(el("month-12").waitForExistence(timeout: 3))
            settle()
            snap("month-picker-\(tag)")
            tap("month-1")
            settle()

            tap("yearButton")
            XCTAssertTrue(el("yearWheel").waitForExistence(timeout: 3))
            settle()
            snap("year-wheel-\(tag)")
            app.pickerWheels.firstMatch.adjust(toPickerWheelValue: lang == .fa ? "۱۴۰۷" : "2028")
            settle()
            XCTAssertTrue(el("yearButton").label.contains(lang == .fa ? "۱۴۰۷" : "2028"))
            closePopover("yearWheel")
            tap("today")

            tap("pinned")
            XCTAssertTrue(app.navigationBars[t.pinnedTitle].waitForExistence(timeout: 3))
            settle()
            snap("pinned-\(tag)")
            tap("done")

            tap("newEvent")
            XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
            settle()
            snap("editor-new-\(tag)")
            tap("eventMonth")
            settle()
            snap("editor-month-grid-\(tag)")
            tap("month-9")
            XCTAssertTrue(el("month-9").waitForNonExistence(timeout: 3))
            tap("cancel")
            XCTAssertTrue(el("eventTitle").waitForNonExistence(timeout: 3))
            sleep(1) // let the sheet finish closing before opening the next one

            tap("day-2026-12-19") // Sara's birthday, so her row is first in the list
            tap("row-demo-sara")
            XCTAssertTrue(reveal(el("eventPreview")))
            XCTAssertEqual(el("eventYear").value as? String, lang == .fa ? "۱۳۷۱" : "1371")
            settle()
            snap("editor-edit-\(tag)")
            tap("cancel")

            tap("export")
            XCTAssertTrue(el("exportSummary").waitForExistence(timeout: 3))
            settle()
            snap("export-\(tag)")
            tap("close")

            tap("settings")
            XCTAssertTrue(el("occasions").waitForExistence(timeout: 3))
            settle()
            snap("settings-\(tag)")
            // The week-start list open: Saturday, Sunday, Monday, in the order of the week.
            tap("weekStart")
            let days = t.weekdays
            let items = [6, 0, 1].map { app.buttons[days[$0] ?? ""].firstMatch }
            XCTAssertTrue(items[2].waitForExistence(timeout: 3), "week-start list did not open")
            let ys = items.map { $0.frame.minY }
            XCTAssertTrue(ys[0] < ys[1] && ys[1] < ys[2], "week-start choices out of order: \(ys)")
            settle()
            snap("settings-week-open-\(tag)")
            items[[6, 0, 1].firstIndex(of: lang.weekStart) ?? 0].tap()
            sleep(1)
            tap("done")
        }
        for (lang, dark) in [(AppLang.fa, true), (.en, false)] {
            launch(lang, dark: dark)
            settle()
            snap("main-\(lang.rawValue + (dark ? "-dark" : "-light"))")
        }
    }

    /// The widgets, at their sizes, in both languages and appearances (Persian date only).
    func testWidgets() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true), (.fa, true), (.en, false)] {
            launch(lang, dark: dark, widgets: true)
            XCTAssertTrue(app.staticTexts[lang == .fa ? "۲۷" : "27"].firstMatch.exists)
            settle()
            snap("widgets-\(lang.rawValue)-\(dark ? "dark" : "light")")
        }
    }

    /// iPad, landscape and portrait: grid, pinned table under it, side column (one control row).
    func testTablet() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true)] {
            XCUIDevice.shared.orientation = .landscapeLeft
            launch(lang, dark: dark)
            settle()
            if !el("day-2026-12-21").waitForExistence(timeout: 5) {
                snap("FAILED-ipad-\(lang.rawValue)")
                print(app.debugDescription)
            }
            tap("day-2026-12-21")
            tap("pinButton")
            settle()
            snap("ipad-landscape-\(lang.rawValue)-\(dark ? "dark" : "light")")
            XCTAssertTrue(el("pin-2026-12-21").exists)
            XCTAssertTrue(el("otherDate").label.contains(lang == .fa ? "۲۱" : "30 Azar 1405"))
            XCUIDevice.shared.orientation = .portrait
            settle()
            // Portrait keeps the board from 800 points (11-inch and larger); an iPad mini (744)
            // gets the phone layout, with the pinned dates behind the toolbar's Pinned button.
            if app.windows.firstMatch.frame.width >= 800 {
                XCTAssertTrue(el("pin-2026-12-21").waitForExistence(timeout: 3))
            } else {
                XCTAssertTrue(el("pinned").waitForExistence(timeout: 3))
            }
            snap("ipad-portrait-\(lang.rawValue)-\(dark ? "dark" : "light")")
        }
    }

    // MARK: behaviour

    func testFirstLaunchFollowsLanguage() {
        let t = launch(.fa, demo: false)
        // Persian opens on the Persian calendar, week from Saturday, with Persian digits.
        let seg = app.segmentedControls["calendarSwitch"]
        XCTAssertTrue(seg.buttons[t.persian].isSelected)
        XCTAssertTrue(el("monthButton").label.contains("آذر"))
        XCTAssertTrue(el("yearButton").label.contains("۱۴۰۵"))
        // One example event, today.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'row-'")).count == 1)
        XCTAssertTrue(el("removeSample").exists)

        let en = launch(.en, demo: false)
        XCTAssertTrue(app.segmentedControls["calendarSwitch"].buttons[en.gregorian].isSelected)
        XCTAssertTrue(el("monthButton").label.contains("December"))
    }

    func testCalendarSwitchAndMonths() {
        let t = launch(.en)
        app.segmentedControls["calendarSwitch"].buttons[t.persian].tap()
        XCTAssertTrue(el("monthButton").label.contains("Azar"))
        XCTAssertTrue(el("yearButton").label.contains("1405"))
        tap("nextMonth")
        XCTAssertTrue(el("monthButton").label.contains("Dey"))
        tap("previousMonth")
        tap("previousMonth")
        XCTAssertTrue(el("monthButton").label.contains("Aban"))
        // The month control opens all twelve months as a grid.
        tap("monthButton")
        for n in 1...12 { XCTAssertTrue(el("month-\(n)").waitForExistence(timeout: 5)) }
        tap("month-1")
        XCTAssertTrue(el("monthButton").label.contains("Farvardin"))
        // Swipe in reading direction.
        el("grid").swipeLeft()
        XCTAssertTrue(el("monthButton").label.contains("Ordibehesht"))
        // Tapping the other calendar's date switches the grid to it.
        tap("today")
        tap("otherDate")
        XCTAssertTrue(app.segmentedControls["calendarSwitch"].buttons[t.gregorian].isSelected)
        XCTAssertTrue(el("monthButton").label.contains("December"))
    }

    /// Home Screen quick actions: New Yearly Event opens the editor, Pinned Dates the pinned list.
    func testQuickActions() {
        launch(.en, extra: ["-GahshomarQuickAction", "new"])
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 5))
        let t = launch(.en, extra: ["-GahshomarQuickAction", "pinned"])
        XCTAssertTrue(app.navigationBars[t.pinnedTitle].waitForExistence(timeout: 5))
    }

    func testSelectingADayConverts() {
        launch(.en)
        tap("day-2026-12-21")
        XCTAssertTrue(el("selectedDay").label.contains("Monday"))
        XCTAssertTrue(el("selectedDay").label.contains("December 21, 2026"))
        XCTAssertTrue(el("otherDate").label.contains("30 Azar 1405"))
    }

    func testPins() {
        let t = launch(.en)
        tap("day-2026-12-21")
        XCTAssertEqual(el("pinButton").label, t.pin)
        tap("pinButton")
        XCTAssertEqual(el("pinButton").label, t.unpin)
        XCTAssertTrue(el("pinned").label.contains("(3)"))
        tap("pinned")
        XCTAssertTrue(el("pin-2026-12-21").waitForExistence(timeout: 3))
        // New pins go to the end, so this one counts from Nowruz, the row before it.
        XCTAssertTrue(el("pin-2026-12-21").label.contains("90 days"), el("pin-2026-12-21").label)
        tap("clearAll")
        XCTAssertTrue(app.staticTexts[t.noPins].waitForExistence(timeout: 3))
        tap("done")
        XCTAssertTrue(el("pinned").label.contains("(0)"))
    }

    func testAddEditDeleteEvent() {
        launch(.en, demo: false)
        tap("day-2026-12-19")
        tap("newEvent")
        let title = el("eventTitle")
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        // Saving without a title asks for one.
        tap("save")
        XCTAssertTrue(app.staticTexts["Give the event a title."].waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Sara’s birthday")
        tap("eventYear")
        el("eventYear").typeText("1371")
        XCTAssertTrue(reveal(el("eventPreview")))
        XCTAssertTrue(el("eventPreview").label.contains("34 years"))
        tap("save")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sara’s birthday'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        XCTAssertTrue(row.label.contains("This day"))
        row.tap()
        tap("deleteEvent")
        XCTAssertFalse(row.waitForExistence(timeout: 1))
    }

    func testExportSummary() {
        launch(.en)
        tap("export")
        let summary = el("exportSummary")
        XCTAssertTrue(summary.waitForExistence(timeout: 3))
        XCTAssertTrue(summary.label.hasPrefix("3 events, 60 dates"))
        let sara = app.buttons["exportEvent-demo-sara"].firstMatch
        XCTAssertTrue(sara.waitForExistence(timeout: 3))
        XCTAssertTrue(sara.isSelected)
        // On wide iPhones the center of the row is beyond the end of the title.
        sara.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let updated = expectation(for: NSPredicate(format: "label BEGINSWITH '2 events, 40 dates'"), evaluatedWith: summary)
        wait(for: [updated], timeout: 10) // slow runners take ~2 s per query
        XCTAssertFalse(sara.isSelected)
        XCTAssertTrue(el("shareIcs").isEnabled)
    }

    /// Every setting, changed on screen with its effect on the app checked, then changed back.
    /// Slow on purpose (a pause after each change) so the CI screen recording shows each one.
    func testSettings() {
        launch(.en)
        func change(_ picker: String, to option: String) {
            tap("settings")
            tap(picker)
            let item = app.buttons[option].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 3), "no option \(option)")
            item.tap()
            sleep(1)
            tap("done")
            _ = el("done").waitForNonExistence(timeout: 3)
            sleep(1)
        }
        func toggleOccasions() {
            tap("settings")
            let toggle = app.switches["occasions"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 3))
            toggle.switches.firstMatch.tap()
            sleep(1)
            tap("done")
            _ = el("done").waitForNonExistence(timeout: 3)
            sleep(1)
        }
        app.buttons["Persian"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(el("monthButton").label.contains("Azar"))

        // Week start: the grid's first column follows it.
        XCTAssertTrue(el("weekdays").label.hasPrefix("Mon"), el("weekdays").label)
        change("weekStart", to: "Saturday")
        XCTAssertTrue(el("weekdays").label.hasPrefix("Sat"), el("weekdays").label)
        snap("settings-effect-week-saturday")
        change("weekStart", to: "Monday")
        XCTAssertTrue(el("weekdays").label.hasPrefix("Mon"))

        // Afghan month names: Azar becomes Qaws in the month control and the day header.
        change("monthNames", to: "Hamal… (Afghan)")
        XCTAssertTrue(el("monthButton").label.contains("Qaws"), el("monthButton").label)
        XCTAssertTrue(el("selectedDay").label.contains("27 Qaws 1405"), el("selectedDay").label)
        snap("settings-effect-afghan-names")

        // Language: the whole app turns Persian (and right to left), Afghan names included.
        change("language", to: "فارسی")
        XCTAssertTrue(el("today").label.contains("امروز"), el("today").label)
        XCTAssertTrue(el("monthButton").label.contains("قوس"), el("monthButton").label)
        snap("settings-effect-persian")
        change("language", to: "English")
        XCTAssertTrue(el("today").label.contains("Today"))
        change("monthNames", to: "Farvardin…")
        XCTAssertTrue(el("monthButton").label.contains("Azar"))

        // Occasions: Yalda night leaves the day and the coming-up list, then comes back.
        tap("day-2026-12-21")
        sleep(1)
        XCTAssertTrue(app.staticTexts["Yalda night"].exists)
        toggleOccasions()
        XCTAssertFalse(app.staticTexts["Yalda night"].exists)
        snap("settings-effect-no-occasions")
        toggleOccasions()
        XCTAssertTrue(app.staticTexts["Yalda night"].waitForExistence(timeout: 3))

        // Show the tour again: its first step opens.
        tap("settings")
        tap("tourAgain")
        XCTAssertTrue(app.staticTexts[AppLang.en.strings.tour(.calendar).title].firstMatch.waitForExistence(timeout: 8))
        snap("settings-effect-tour")
        sleep(1)
    }

    // MARK: the tour

    /// The first launch opens the tour. Each step's tip names one control and sits right at it.
    func testTour() {
        for lang in AppLang.allCases {
            let t = launch(lang, demo: false, tour: true)
            let targets: [TourStep: String] = [
                .calendar: "calendarSwitch", .today: "today", .month: "monthButton", .grid: "grid",
                .day: "selectedDay", .other: "otherDate", .events: "dayList", .new: "newEvent",
                .export: "export", .pin: "pinButton", .pins: "pinned", .settings: "settings",
            ]
            for step in TourStep.allCases {
                let title = app.staticTexts[t.tour(step).title].firstMatch
                XCTAssertTrue(title.waitForExistence(timeout: 8), "\(lang) step \(step) did not show")
                XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", t.tour(step).body)).firstMatch.exists, "\(lang) step \(step) body")
                // The tip sits next to its control, not somewhere else on the screen.
                let target = el(targets[step]!)
                XCTAssertTrue(target.exists, "no target for \(step)")
                // Measured from the tip's nearest text (title on top, body below), so tall tips above a
                // bottom-bar control count as next to it.
                let body = app.staticTexts.matching(NSPredicate(format: "label == %@", t.tour(step).body)).firstMatch
                let tf = title.frame.union(body.frame), gf = target.frame
                let gap = max(tf.minY - gf.maxY, gf.minY - tf.maxY, 0)
                if step != .events && step != .grid {
                    XCTAssertLessThan(gap, 140, "\(lang) step \(step): tip is \(gap) pt from its control")
                }
                settle()
                snap("tour-\(lang.rawValue)-\(step.rawValue + 1)-\(step)")
                let next = app.buttons[step == TourStep.allCases.last ? t.tourDone : t.tourNext].firstMatch
                XCTAssertTrue(next.exists)
                next.tap()
            }
            XCTAssertFalse(app.staticTexts[t.tour(.settings).title].waitForExistence(timeout: 1))
        }
    }
}
