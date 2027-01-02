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
        // Midnight needs the Mac's clock set (ios/scripts/midnight-test.sh).
        let midnightRun = ProcessInfo.processInfo.environment["MIDNIGHT"] == "1"
        try XCTSkipIf(name.contains("testMidnight") != midnightRun, "runs in the other CI step")
        let tablet = name.contains("testTablet")
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        try XCTSkipIf(tablet != isPad, "runs on the other device")
    }

    override func tearDown() {
        endClip() // the test's video clip ends here, before the app is closed
        // Should XCTest have ended the test inside `openApp`, `bringBack` or `askToClose`, what was kept back there is said now.
        if opening || bringing || closing {
            opening = false
            bringing = false
            closing = false
            for issue in keptBack { super.record(issue) }
        }
        super.tearDown()
    }

    // MARK: helpers

    /// For the website's and the stores' pictures: dates of one's own, 6 and 8 days apart
    /// (rule pinned-dates-own-dates).
    static let ownDates = "2026-12-28,2027-01-03,2027-01-11"

    @discardableResult
    func launch(_ lang: AppLang, dark: Bool = false, demo: Bool = true, tour: Bool = false, widgets: Bool = false,
                pins: String = "2026-12-18,2027-03-21", width: Double? = nil, textSize: String? = nil, today: String = "2026-12-18",
                extra: [String] = []) -> Strings {
        app = XCUIApplication()
        app.launchArguments = [
            "-GahshomarReset", "YES",
            "-GahshomarToday", today,
            "-AppleLanguages", "(\(lang.rawValue))",
            "-AppleLocale", lang == .fa ? "fa_IR" : "en_US",
            "-GahshomarAppearance", dark ? "dark" : "light",
        ]
        if demo { app.launchArguments += ["-GahshomarDemo", "YES"] }
        // The tour shows the first run as it is: only today is pinned.
        if !tour { app.launchArguments += ["-GahshomarNoTour", "YES", "-GahshomarPins", pins] }
        if widgets { app.launchArguments += ["-GahshomarWidgets", "YES"] }
        if let width { app.launchArguments += ["-GahshomarWidth", String(width)] }
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launchArguments += extra
        // Xcode sends the app's log through a slow terminal, XCTest's own lines about every element
        // included: up to 400,000 lines a test. On iOS 27 queries waited for that until they timed out
        // (testPins, testTabletKeptAfterReopening, 2026-12-25). watch-sync-test.sh reads the app's own lines.
        // It also keeps the app's own lines out of the simulator's log. testSearch cannot have them either: with
        // the log on, iOS 27 took three minutes to find the event's field and the test stopped there (ios.yml
        // run 52893144998, 2026-12-31). It reads on screen what the app asked of the search (SearchProbe.swift).
        if !name.contains("WatchSync") { app.launchEnvironment["OS_ACTIVITY_MODE"] = "disable" }
        endClip() // the previous launch's clip ends before this app replaces it
        self.lang = lang
        openApp(app)
        XCTAssertTrue(el(widgets ? "widgetGallery" : "today").waitForExistence(timeout: 15))
        // Named once the app is on screen: each video clip starts at its test's first step, so it
        // opens on this app and not on the previous test's.
        if widgets {
            step("The widgets" + (dark ? ", dark mode" : ""), "ابزارک‌ها" + (dark ? "، حالت تیره" : ""))
        } else if let i = extra.firstIndex(of: "-GahshomarQuickAction"), i + 1 < extra.count {
            step("Home Screen quick action: \(extra[i + 1])", "میان‌بر صفحه اصلی: رویداد تازه")
        } else {
            step("Gahshomar in " + (lang == .fa ? "Persian" : "English") + (dark ? ", dark mode" : ""),
                 "گاه‌شمار به " + (lang == .fa ? "فارسی" : "انگلیسی") + (dark ? "، حالت تیره" : ""))
        }
        if recording { sleep(1) } // a moment on the opened app before the test acts
        return lang.strings
    }

    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    // MARK: opening the app

    /// What XCTest says when the simulator does not answer for a minute while the app is closed or opened.
    /// Both came on iOS 27, in a different test each time (three master runs on 2026-12-25 and 26:
    /// testMonthNames, testControlCenter, testExportSummary), and the next test opened the app at once.
    /// The app was not at fault: the record that the Mac made of itself in the third run shows the app
    /// started and idle, iOS not yet saying that it runs, and the Mac, with 7 GB, busy making room in
    /// its memory (ios/project.yml turns off one cause of that).
    static let simulatorLost = ["does not have a process ID", "Failed to terminate"]
    /// What XCTest says when the app, still running, is not brought back to the front within its minute
    /// (iOS 27, ios.yml run 53070762920, 2027-01-01: "current state: Running Background").
    /// An app that no longer runs is not meant: that is a failure as always.
    static let notBroughtBack = ["Failed to activate application", "current state: Running"]
    private var opening = false
    private var bringing = false
    private var closing = false
    private var keptBack: [XCTIssue] = []
    private var failedWhileOpening = false

    /// While the app is being opened, the two messages above are kept back for `openApp` to decide on, and
    /// while testSearch brings it back, the third for `bringBack`. "Failed to terminate" is also kept back for `askToClose`.
    /// Everything else, at any time, is a failure as always.
    override func record(_ issue: XCTIssue) {
        if opening, Self.simulatorLost.contains(where: { issue.compactDescription.contains($0) }) {
            keptBack.append(issue)
        } else if bringing, Self.notBroughtBack.allSatisfy({ issue.compactDescription.contains($0) }) {
            keptBack.append(issue)
        } else if closing, issue.compactDescription.contains("Failed to terminate") {
            keptBack.append(issue)
        } else {
            failedWhileOpening = failedWhileOpening || opening || bringing || closing
            super.record(issue)
        }
    }

    /// Closes the app if it runs and opens it with its launch arguments. XCTest gives the simulator one
    /// minute for each and has no setting for it. When the simulator lets that minute pass, the app is
    /// closed and opened once more, in the same test, and GitHub's page of the run gets a warning that
    /// says so. The test is not run again: it goes on from where it was. A second loss, and any other
    /// failure, fails the test with all that was said.
    ///
    /// Whether the test goes on after a failure is the test's own choice and is the same after this as
    /// before it: testLayouts and the tour's tests go on, to show every problem of a run and not only the
    /// first, and they open the app many times. Only an app that did not open ends every test here.
    func openApp(_ app: XCUIApplication) {
        let goesOn = continueAfterFailure
        var said: [XCTIssue] = []
        for attempt in 1...2 {
            keptBack = []
            failedWhileOpening = false
            opening = true
            continueAfterFailure = true // or XCTest ends the test inside launch(), before this can decide
            app.launch()
            opening = false
            said += keptBack
            if failedWhileOpening || (attempt == 2 && !keptBack.isEmpty) { break }
            continueAfterFailure = goesOn
            if keptBack.isEmpty { return }
            let words = keptBack.map(\.compactDescription).joined(separator: "; ").replacingOccurrences(of: "\n", with: " ")
            // GitHub shows a line of this form as a warning on the run's page.
            print("::warning title=The simulator lost the app::\(name): \(words). Opening it once more.")
            // The simulator has had its minute. The app it was asked for may have come meanwhile.
            _ = app.wait(for: .runningForeground, timeout: 60)
        }
        keptBack = []
        for issue in said { super.record(issue) } // all of them, so still without stopping at the first
        continueAfterFailure = false // without an app there is nothing more to check, in a test that goes on too
        XCTFail("the app did not open")
    }

    /// Brings the app, left by testSearch and still running, to the front again. As in `openApp`, one lost
    /// minute of the simulator is said as a warning and asked for once more; a second one fails the test.
    /// An app that no longer runs is not brought back: XCTest would start it anew, without its event
    /// (`-GahshomarReset`), and what it says then would be held against its writing to the search.
    func bringBack() {
        func ended() -> Bool {
            guard app.state == .notRunning else { return false }
            continueAfterFailure = false
            XCTFail("the app no longer runs: it was ended in the background, by iOS or by a crash. "
                + "The test cannot go on; this says nothing about what the app wrote to the search.")
            return true
        }
        let goesOn = continueAfterFailure
        var said: [XCTIssue] = []
        for attempt in 1...2 {
            keptBack = []
            failedWhileOpening = false
            if ended() { return }
            bringing = true
            continueAfterFailure = true // or XCTest ends the test inside activate()
            app.activate()
            bringing = false
            said += keptBack
            if failedWhileOpening || (attempt == 2 && !keptBack.isEmpty) { break }
            continueAfterFailure = goesOn
            if keptBack.isEmpty { return }
            let words = keptBack.map(\.compactDescription).joined(separator: "; ").replacingOccurrences(of: "\n", with: " ")
            keptBack = []
            print("::warning title=The simulator did not bring the app back::\(name): \(words). Waiting for it, then asking once more.")
            if app.wait(for: .runningForeground, timeout: 60) { return }
        }
        keptBack = []
        for issue in said { super.record(issue) }
        continueAfterFailure = false
        XCTFail("the app did not come back to the front")
    }

    /// Asks XCTest once to close the app, for testMidnight, which has another way when XCTest cannot: on iOS 27
    /// its minute passed with "Failed to terminate" (ios.yml run 53218519912). That alone does not end the
    /// test; it is returned, nil when XCTest said nothing. Whether the app is closed is for the caller to find out.
    func askToClose(_ app: XCUIApplication) -> String? {
        let goesOn = continueAfterFailure
        keptBack = []
        failedWhileOpening = false
        closing = true
        continueAfterFailure = true // or XCTest ends the test inside terminate()
        app.terminate()
        closing = false
        continueAfterFailure = goesOn
        let words = keptBack.map(\.compactDescription).joined(separator: "; ").replacingOccurrences(of: "\n", with: " ")
        keptBack = []
        if failedWhileOpening {
            continueAfterFailure = false
            XCTFail("something else failed while the app was being closed")
        }
        return words.isEmpty ? nil : words
    }

    /// The twelve buttons of the month grid are equal (Amir, 2026-12-25: "Ordibehesht" was smaller).
    func checkMonthButtons() {
        let first = el("month-1").frame.size
        for n in 2...12 {
            let size = el("month-\(n)").frame.size
            XCTAssertEqual(size.width, first.width, accuracy: 0.5, "month \(n)")
            XCTAssertEqual(size.height, first.height, accuracy: 0.5, "month \(n)")
        }
        // A popover is at most the screen less 19 points on each side (10 from iOS 26 on), and cuts what is wider.
        let beside: CGFloat = if #available(iOS 26, *) { 10 } else { 19 }
        let grid = el("month-1").frame.union(el("month-3").frame), margin: CGFloat = 8
        XCTAssertLessThanOrEqual(grid.width, app.windows.firstMatch.frame.width - 2 * (beside + margin) + 0.5,
                                 "the grid touches the popover's edges")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(grid), "the grid reaches past the screen")
    }

    /// The month grid with the other calendar's names, "Ordibehesht" the longest of them, also filled as the
    /// month shown.
    func testMonthNames() {
        for (lang, size) in [(AppLang.fa, nil), (.en, nil), (.en, "UICTContentSizeCategoryXXXL")] {
            let t = launch(lang, textSize: size)
            let tag = lang.rawValue + (size == nil ? "" : "-xxxl")
            app.segmentedControls.buttons[lang == .fa ? t.gregorian : t.persian].firstMatch.tap()
            settle()
            let year = el("yearButton").frame.width
            for picture in ["month-names", "month-names-second"] {
                openMonths()
                settle()
                snap("\(picture)-\(tag)")
                checkMonthButtons()
                tap("month-2")
                settle()
            }
            // Beside "Ordibehesht" the year may shrink, not lose its digits.
            XCTAssertGreaterThan(el("yearButton").frame.width, 0.8 * year, "no room for the year")
        }
    }

    /// The iPhone's tabs; a wide iPad has none.
    var pinnedTab: XCUIElement { app.tabBars.buttons[lang.strings.pinned].firstMatch }
    var calendarTab: XCUIElement { app.tabBars.buttons[lang.strings.calendarTab].firstMatch }

    func openPinnedTab() {
        step("The Pinned tab", "زبانهٔ سنجاق‌شده")
        pinnedTab.tap()
        XCTAssertTrue(el("pinnedList").waitForExistence(timeout: 5), "the Pinned tab did not open")
    }

    func openCalendarTab() {
        step("Back to the Calendar tab", "بازگشت به زبانهٔ تقویم")
        calendarTab.tap()
        XCTAssertTrue(el("dayList").waitForExistence(timeout: 5), "the Calendar tab did not open")
    }

    /// Scrolls the pinned dates until `e` can be tapped (three rows do not fit on an iPhone SE).
    func scrollPins(to e: XCUIElement) {
        for _ in 0..<4 where !(e.exists && e.isHittable) { el("pinnedList").swipeUp(velocity: .slow) }
    }

    func tap(_ id: String) {
        // On the iPhone these two are in the ⋯ menu.
        if ["settings", "export"].contains(id), !el(id).exists, el("more").exists {
            step("Open the ⋯ menu", "باز کردن فهرست ⋯")
            el("more").tap()
        }
        let e = el(id)
        XCTAssertTrue(reveal(e), "no \(id)")
        if let (en, fa) = Self.labels(id) { step(en, fa) }
        e.tap()
    }

    // MARK: captions for the recordings

    /// The language the app was last launched in: captions are written in it.
    var lang: AppLang = .en

    /// Names the next action for the recording's caption band (ios/scripts/caption_recordings.py
    /// cuts the recording per test and language and captions each clip with these lines).
    var recording: Bool { !(ProcessInfo.processInfo.environment["STEPS_FILE"] ?? "").isEmpty }

    func step(_ en: String, _ fa: String) { writeStep(["text": lang == .fa ? fa : en]) }

    /// Ends the current video clip (ios/scripts/caption_recordings.py), e.g. before a relaunch.
    func endClip() { writeStep(["end": true]) }

    private func writeStep(_ fields: [String: Any]) {
        guard let file = ProcessInfo.processInfo.environment["STEPS_FILE"], !file.isEmpty else { return }
        let test = name.split(separator: " ").last.map { String($0.dropLast()) } ?? name
        var line: [String: Any] = ["wall": Date().timeIntervalSince1970, "test": test, "lang": lang.rawValue]
        line.merge(fields) { $1 }
        guard var data = try? JSONSerialization.data(withJSONObject: line) else { return }
        data.append(0x0A)
        if let h = FileHandle(forWritingAtPath: file) {
            h.seekToEndOfFile()
            h.write(data)
            h.closeFile()
        } else {
            FileManager.default.createFile(atPath: file, contents: data)
        }
    }

    static func faDigits(_ n: Int) -> String {
        String(String(n).map { c in c.wholeNumberValue.map { Character(UnicodeScalar(0x06F0 + $0)!) } ?? c })
    }

    /// What tapping a control does, in English and Persian.
    static func labels(_ id: String) -> (String, String)? {
        if id.hasPrefix("day-") { return ("Pick a day", "برگزیدن یک روز") }
        if id.hasPrefix("month-") { return ("Pick a month", "برگزیدن یک ماه") }
        if id.hasPrefix("row-") { return ("Open the event", "باز کردن رویداد") }
        if id.hasPrefix("exportEvent-") { return ("Leave an event out of the export", "کنار گذاشتن یک رویداد از خروجی") }
        let known: [String: (String, String)] = [
            "today": ("Back to today", "بازگشت به امروز"),
            "monthButton": ("Open the month picker", "باز کردن انتخاب ماه"),
            "yearButton": ("Open the year picker", "باز کردن انتخاب سال"),
            "previousMonth": ("Previous month", "ماه پیش"),
            "nextMonth": ("Next month", "ماه بعد"),
            "showMonth": ("Show the whole month", "نمایش همهٔ ماه"),
            "pinButton": ("Pin or unpin the day", "سنجاق کردن یا برداشتن سنجاق روز"),
            "clearAll": ("Clear all pinned dates", "پاک کردن همه سنجاق‌ها"),
            "otherDate": ("Switch to the other calendar", "رفتن به تقویم دیگر"),
            "newEvent": ("New yearly event", "رویداد سالانه تازه"),
            "eventMonth": ("Pick the event's month", "برگزیدن ماه رویداد"),
            "eventYear": ("Type the year it began", "نوشتن سال آغاز"),
            "save": ("Save", "ذخیره"),
            "cancel": ("Cancel", "انصراف"),
            "deleteEvent": ("Delete the event", "پاک کردن رویداد"),
            "export": ("Add to my calendar", "افزودن به تقویم من"),
            "toCalendar": ("Add to a calendar on this device", "افزودن به تقویمی در همین دستگاه"),
            "close": ("Close", "بستن"),
            "settings": ("Open Settings", "باز کردن تنظیمات"),
            "done": ("Done", "بستن"),
            "weekStart": ("Week starts on", "آغاز هفته"),
            "monthNames": ("Persian month names", "نام ماه‌های شمسی"),
            "language": ("Language", "زبان"),
            "tourAgain": ("Show the tour again", "نمایش دوباره راهنما"),
        ]
        return known[id]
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

    /// Opens the twelve months. Once (iPhone SE, 2026-12-31, ios.yml 52864952275) nothing opened after the
    /// tap. A second tap tells the two causes apart: a tap that the simulator lost opens them now, a
    /// popover that the app cannot show any more still fails. The log says when it was needed.
    func openMonths() {
        tap("monthButton")
        if el("month-12").waitForExistence(timeout: 3) { return }
        print("NOTE: the first tap on the month button opened nothing")
        tap("monthButton")
        XCTAssertTrue(el("month-12").waitForExistence(timeout: 3), "the months do not open, even with a second tap")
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
            let t = launch(lang, dark: dark, pins: Self.ownDates)
            let tag = lang.rawValue + (dark ? "-dark" : "-light")
            settle()
            snap("main-\(tag)")

            tap("day-2026-12-21")
            settle()
            snap("selected-yalda-\(tag)")
            XCTAssertTrue(app.staticTexts[lang == .fa ? "شب یلدا" : "Yalda night"].exists)

            openMonths()
            settle()
            snap("month-picker-\(tag)")
            checkMonthButtons()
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

            openPinnedTab()
            settle()
            snap("pinned-\(tag)")
            // Five pins fold the month to one week; the handle opens it again.
            for d in ["2026-12-08", "2026-12-20"] { tap("day-\(d)") }
            XCTAssertTrue(el("showMonth").waitForExistence(timeout: 3), "five pins did not fold the month")
            settle()
            XCTAssertTrue(el("day-2026-12-20").exists, "the week shown is not the selected day's")
            XCTAssertFalse(el("day-2026-12-08").exists, "the month is not folded")
            snap("pinned-week-\(tag)")
            tap("showMonth")
            XCTAssertTrue(el("day-2026-12-08").waitForExistence(timeout: 3), "the month did not open")
            openCalendarTab()

            tap("newEvent")
            XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
            settle()
            snap("editor-new-\(tag)")
            tap("eventMonth")
            // All twelve months are in view, also when the keyboard was open.
            XCTAssertTrue(el("month-1").waitForExistence(timeout: 3))
            settle()
            XCTAssertTrue(el("month-1").isHittable && el("month-12").isHittable, "the month grid is cut")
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
            if lang == .fa {
                // For the how-to video: the other calendar and back, and one event saved.
                sleep(1)
                for other in [t.gregorian, t.persian] {
                    step(other, other)
                    app.buttons[other].firstMatch.tap()
                    sleep(1)
                }
                tap("newEvent")
                XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
                step("Give the event a title", "نوشتن عنوان رویداد")
                el("eventTitle").tap()
                el("eventTitle").typeText("سالگرد ازدواج")
                tap("save")
                XCTAssertTrue(reveal(app.buttons.matching(NSPredicate(format: "label CONTAINS 'سالگرد ازدواج'")).firstMatch))
            }
        }
        for (lang, dark) in [(AppLang.fa, true), (.en, false)] {
            launch(lang, dark: dark)
            settle()
            snap("main-\(lang.rawValue + (dark ? "-dark" : "-light"))")
        }
    }

    /// The widgets, at their sizes, in both languages and appearances.
    func testWidgets() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true), (.fa, true), (.en, false)] {
            let t = launch(lang, dark: dark, widgets: true)
            XCTAssertTrue(app.staticTexts[lang == .fa ? "۲۷" : "27"].firstMatch.exists)
            // qa/decisions.yml glance-persian-only: the Lock Screen widgets show only the Persian date;
            // those of the Home Screen list what is coming up (the demo's Sara's birthday).
            let event = lang == .fa ? "سارا" : "Sara"
            let medium = el("widgetMedium").staticTexts.allElementsBoundByIndex.map(\.label)
            XCTAssertTrue(medium.contains { $0.contains(event) }, "medium widget lists no event: \(medium)")
            // The 2 x 2 widget has the year, and two of Sara's birthday, Yalda, the memorial and Sadeh.
            let small = el("widgetSmall")
            for text in lang == .fa ? ["۱۴۰۵", "تولد سارا", "شب یلدا", "۲ رویداد دیگر"] : ["1405", "Sara’s birthday", "Yalda", "2 more"] {
                XCTAssertTrue(small.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists,
                              "the small widget lacks \(text)")
            }
            // The Control Center control's icon says the day and the month, for any day.
            let l = lang.rawValue
            for id in ["date-\(l)-iranian-09-27", "date-\(l)-iranian-02-28", "date-\(l)-afghan-06-31"] {
                XCTAssertTrue(el(id).exists, "no Control Center symbol \(id)")
            }
            XCTAssertFalse(el("controlMissing").exists)
            for id in ["glanceCircular", "glanceInline", "glanceInlineRTL", "glanceRectangular"] {
                let texts = el(id).staticTexts.allElementsBoundByIndex.map(\.label)
                XCTAssertFalse(texts.isEmpty, "\(id) shows nothing")
                if id.hasPrefix("glanceInline") {
                    // What is read: the "|", a space and the date. The characters of direction around them
                    // are not drawn, and one of them alone is no "|".
                    let date = Fmt(lang: lang, names: .iranian).long("2026-12-18", .persian)
                    XCTAssertEqual(LockLine.visible(texts[0]), LockLine.visible("| " + date), "no line after the system's date: \(texts[0])")
                }
                for t in texts {
                    XCTAssertFalse(t.contains(event), "\(id) shows an event: \(t)")
                    XCTAssertFalse(t.contains(lang == .fa ? "دسامبر" : "December"), "\(id) shows a Gregorian date: \(t)")
                    let countdown = lang == .fa ? ["دیگر", "فردا"] : ["in ", "tomorrow", "days"]
                    XCTAssertFalse(countdown.contains { t.lowercased().contains($0) }, "\(id) shows a countdown: \(t)")
                }
            }
            settle()
            snap("widgets-\(lang.rawValue)-\(dark ? "dark" : "light")")
            // The Lock Screen rectangular widget is below the fold on a phone.
            step("The Lock Screen widgets, scrolled down", "ابزارک‌های صفحهٔ قفل، پایین‌تر")
            el("widgetGallery").swipeUp()
            XCTAssertTrue(app.windows.firstMatch.frame.contains(el("glanceRectangular").frame))
            settle()
            snap("widgets-\(lang.rawValue)-\(dark ? "dark" : "light")-lower")
            // The switch of the 4 x 4 widget goes to today's month (27 Azar is in December; 1 Azar is not).
            step("Switch the widget to Gregorian and back", "تقویم ابزارک: میلادی و دوباره شمسی")
            let large = el("widgetLarge")
            func shows(_ title: String) -> Bool {
                large.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch.waitForExistence(timeout: 5)
            }
            XCTAssertTrue(shows(lang == .fa ? "آذر ۱۴۰۵" : "Azar 1405"))
            large.buttons[t.gregorian].tap()
            XCTAssertTrue(shows(lang == .fa ? "دسامبر ۲۰۲۶" : "December 2026"), "not the month of today")
            settle()
            snap("widgets-\(lang.rawValue)-\(dark ? "dark" : "light")-gregorian")
            large.buttons[t.persian].tap()
            XCTAssertTrue(shows(lang == .fa ? "آذر ۱۴۰۵" : "Azar 1405"), "not back to today's month")
            // The 4 x 4 widget shows today, then the tapped day, in both calendars (qa/decisions.yml selected-day-both-calendars).
            step("Tap a day in the 4 × 4 widget", "ضربه روی یک روز در ابزارک ۴ × ۴")
            let date = lang == .fa ? "دوشنبه ۳۰ آذر ۱۴۰۵" : "Monday 30 Azar 1405"
            let shown = large.staticTexts[date]
            XCTAssertFalse(shown.exists)
            XCTAssertTrue(large.staticTexts[lang == .fa ? "۱۸ دسامبر ۲۰۲۶" : "December 18, 2026"].exists, "today's Gregorian date is not shown")
            el("widgetDay-2026-12-21").tap()
            XCTAssertTrue(shown.waitForExistence(timeout: 5), "the tapped day's date is not shown")
            XCTAssertTrue(large.staticTexts[lang == .fa ? "۲۱ دسامبر ۲۰۲۶" : "December 21, 2026"].exists, "the tapped day's Gregorian date is not shown")
            settle()
            snap("widgets-\(lang.rawValue)-\(dark ? "dark" : "light")-day")
        }
    }

    /// Every state of the 2 x 2 widget (qa/decisions.yml small-widget-coming-up), to be looked at.
    func testSmallWidgetStates() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true), (.fa, true), (.en, false)] {
            launch(lang, dark: dark, widgets: true, extra: ["-GahshomarWidgetStates", "YES"])
            func says(_ id: String, _ text: String) -> Bool {
                el("small-" + id).descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists
            }
            let sadeh = lang == .fa ? "جشن سده" : "Sadeh"
            XCTAssertTrue(says("three", sadeh), "three events do not fit")
            XCTAssertTrue(says("smaller", sadeh), "three events with a long name do not fit")
            XCTAssertFalse(says("more", sadeh))
            XCTAssertTrue(says("more", lang == .fa ? "شب یلدا" : "Yalda"))
            XCTAssertTrue(says("more", lang == .fa ? "۲ رویداد دیگر" : "2 more"))
            settle()
            snap("widgets-small-\(lang.rawValue)-\(dark ? "dark" : "light")")
            el("widgetGallery").swipeUp()
            settle()
            snap("widgets-small-\(lang.rawValue)-\(dark ? "dark" : "light")-lower")
            XCTAssertTrue(says("smaller-141", sadeh), "three events with a long name do not fit the smallest iPhone's widget")
        }
    }

    /// The control in Control Center itself, added the way a person does it, at its smallest size and
    /// made larger. Everything on the way is the system's own and changes with iOS, so a step that is
    /// not found skips the test and leaves a picture: the pictures are what to look at.
    func testControlCenter() throws {
        guard #available(iOS 18.0, *) else { throw XCTSkip("controls came with iOS 18") }
        launch(.en)
        XCUIDevice.shared.press(.home) // leaving the app tells the control its language and day
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func find(_ what: String, _ e: XCUIElement) throws -> XCUIElement {
            if e.waitForExistence(timeout: 6) { return e }
            snap("control-center-stopped")
            print("Control Center: no \(what)\n\(system.debugDescription)")
            throw XCTSkip("Control Center has no \(what) here")
        }
        func item(_ format: String) -> XCUIElement {
            system.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
        }
        openControlCenter(system)
        snap("control-center-1-open")
        // The + in the corner starts editing; so does holding an empty spot.
        let add = item("label CONTAINS[c] 'Add a Control'")
        let edit = item("elementType == 9 AND (label ==[c] 'Add' OR label ==[c] 'Edit' OR label CONTAINS[c] 'Edit Controls' OR label CONTAINS[c] 'Customize')")
        if edit.waitForExistence(timeout: 3) { edit.tap() }
        if !add.waitForExistence(timeout: 3) {
            system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).press(forDuration: 1.5)
        }
        try find("Add a Control", add).tap()
        sleep(3)
        snap("control-center-2-all") // Apple's own controls, to compare with
        step("Look for Gahshomar", "جستجوی گاه‌شمار")
        let search = try find("search field", system.searchFields.firstMatch)
        search.tap()
        search.typeText("Gahshomar")
        sleep(8) // the first drawing of a control takes a while on a fresh simulator
        snap("control-center-2-gallery")
        // The keyboard covers the lower rows.
        let hide = system.keyboards.buttons.matching(NSPredicate(format: "label ==[c] 'search'")).firstMatch
        if hide.exists { hide.tap() }
        sleep(2)
        snap("control-center-2-gallery-full")
        // Its own date, on the real day of this Mac.
        let f = Fmt(lang: .en, names: .iranian), now = AppModel.localToday()
        let ours = "label CONTAINS '\(f.dayMonth(now, .persian))' OR label CONTAINS '\(f.year(now, .persian))' OR label CONTAINS 'Persian date'"
        let large = "label CONTAINS 'Persian date, large'"
        let control = item("(\(ours)) AND NOT (\(large))")
        try find("Gahshomar control", control).tap()
        sleep(8)
        snap("control-center-3-added")
        let placed = try find("added control", item(ours))
        // The handle in the lower right corner makes a control larger.
        step("Make it larger", "بزرگ‌تر کردن")
        for (name, x, y) in [("4-wide", 1.6, 0.0), ("5-large", 0.0, 1.6)] {
            let size = placed.frame.size
            let corner = placed.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95))
            corner.press(forDuration: 0.3, thenDragTo: corner.withOffset(CGVector(dx: x * size.width, dy: y * size.height)))
            sleep(4)
            // "2 by 1"; and what VoiceOver says.
            print("Control Center: \(name) is \(placed.value ?? "?") \(placed.frame), \(placed.label)")
            snap("control-center-\(name)")
        }
        // The second control, made for 2 x 2.
        try find("Add a Control", add).tap()
        sleep(3)
        // It can still have the words of the last search.
        let clear = item("elementType == 9 AND label ==[c] 'Clear text'")
        if clear.waitForExistence(timeout: 2) { clear.tap() }
        let again = try find("search field", system.searchFields.firstMatch)
        again.tap()
        if (again.value as? String)?.contains("Gahshomar") != true { again.typeText("Gahshomar") }
        sleep(4)
        try find("large Gahshomar control", item(large)).tap()
        sleep(8)
        let small = system.descendants(matching: .any).matching(NSPredicate(format: ours))
            .allElementsBoundByIndex.first { ($0.value as? String) == "1 by 1" }
        if let small {
            let size = small.frame.size
            let corner = small.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95))
            corner.press(forDuration: 0.3, thenDragTo: corner.withOffset(CGVector(dx: 1.6 * size.width, dy: 1.6 * size.height)))
            sleep(4)
        } else {
            print("Control Center: the large control was not found\n\(system.debugDescription)")
        }
        snap("control-center-6-large-day")
        // Out of editing: the controls as a person sees them.
        system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
        sleep(4)
        snap("control-center-7-done")
        print("Control Center:\n\(system.debugDescription)")
        XCUIDevice.shared.press(.home)
        sleep(1)
        XCUIDevice.shared.press(.home)

        // The same buttons when the app is in Persian.
        let before = AppModel.localToday()
        launch(.fa)
        XCUIDevice.shared.press(.home)
        openControlCenter(system)
        // iOS decides when it draws a control again; the log says how long it took. The control's label is
        // the weekday and its value the year. Midnight on this Mac can pass meanwhile (ios.yml run
        // 53218519912): the day before the change and the day it is now both count, as only the language
        // is looked at here. The day itself is testMidnight's.
        let fa = Fmt(lang: .fa, names: .iranian)
        let start = Date()
        var turned = false
        while !turned, Date().timeIntervalSince(start) < 60 {
            turned = item("label == '\(fa.weekday(before))' OR label == '\(fa.weekday(AppModel.localToday()))'")
                .waitForExistence(timeout: 5)
        }
        print("Control Center: \(turned ? "Persian" : "NOT Persian") after \(Int(Date().timeIntervalSince(start))) s")
        sleep(2)
        snap("control-center-8-persian")
        XCTAssertTrue(turned, "Control Center is still in English")
        XCUIDevice.shared.press(.home)
    }

    func openControlCenter(_ system: XCUIApplication, justBefore: () -> Void = {}) {
        sleep(1)
        step("Open Control Center", "باز کردن مرکز کنترل")
        // From the top right corner; an iPhone with a Home button opens it from the bottom.
        let homeButton = XCUIScreen.main.screenshot().image.size.height < 700
        let from = CGVector(dx: homeButton ? 0.5 : 0.93, dy: homeButton ? 0.999 : 0.004)
        justBefore()
        system.coordinate(withNormalizedOffset: from).press(
            forDuration: 0.05, thenDragTo: system.coordinate(withNormalizedOffset: CGVector(dx: from.dx, dy: homeButton ? 0.4 : 0.6)))
        sleep(2)
    }

    /// The line above the clock on the simulator's own Lock Screen, the iPhone in English and the app in
    /// Persian: the "|" has to stand between iOS's date and the app's, which only the picture shows.
    /// The steps through iOS's own editor differ between versions; where one is missing, the test
    /// is skipped with a picture and the names of what is on the screen.
    func testLockScreen() throws {
        launch(.fa)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let lock = Selector(("pressLockButton")) // the button on the side; XCTest has no public name for it
        guard XCUIDevice.shared.responds(to: lock) else { throw XCTSkip("no lock button here") }
        // A tap at the element's middle: `tap()` fails the test when XCTest cannot bring it into view.
        func touch(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        // However far it got, the next test starts from the Home Screen: out of iOS's editor, then home.
        defer {
            let cancel = system.buttons.matching(NSPredicate(format: "label ==[c] 'Cancel'")).firstMatch
            if cancel.exists { touch(cancel); sleep(2) }
            XCUIDevice.shared.press(.home)
            sleep(2)
            XCUIDevice.shared.press(.home)
        }
        func stopped(_ what: String) -> XCTSkip {
            snap("lock-screen-stopped")
            print("Lock Screen: no \(what)\n\(system.debugDescription)")
            return XCTSkip("the Lock Screen has no \(what) here")
        }
        func find(_ what: String, _ e: XCUIElement) throws {
            if !e.waitForExistence(timeout: 8) { throw stopped(what) }
        }
        // Only for a screen that stands still: while one moves, asking `isHittable` may fail the test.
        func canTap(_ e: XCUIElement) -> Bool { e.exists && !e.frame.isEmpty && e.isHittable }
        func within(_ seconds: TimeInterval, _ ready: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while Date() < end {
                if ready() { return true }
                usleep(500_000)
            }
            return ready()
        }
        // Waits until it is there and was at the same place twice, half a second apart.
        func standsStill(_ e: XCUIElement, atMost seconds: TimeInterval) -> Bool {
            var last = CGRect.zero
            return within(seconds) {
                let now = e.exists ? e.frame : CGRect.zero
                let still = !now.isEmpty && now == last
                last = now
                return still
            }
        }
        func item(_ format: String) -> XCUIElement {
            system.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
        }
        step("Lock the iPhone", "قفل کردن آیفون")
        _ = XCUIDevice.shared.perform(lock)
        sleep(2)
        _ = XCUIDevice.shared.perform(lock) // the first turns the screen off, the second on again
        sleep(2)
        snap("lock-screen-1")
        step("Change the Lock Screen", "تغییر صفحه قفل")
        system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).press(forDuration: 2)
        let customize = item("elementType == 9 AND label BEGINSWITH[c] 'Customize'")
        try find("Customize button", customize)
        snap("lock-screen-2-customize")
        touch(customize)
        sleep(3)
        // Some versions first ask which of the two screens to change.
        let which = item("elementType == 9 AND label CONTAINS[c] 'Lock Screen'")
        if which.exists { touch(which); sleep(3) }
        // The editor can still be opening now, and then a touch on the date is lost: on iOS 26 (ios.yml run
        // 53206837608) and in five runs on iOS 27 until 2027-01-01. Its Done button comes first, the box
        // around the date, which takes the touch, a moment later.
        let done = item("elementType == 9 AND label ==[c] 'Done'")
        if !standsStill(done, atMost: 30) {
            try find("Done button: the editor did not open", done)
            print("Lock Screen: the Done button did not stand still; going on, since it is there")
        }
        let date = item("elementType == 9 AND identifier == 'inline-widget-reticle-view'")
        _ = standsStill(date, atMost: 10)
        sleep(2)
        snap("lock-screen-3-editor")
        func touchDate() {
            // Without that name: the date stands right above the clock.
            if date.exists { touch(date) } else { system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.105)).tap() }
        }
        // Not the app's card in the app switcher, which the small iPhone tapped (ios.yml run 52925385140).
        let ours = item("(label CONTAINS[c] 'Gahshomar' OR label CONTAINS 'گاه' OR label CONTAINS '۱۴۰') AND NOT (identifier BEGINSWITH 'card:')")
        let title = item("label ==[c] 'Choose Widget'")
        touchDate()
        var listed = within(10) { ours.exists || title.exists }
        // The list covers Done. Where Done can still be tapped, the touch did nothing: once more, and only once.
        if !listed && canTap(done) {
            print("Lock Screen: the list of choices did not open; touching the date once more")
            touchDate()
            listed = within(10) { ours.exists || title.exists }
        }
        if !listed && canTap(done) { throw stopped("list of choices") }
        sleep(2)
        snap("lock-screen-4-choices")
        for _ in 0..<6 where !ours.exists { system.swipeUp() }
        try find("line of Gahshomar", ours)
        step("Choose Gahshomar's line", "انتخاب گاه‌شمار")
        touch(ours)
        sleep(4)
        snap("lock-screen-5-chosen")
        // The list lies over the editor: a tap beside it closes it.
        if !canTap(done) { system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap(); sleep(2) }
        try find("Done button", done)
        touch(done)
        sleep(3)
        let pair = item("elementType == 9 AND label CONTAINS[c] 'Wallpaper Pair'")
        if pair.exists { touch(pair); sleep(3) }
        _ = XCUIDevice.shared.perform(lock)
        sleep(2)
        _ = XCUIDevice.shared.perform(lock)
        sleep(3)
        step("The Persian date beside iOS's own", "تاریخ شمسی کنار تاریخ خود آیفون")
        snap("lock-screen-6-done")
        print("Lock Screen:\n\(system.debugDescription)")
    }

    /// iPad, landscape and portrait: grid, pinned table under it, side column (one control row).
    func testTablet() {
        for (lang, dark) in [(AppLang.fa, false), (.en, true)] {
            XCUIDevice.shared.orientation = .landscapeLeft
            launch(lang, dark: dark, pins: Self.ownDates)
            settle()
            if !el("day-2026-12-21").waitForExistence(timeout: 5) {
                snap("FAILED-ipad-\(lang.rawValue)")
                print(app.debugDescription)
            }
            tap("day-2026-12-21")
            tap("pinButton")
            XCTAssertTrue(el("pin-2026-12-21").waitForExistence(timeout: 3))
            tap("pinButton") // unpinned again: the pictures show dates of one's own only
            XCTAssertTrue(el("pin-2026-12-21").waitForNonExistence(timeout: 3))
            settle()
            snap("ipad-landscape-\(lang.rawValue)-\(dark ? "dark" : "light")")
            XCTAssertTrue(el("otherDate").label.contains(lang == .fa ? "۲۱" : "30 Azar 1405"))
            endClip() // simctl records portrait and landscape on the same portrait canvas
            XCUIDevice.shared.orientation = .portrait
            settle()
            if recording {
                writeStep(["text": lang == .fa ? "آیپد در حالت عمودی" : "iPad in portrait", "test": "testTabletPortrait"])
                sleep(4)
            }
            // Portrait keeps the board on every iPad (from 720 points; an iPad mini has 744).
            XCTAssertTrue(el("pin-2027-01-11").waitForExistence(timeout: 3))
            snap("ipad-portrait-\(lang.rawValue)-\(dark ? "dark" : "light")")
            tap("export")
            XCTAssertTrue(el("toCalendar").waitForExistence(timeout: 5))
            settle()
            snap("ipad-export-\(lang.rawValue)-\(dark ? "dark" : "light")")
            openCalendars()
            snap("ipad-calendars-\(lang.rawValue)-\(dark ? "dark" : "light")")
            endClip() // Finish portrait before the next language rotates the iPad.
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
        // A slow simulator shows the month some seconds after the tap.
        func shows(_ name: String, in control: String = "monthButton", line: UInt = #line) {
            let there = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", control, name))
            XCTAssertTrue(there.firstMatch.waitForExistence(timeout: 15), "\(name), not \(el(control).label)", line: line)
        }
        step("Show the Persian calendar", "نمایش تقویم شمسی")
        app.segmentedControls["calendarSwitch"].buttons[t.persian].tap()
        shows("Azar")
        shows("1405", in: "yearButton")
        tap("nextMonth")
        shows("Dey")
        tap("previousMonth")
        tap("previousMonth") // at once: neither tap may be lost
        shows("Aban")
        // The month control opens all twelve months as a grid.
        tap("monthButton")
        for n in 1...12 { XCTAssertTrue(el("month-\(n)").waitForExistence(timeout: 5)) }
        tap("month-1")
        shows("Farvardin")
        // Swipe in reading direction.
        el("grid").swipeLeft()
        shows("Ordibehesht")
        // Tapping the other calendar's date switches the grid to it.
        tap("today")
        tap("otherDate")
        XCTAssertTrue(app.segmentedControls["calendarSwitch"].buttons[t.gregorian].isSelected)
        shows("December")
    }

    /// Home Screen quick actions: New Yearly Event opens the editor. The menu of the icon has no
    /// pinned dates (qa/decisions.yml app-icon-menu).
    func testQuickActions() {
        launch(.en, extra: ["-GahshomarQuickAction", "new"])
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 5))
        for lang in [AppLang.en, .fa] {
            let t = launch(lang)
            let icon = homeScreenIcon()
            step("Hold the icon", "نگه داشتن نماد")
            // On iOS 26 and 27 XCTest then waits a minute for the Home Screen to come to rest, which it
            // does not do with the menu open ("App animations complete notification not received, will
            // attempt to continue", twice a run in ios.yml runs 52725719787 and 52742943537; not on
            // iOS 18). XCTest has no setting for that wait, and a way around it was not found without
            // a Mac to try it on, so the two minutes are still spent here.
            icon.press(forDuration: 1.5)
            let home = Self.springboard
            // Apple's Calendar, opened by testAddToCalendar, may ask to send notifications just now, over the
            // menu (iOS 27, ios.yml run 52893144998, 2026-12-31): then no, and the icon is held again.
            let question = home.alerts.matching(NSPredicate(format: "label CONTAINS 'Notifications'"))
                .buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
            if question.waitForExistence(timeout: 2) {
                print("NOTE: Apple's question about notifications lay over the icon's menu")
                question.tap()
                sleep(1)
                XCUIDevice.shared.press(.home)
                sleep(1)
                icon.press(forDuration: 1.5)
            }
            func entry(_ title: String) -> XCUIElement {
                home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            }
            XCTAssertTrue(entry(t.newEvent).waitForExistence(timeout: 5), "no \(t.newEvent) in the icon's menu")
            XCTAssertTrue(entry(t.today).exists, "no \(t.today) in the icon's menu")
            XCTAssertFalse(entry(t.pinnedTitle).exists, "pinned dates in the icon's menu")
            sleep(1)
            snap("icon-menu-\(lang == .fa ? "fa" : "en")")
            XCUIDevice.shared.press(.home)
        }
    }

    /// The app's icon among the others. Light only: the simulator's Home Screen keeps light icons in dark mode.
    func testHomeScreenIcon() {
        launch(.en)
        _ = homeScreenIcon()
        sleep(2)
        snap("home-screen")
    }

    /// Leaves the app and turns to the page of the Home Screen with its icon.
    func homeScreenIcon() -> XCUIElement {
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = home.icons["Gahshomar"].firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10), "no icon named Gahshomar")
        step("The icon on the Home Screen", "نماد برنامه در صفحهٔ اصلی")
        for _ in 0..<4 where !icon.isHittable {
            home.swipeLeft()
            sleep(1)
        }
        XCTAssertTrue(icon.isHittable, "the icon is not on the Home Screen")
        return icon
    }

    /// The iPhone's search finds an event and an occasion by name; choosing one opens its day. A
    /// deleted event is gone from it (qa/decisions.yml search-finds-events).
    ///
    /// The only test that may repeat what it did (qa/decisions.yml only-test-search-repeats, 2027-01-01):
    /// the simulator's search took from seconds to more than ten minutes to have the app's entries, and
    /// sometimes never did. First the test waits until the app finds its event in the index itself. An app
    /// that did not ask for the write, or was refused, is at fault: the test fails. One that asked and has
    /// no answer yet is waited for, as the search is then slow. If what the app says cannot be read, it is
    /// not known: the test neither waits nor repeats on it but fails with that reason. When the simulator's
    /// search gives nothing, or its screen does not work, the search is ended and made again, four times at most and none begun
    /// after 20 minutes, each time with a warning in the log. Opening a search without a field again, and
    /// the app's second call to the front (`bringBack`), come on top and are warnings too. A wrong date is
    /// never asked again, and the deleted event is looked for five times in one search.
    func testSearch() {
        // In no other test: another test's event, left in the index, must not pass for this one's.
        let word = "Viola", title = "Viola exam"
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let spotlight = XCUIApplication(bundleIdentifier: "com.apple.Spotlight")
        func spotlightField() -> XCUIElement {
            spotlight.textFields.firstMatch.exists ? spotlight.textFields.firstMatch : spotlight.searchFields.firstMatch
        }
        /// These words, once: with "Violin examViolin exam", from two searches, nothing is found and the
        /// check of the deleted event proves nothing (iOS 26, 2026-12-25).
        func holds(_ words: String) -> Bool {
            let value = (spotlightField().value as? String ?? "").lowercased()
            return value.components(separatedBy: words.lowercased()).count == 2
        }
        /// Empties the field, which can still have the last words, and types these.
        func enter(_ words: String) {
            let field = spotlightField()
            guard field.exists else { return print("Search: the field is gone before typing \(words)") }
            if !spotlight.keyboards.firstMatch.exists { field.tap() }
            let clear = spotlight.buttons["Clear text"].firstMatch
            if clear.exists { clear.tap() }
            field.typeText(words)
            sleep(3)
            if !holds(words) { print("Search: the field has \(field.value ?? "nothing") after typing \(words)") }
        }
        /// The app's own line about the index (SearchProbe.swift), as read just now. Nil when it cannot be read:
        /// then what the app says is not known, and an earlier line never stands in for it.
        var index: String?
        /// Which of the app's calls of the index the line named when the app was last left for a search, to
        /// tell a write asked for since from an older one. Nil: not known.
        var callBefore: Int? = 0
        /// From then on the app rightly writes its items without the event.
        var deleted = false
        func callNumber(_ line: String?) -> Int? {
            guard let line, let found = line.range(of: "call=[0-9]+", options: .regularExpression) else { return nil }
            return Int(line[found].dropFirst("call=".count))
        }
        func readIndex() {
            let line = el("searchProbe")
            guard line.exists else {
                index = nil
                print("Search: the app's line cannot be read: what the app says of the index is not known")
                return
            }
            let now = line.label
            if now != index { print("Search: the app says \(now)") }
            index = now
        }
        /// The app finds the event in the index, and it is the app that asked for it to be written.
        func indexHasEvent() -> Bool {
            guard let line = index else { return false }
            return line.contains("asked=1 ") && line.range(of: "query=[1-9]", options: .regularExpression) != nil
        }
        /// Reads the line anew: did the app, since it was left for the last search, ask for the write without
        /// being refused? Without an answer yet it did: then the search is slow. If it did not, the app is at
        /// fault and the test fails. If the line cannot be read, that is not known: the test fails too, and
        /// says so. The line is up to two seconds old, and a busy simulator can tell the app late that it was
        /// left: so 20 seconds for it.
        func appAsked() -> Bool {
            for i in 1...5 {
                readIndex()
                if let line = index, let call = callNumber(line), let before = callBefore, call > before {
                    let event = line.contains("asked=1 ") || (deleted && line.contains("asked=0 "))
                    if event, line.contains("write=waiting") || line.contains("write=ok") { return true }
                }
                if i < 5 { sleep(5) }
            }
            guard let line = index, let call = callNumber(line), let before = callBefore else {
                XCTFail("not known whether Gahshomar wrote its event to the device's search: its line could not be read "
                    + (callBefore == nil ? "before the app was left" : "now") + ", so the search is not made again")
                return false
            }
            if call < before {
                XCTFail("the app was started anew while the test was in the search, so what it wrote before is not known (\(line))")
                return false
            }
            XCTFail("the app is at fault: Gahshomar did not write its event to the device's search when it was left (\(line))")
            return false
        }
        /// Why the last search gave nothing.
        var trouble = ""
        /// How often the search was opened again because it had no field, in the whole test.
        var reopened = 0
        /// Opens the search and types. Nil when its screen does not work.
        func search(_ words: String) -> XCUIElement? {
            // The app is in front here. Only a write asked for after this reading counts for a repeat.
            _ = el("searchProbe").waitForExistence(timeout: 5)
            readIndex()
            callBefore = callNumber(index)
            XCUIDevice.shared.press(.home) // leaving the app writes the index
            sleep(4)
            step("Search the iPhone: \(words)", "جستجو در آیفون: \(words)")
            var field = spotlight.textFields.firstMatch
            // The simulator's search can open without its field, or lose it when XCTest brings the search to
            // the front to type (iPhone SE and iOS 27, 2026-12-25). It stayed so six times when it was only
            // closed: end it, open the app in between, and open it again.
            var without = 0
            for i in 1...6 {
                XCUIDevice.shared.press(.home)
                sleep(1)
                system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                    .press(forDuration: 0.05, thenDragTo: system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)))
                field = spotlight.textFields.firstMatch.waitForExistence(timeout: 5) ? spotlight.textFields.firstMatch : spotlight.searchFields.firstMatch
                // Before a touch, XCTest "opens" an app that it does not yet know to be in front. Done to the
                // search, that takes the field away, on iOS 27 under the tap, which then fails the test at once
                // (2026-12-25). In the master runs of 2026-12-24 to 26, in the jobs ui, small and newest, all
                // eight tests in which XCTest did that failed, and it did not happen in one that passed. So
                // the field is touched only once XCTest knows that the search is in front; if it does not
                // learn it in ten seconds, this try is over like one without a field.
                if field.exists, spotlight.wait(for: .runningForeground, timeout: 10), field.exists {
                    field.tap()
                    sleep(1)
                    if field.exists { break }
                }
                without = i
                print("Search: opened without a field, try \(i) of 6")
                if i == 6 { break } // what is printed after it shows the search as it is
                XCUIDevice.shared.press(.home)
                spotlight.terminate()
                bringBack()
                sleep(2)
            }
            if without > 0 {
                let times = min(without, 5)
                reopened += times
                print("::warning title=testSearch opened the search again::testSearch on \(UIDevice.current.name): the search opened without its field "
                    + "and was opened again, \(times) of at most 5 times for \(words), \(reopened) in this test so far.")
            }
            guard field.waitForExistence(timeout: 5) else {
                trouble = "the search opened without its field"
                return nil
            }
            enter(words)
            if !holds(words) { enter(words) } // what was typed can get lost
            guard holds(words) else {
                trouble = "the search field does not have the words typed"
                return nil
            }
            return spotlight.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '30 Azar 1405'")).firstMatch
        }
        /// The app's results can be below those of the web, and are not there for the test until then.
        func scroll(to result: XCUIElement) {
            let from = spotlight.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) // above the keyboard
            for _ in 1...3 where !result.exists {
                from.press(forDuration: 0.05, thenDragTo: spotlight.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
            }
        }
        /// Taps a result at its middle. The web's results can fill the screen and leave the app's under the
        /// search field: `tap()` then "scrolls it to visible" and taps the field (iPhone SE on iOS 18, ios.yml
        /// run 52925385140, 2026-12-31: hit point {37.5, 419.2}; the app stayed behind and the test read the
        /// day it had left). So the results are dragged up until the result's middle is above the field.
        func choose(_ result: XCUIElement) {
            let from = spotlight.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            func under() -> Bool {
                let field = spotlightField()
                return result.exists && field.exists && result.frame.midY > field.frame.minY - 10
            }
            for _ in 1...4 where under() {
                from.press(forDuration: 0.05, thenDragTo: spotlight.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
                sleep(1)
            }
            let field = spotlightField()
            print("Search: the result is at \(result.exists ? "\(result.frame)" : "nowhere"), the field at \(field.exists ? "\(field.frame)" : "nowhere")")
            result.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if !app.wait(for: .runningForeground, timeout: 10) { print("Search: the app did not come to the front after the tap on the result") }
        }
        /// Asks for the results anew.
        func typeAgain(_ words: String) {
            // What was typed can get lost (iOS 26, 2026-12-25): then all of it again, not only the last letter.
            guard holds(words) else { return enter(words) }
            let field = spotlightField()
            if !spotlight.keyboards.firstMatch.exists { field.tap() }
            field.typeText(XCUIKeyboardKey.delete.rawValue + String(words.suffix(1)))
            // The last letter typed again can leave other words in the field. On an iPhone SE with iOS 18
            // every such typing was followed by all of the words typed anew (ios.yml run 52742943537,
            // 2026-12-30: "m", then "Violin exam", three times over), so every second look was at the
            // results of a search for something else. What the field then has is looked at here, at once,
            // and said, and the words are put in again before anybody looks at the results.
            sleep(1)
            if !holds(words) {
                print("Search: the field has \(spotlightField().value ?? "nothing") after the last letter of \(words) was typed again: typing all of it")
                enter(words)
            }
        }
        /// Whether it is among the results. What was just put into the index can come late (on iOS 27 after
        /// half a minute), and results on screen are not renewed: the last letter is typed again.
        func shows(_ result: XCUIElement, for words: String, tries: Int) -> Bool {
            for i in 1...tries {
                if result.waitForExistence(timeout: 15) { print("Search: found on try \(i)"); return true }
                scroll(to: result)
                if result.exists { print("Search: found further down, try \(i)"); return true }
                // So that a failure names what was searched for on each try.
                print("Search: not found on try \(i); the field has \(spotlightField().value ?? "nothing")")
                typeAgain(words)
            }
            // What was typed last gets a look too: once the event came five seconds after it, and nobody
            // looked (iPhone SE on iOS 18, ios.yml run 52742943537, 2026-12-30).
            if result.waitForExistence(timeout: 15) { print("Search: found after the last typing"); return true }
            return false
        }
        /// In the open app, until it finds the event in the index itself, and at most this long. Opening and
        /// leaving the app again and again instead only gives the search more to do: each time the app is
        /// left it writes everything anew.
        func waitForIndex(atMost seconds: TimeInterval) {
            let start = Date()
            while true {
                guard appAsked() else { return }
                let waited = Date().timeIntervalSince(start)
                if indexHasEvent() { return print("Search: the index has the event after \(Int(waited)) s") }
                if waited > seconds { break }
                endClip() // the wait is not for the video
                sleep(5)
            }
            print("::warning title=The app's index is late::testSearch on \(UIDevice.current.name): the app asked for its event to be written, "
                + "but does not find it in the index after \(Int(seconds)) s (\(index ?? "not known")). Searching all the same.")
        }
        /// The app's entry with another date than it should have: an answer, and a wrong one.
        func wrongDate(_ words: String) -> XCUIElement? {
            let other = "(label CONTAINS '· Yearly event' OR label CONTAINS '· Occasion') AND NOT (label CONTAINS '30 Azar 1405')"
            let whole = spotlight.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ AND " + other, words)).firstMatch
            if whole.exists { return whole }
            let parts = spotlight.cells.containing(NSPredicate(format: "label CONTAINS %@", words)).containing(NSPredicate(format: other)).firstMatch
            return parts.exists ? parts : nil
        }
        let most = 4
        var repeats = 0
        let began = Date()
        /// Whether the search may be made again, and if so, goes back to the app and says it in the log and on
        /// the run's page. What the app says of its index is read anew before it is decided; without
        /// that, no repeat.
        func mayRepeat() -> Bool {
            guard repeats < most, Date().timeIntervalSince(began) < 20 * 60 else {
                print("Search: \(trouble); no more repeats after \(repeats) of \(most) and \(Int(Date().timeIntervalSince(began))) s")
                return false
            }
            endClip()
            XCUIDevice.shared.press(.home)
            spotlight.terminate()
            bringBack()
            sleep(3) // the line is renewed every two seconds
            guard appAsked() else { return false }
            repeats += 1
            print("::warning title=testSearch repeats its search::testSearch on \(UIDevice.current.name), repeat \(repeats) of \(most): "
                + "\(trouble). The app asked for the write when it was left and was not refused (\(index ?? "not known")).")
            return true
        }
        /// Searches, and again as `mayRepeat` allows. With `shown` false only the search's screen has to
        /// work: what it shows is the caller's to judge, and is never asked for again here.
        func find(_ words: String, shown: Bool = true) -> XCUIElement? {
            while true {
                if let result = search(words) {
                    if !shown || shows(result, for: words, tries: 3) { return result }
                    if let wrong = wrongDate(words) {
                        XCTFail("the app is at fault: the search has \(words) with a wrong date: \(wrong.label)\n\(spotlight.debugDescription)")
                        return nil
                    }
                    trouble = "the search gave nothing for \(words)"
                }
                print("Search: \(trouble)\n\(spotlight.debugDescription)")
                guard mayRepeat() else { return nil }
                // Time for the search, without giving it more to do.
                sleep(30)
                if !deleted { waitForIndex(atMost: 150) }
            }
        }
        func notFound(_ words: String) -> String {
            "\(trouble) (\(words)), after \(repeats) repeats. Before the last search the app said: \(index ?? "not known")"
        }

        launch(.en, demo: false, extra: ["-GahshomarSearchProbe", word])
        tap("day-2026-12-21")
        tap("newEvent")
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
        el("eventTitle").typeText(title)
        tap("save")
        sleep(1)
        tap("today")

        // Leaving the app writes the index. Then the app is opened again, to say when it is there.
        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 10)
        sleep(4)
        bringBack()
        XCTAssertTrue(el("searchProbe").waitForExistence(timeout: 30), "the app does not say what it asked of the search")
        waitForIndex(atMost: 5 * 60)

        let first = find(title)
        snap("search-event")
        guard let event = first else { return XCTFail(notFound(title)) }
        step("Open it", "باز کردن آن")
        choose(event)
        XCTAssertTrue(el("selectedDay").waitForExistence(timeout: 10))
        // The app is on the Gregorian calendar: the Persian date is the other one.
        XCTAssertTrue(el("otherDate").label.contains("30 Azar 1405"), el("otherDate").label)
        snap("search-opened")

        // An event being written stays open when a result is chosen.
        tap("newEvent")
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
        // Return puts the keyboard away. With it open the simulator's search came without its field, every
        // time in two runs (2026-12-25).
        el("eventTitle").typeText("Half written\n")
        guard let again = find(title) else { return XCTFail(notFound(title)) }
        choose(again)
        sleep(3)
        snap("search-editor-stays")
        XCTAssertEqual(el("eventTitle").value as? String, "Half written")
        tap("cancel")
        sleep(1)

        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'row-' AND label CONTAINS %@", title)).firstMatch
        row.tap()
        tap("deleteEvent")
        deleted = true
        sleep(1)
        guard let gone = find(title, shown: false) else { return XCTFail(notFound(title)) }
        // A look counts once the search shows what it has for these words. Just after typing it can
        // still show its first page, which never has the event: the check found it gone four times
        // within five seconds, and then it came with the results (ios.yml run 52725719787, 2026-12-30).
        // What it has is in its cells: a line with the word, from the web or from an app (on iOS 18
        // the cells AppViewResultCell, PunchOutToWebSuggestionCell and ResultCell; the app's own
        // result is a ResultCell on iOS 26 and 27 too). Only cells count. The field shows the typed
        // words in a text of its own, on the first page as well (iOS 18, the search's elements in
        // run 52742943537), so "any text with the word" was there at once and waited for nothing.
        // With no line at all the results have the heading of the apps to search in.
        let line = spotlight.cells.matching(NSPredicate(format: "label CONTAINS[c] %@", word)).firstMatch
        let heading = spotlight.descendants(matching: .any).matching(NSPredicate(format: "label == 'Search in Apps'")).firstMatch
        func answered(within seconds: TimeInterval) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            repeat {
                if line.exists || heading.exists { return true }
                usleep(500_000)
            } while Date() < end
            return false
        }
        for i in 1...5 {
            if !answered(within: 15) {
                // Then the look is by time alone: 20 seconds, and further down. That proves less, so
                // the run's page says it (GitHub shows a line of this form as a warning), and the log
                // has the search's elements, to see what its results are made of on this iOS.
                print("::warning title=The search's results were not seen::testSearch on \(UIDevice.current.name): no line with the word "
                    + "and no heading \"Search in Apps\" in 15 seconds (try \(i)). The deleted event was looked for by time alone.")
                print("Search: no results for the words were seen, try \(i)\n\(spotlight.debugDescription)")
            }
            snap("search-deleted")
            // The app's results can come after the web's, and below them.
            if !gone.waitForExistence(timeout: 5) { scroll(to: gone) }
            if !gone.exists || i == 5 { break }
            // It can be there for some seconds more, and results on screen are not renewed: asked for anew.
            print("Search: the deleted event is still there, try \(i); the field has \(spotlightField().value ?? "nothing")")
            sleep(10)
            typeAgain(title)
            sleep(3)
        }
        snap("search-deleted-further-down")
        XCTAssertFalse(gone.exists, "a deleted event is still found")
        XCTAssertTrue(holds(title), "the search was for \(spotlightField().value ?? "nothing")")

        bringBack()
        sleep(3) // the line is renewed every two seconds
        guard find("Yalda night") != nil else { return XCTFail(notFound("Yalda night")) }
        snap("search-occasion")
        XCUIDevice.shared.press(.home)
    }

    /// The app's actions in Apple's Shortcuts app; the first one says today's Persian date.
    func testShortcuts() throws {
        launch(.en) // iOS learns the actions from the installed app
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.launch()
        step("Apple's Shortcuts app", "برنامهٔ میان‌برهای اپل")
        func find(_ what: String, _ e: XCUIElement) throws -> XCUIElement {
            if e.waitForExistence(timeout: 8) { return e }
            snap("shortcuts-stopped")
            print("Shortcuts: no \(what)\n\(shortcuts.debugDescription)")
            throw XCTSkip("Shortcuts has no \(what) here")
        }
        let next = shortcuts.buttons["Continue"].firstMatch
        if next.waitForExistence(timeout: 5) { next.tap() }
        sleep(2)
        snap("shortcuts-1")
        // Under the shortcuts of Apple's own apps, on a small screen further down.
        let ours = shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Gahshomar'")).firstMatch
        for _ in 1...4 where !ours.waitForExistence(timeout: 3) { shortcuts.swipeUp() }
        // On iOS 27 this list has only one's own shortcuts; the apps' are looked for one level up.
        let back = shortcuts.buttons["BackButton"].firstMatch
        if !ours.exists, back.exists {
            back.tap()
            sleep(2)
            snap("shortcuts-1-library")
            for _ in 1...4 where !ours.waitForExistence(timeout: 3) { shortcuts.swipeUp() }
        }
        try find("Gahshomar", ours).tap()
        sleep(2)
        snap("shortcuts-2-actions")
        // "Days Until Event" is there once for each event, under the event's name.
        for name in ["Persian Date Today", "Convert to Persian", "Convert Persian Date", "Sara’s birthday"] {
            XCTAssertTrue(shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.exists, name)
        }
        step("Today's Persian date", "تاریخ شمسی امروز")
        try find("Persian Date Today", shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Persian Date Today'")).firstMatch).tap()
        // The answer stays on top of whatever comes next, and took the tap of testWidgets. It can take
        // more than four seconds to come (iOS 26).
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let buttons = [shortcuts, springboard].map { $0.buttons["Done"].firstMatch }
        var done: XCUIElement?
        for _ in 1...5 where done == nil { done = buttons.first { $0.waitForExistence(timeout: 2) } }
        snap("shortcuts-3-answer")
        if let done {
            done.tap()
        } else {
            // Whichever part of iOS draws it: the button's place in the pictures (iPhone SE, others).
            print("Shortcuts: no Done button found, tapping its place")
            let y = springboard.frame.height < 700 ? 0.135 : 0.19
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).tap()
        }
        sleep(1)
        snap("shortcuts-4-closed")
    }

    // MARK: dates before 1304

    /// A day before 1304 has the core's sentence under its two dates, that a document of the time may
    /// differ by a day; today has none.
    func testOldDateNote() { checkOldDateNote() }

    func testTabletOldDateNote() { checkOldDateNote() }

    func checkOldDateNote() {
        for lang in [AppLang.en, .fa] {
            // The coup of 3 Esfand 1299, Monday 21 February 1921.
            launch(lang, extra: ["-GahshomarSelect", "1921-02-21"])
            step("A day of 1299: the date may differ by a day from a document of the time",
                 "روزی از ۱۲۹۹: شاید تاریخ با نوشته‌ای از آن زمان یک روز فرق کند")
            let note = el("dateNote")
            XCTAssertTrue(note.waitForExistence(timeout: 5), "no note under a date of 1299")
            XCTAssertTrue(note.label.contains(lang == .fa ? "یک روز فرق کند" : "may differ by a day"), note.label)
            XCTAssertTrue(el("selectedDay").label.contains(lang == .fa ? "۱۲۹۹" : "1921"), el("selectedDay").label)
            XCTAssertGreaterThanOrEqual(note.frame.minY, el("otherDate").frame.maxY - 1, "the note is not under the two dates")
            snap("old-date-\(lang.rawValue)")
            tap("today")
            XCTAssertTrue(note.waitForNonExistence(timeout: 5), "today has the note of old dates")
        }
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
        openPinnedTab()
        // The month is on top here too and looks as on the Calendar tab: only the selected day is marked, not the pinned ones.
        XCTAssertTrue(el("monthButton").isHittable && el("grid").exists, "no month above the pinned dates")
        XCTAssertTrue(el("day-2026-12-21").isSelected)
        XCTAssertTrue(el("pin-2026-12-18").exists)
        XCTAssertFalse(el("day-2026-12-18").isSelected, "a pinned day is marked in the month")
        // Three dates under the whole month: the table is longer than its room on an iPhone 16. "Clear All"
        // was its last row and rested half under the tab bar (pinned-en-dark of ios.yml run 51920699566).
        // It is beside the title now, in sight before anything is scrolled.
        checkClearAllBesideTitle("pins")
        let row = el("pin-2026-12-21")
        scrollPins(to: row)
        // New pins go to the end, so this one counts from Nowruz, the row before it.
        XCTAssertTrue(row.label.contains("90 days"), row.label)
        // The table still rests with its end under the tab bar, as every list longer than its room.
        // Dragged to its end, its last line has to come above the bar, on every iOS this test runs on.
        step("To the end of the list: nothing stays under the tabs", "تا پایان فهرست: چیزی زیر زبانه‌ها نمی‌ماند")
        checkTabBarHidesNothing("pins-end", list: "pinnedList")
        XCTAssertTrue(row.exists, "the drag to the list's end removed the pinned dates")
        step("Tap the day to unpin it", "زدن روز برای برداشتن سنجاق")
        el("day-2026-12-21").tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 3), "a tap did not unpin the day")
        step("Tap a day to pin it", "زدن یک روز برای سنجاق کردن")
        el("day-2026-12-20").tap()
        XCTAssertTrue(el("day-2026-12-20").isSelected && !el("day-2026-12-21").isSelected)
        scrollPins(to: el("pin-2026-12-20"))
        XCTAssertTrue(el("pin-2026-12-20").exists, "the pinned day is not in the list")
        // Wherever the list has been scrolled to: "Clear All" is not in it.
        XCTAssertTrue(el("clearAll").isHittable, "Clear All is not in sight")
        tap("clearAll")
        XCTAssertTrue(app.staticTexts[t.tapToPin].waitForExistence(timeout: 3))
        openCalendarTab()
        XCTAssertEqual(el("selectedDay").label.contains("December 20, 2026"), true, el("selectedDay").label)
        XCTAssertEqual(el("pinButton").label, t.pin)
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
        step("Give the event a title", "نوشتن عنوان رویداد")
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
        step("Open the saved event", "باز کردن رویداد ذخیره‌شده")
        row.tap()
        tap("deleteEvent")
        XCTAssertFalse(row.waitForExistence(timeout: 1))
    }

    /// The iPhone's part of ios/scripts/watch-sync-test.sh, which runs it once per change (SYNC).
    func testWatchSync() throws {
        let change = ProcessInfo.processInfo.environment["SYNC"] ?? ""
        try XCTSkipIf(change.isEmpty, "runs with an Apple Watch simulator")
        if change == "add" {
            launch(.en, demo: false)
            tap("day-2026-12-19") // the watch shows the next two; Yalda night is on the 21st
            tap("newEvent")
        } else {
            // With what the last run saved.
            app = XCUIApplication()
            app.launchArguments = ["-GahshomarToday", "2026-12-18", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-GahshomarNoTour", "YES"]
            openApp(app)
            let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'row-' AND label CONTAINS 'Violin'")).firstMatch
            XCTAssertTrue(reveal(row), "the event is not on the iPhone")
            row.tap()
        }
        let title = el("eventTitle")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        if change == "delete" {
            tap("deleteEvent")
        } else {
            title.tap()
            title.typeText(change == "add" ? "Violin exam" : " moved")
            tap("save")
        }
        sleep(1)
        snap("sync-\(change)-phone")
        XCUIDevice.shared.press(.home) // leaving the app sends the events
        sleep(5)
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
        step("Leave an event out of the export", "کنار گذاشتن یک رویداد از خروجی")
        sara.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let updated = expectation(for: NSPredicate(format: "label BEGINSWITH '2 events, 40 dates'"), evaluatedWith: summary)
        wait(for: [updated], timeout: 10) // slow runners take ~2 s per query
        XCTAssertFalse(sara.isSelected)
        XCTAssertTrue(el("shareIcs").isEnabled)
    }

    static let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// Answers iOS's question about the calendars. The simulator's own language is English.
    func answerCalendars(_ yes: Bool) {
        let button = Self.springboard.alerts.buttons.matching(NSPredicate(format: yes ? "label == 'Allow Full Access'" : "label BEGINSWITH 'Don'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), Self.springboard.debugDescription)
        sleep(1)
        snap("calendar-permission-\(yes ? "yes" : "no")")
        step(yes ? "Allow the calendars" : "Say no to the calendars", yes ? "اجازه به تقویم‌ها" : "اجازه ندادن به تقویم‌ها")
        button.tap()
        // Once the question stayed after the tap (iOS 26, ios.yml run 52893144998, 2026-12-31).
        if !button.waitForNonExistence(timeout: 5) {
            print("NOTE: the first tap on iOS's question about the calendars did nothing")
            button.tap()
        }
    }

    /// After "Add to Calendar": waits for iOS's question. On a busy Mac it can come late: 15 seconds after
    /// the tap on an iPhone and more than 16 on another (ios.yml run 52809953857, 2026-12-30). The iPad's
    /// simulator did not show it once in 40 s, though the app had asked and iOS had started its page for
    /// it (2026-12-25): there the app is opened again and asks again, once.
    func waitForQuestion() {
        if Self.springboard.alerts.firstMatch.waitForExistence(timeout: 40) { return }
        guard UIDevice.current.userInterfaceIdiom == .pad else { return } // answerCalendars fails and shows what is there
        print("Calendars: iOS did not show its question, asking again")
        openApp(app) // closes the one that runs
        tap("export")
        XCTAssertTrue(el("toCalendar").waitForExistence(timeout: 5))
        tap("toCalendar")
    }

    /// From the export to the list of calendars, allowing them if iOS asks.
    func openCalendars() {
        tap("toCalendar")
        if !el("cancelCalendar").waitForExistence(timeout: 4) {
            waitForQuestion()
            answerCalendars(true)
        }
        XCTAssertTrue(el("cancelCalendar").waitForExistence(timeout: 10), app.debugDescription)
        sleep(1)
    }

    /// Puts the events into a calendar of the phone, the second time without doubles: the app counts
    /// its dates in the calendar itself. First the person says no to the calendars.
    func testAddToCalendar() throws {
        XCUIApplication().resetAuthorizationStatus(for: .calendar)
        let no = launch(.fa)
        tap("export")
        XCTAssertTrue(el("toCalendar").waitForExistence(timeout: 5))
        sleep(1)
        snap("export-to-calendar-fa")
        tap("toCalendar")
        waitForQuestion()
        answerCalendars(false)
        XCTAssertTrue(app.alerts[no.noAccess].waitForExistence(timeout: 10))
        snap("calendar-no-access")
        app.alerts.buttons[no.close].firstMatch.tap()
        app.resetAuthorizationStatus(for: .calendar)

        /// Adds all events to Gahshomar's own calendar, which then has their 60 dates.
        func addAll(_ t: Strings, _ tag: String, new: Bool = false) {
            tap("export")
            checkSide(app.switches[t.includeReminders].firstMatch, rightToLeft: t.app == AppLang.fa.strings.app)
            openCalendars()
            // The first in the list. A simulator used before has it already the first time.
            let own = app.buttons.matching(NSPredicate(format: "identifier == 'calendar-new' OR identifier == %@ OR identifier == %@",
                                                       "calendar-" + AppLang.fa.strings.app, "calendar-" + AppLang.en.strings.app)).firstMatch
            XCTAssertTrue(own.waitForExistence(timeout: 10), app.debugDescription)
            snap("calendar-choice-\(tag)")
            // Made in Persian, it is not offered as a new one in English.
            if !new { XCTAssertEqual(own.identifier, "calendar-" + AppLang.fa.strings.app) }
            let name = own.identifier == "calendar-new" ? t.app : String(own.identifier.dropFirst("calendar-".count))
            step("Choose the calendar", "برگزیدن تقویم")
            own.tap()
            let done = app.alerts[t.added]
            XCTAssertTrue(done.waitForExistence(timeout: 30), app.debugDescription)
            sleep(1)
            snap("calendar-added-\(tag)")
            let note = t.addedNote(t.app == AppLang.fa.strings.app ? "۶۰" : "60", name)
            XCTAssertTrue(done.staticTexts.matching(NSPredicate(format: "label == %@", note)).firstMatch.exists, app.debugDescription)
            done.buttons[t.close].firstMatch.tap()
            tap("close")
            sleep(1)
        }
        addAll(launch(.fa, dark: true), "first-fa-dark", new: true)
        // The app turned English: the same dates, in the same calendar.
        change("language", to: "English")
        lang = .en
        addAll(lang.strings, "english-dark")
        // Installed anew, and in Persian: it finds what it added, though "(34 years)" was English.
        addAll(launch(.fa), "again-fa-light")

        // In Apple's Calendar, on Sara's birthday: once.
        let calendar = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
        var day = DateComponents()
        (day.year, day.month, day.day, day.hour) = (2026, 12, 19, 12)
        let seconds = Calendar(identifier: .gregorian).date(from: day)!.timeIntervalSinceReferenceDate
        XCUIDevice.shared.system.open(URL(string: "calshow:\(Int(seconds))")!)
        step("Apple's Calendar has the event", "رویداد در تقویم اپل")
        // Calendar opened for the first time greets, then asks for the contacts (iOS 27) and the location.
        let next = calendar.buttons["Continue"].firstMatch
        if next.waitForExistence(timeout: 5) { next.tap() }
        // One lies over the other: each by its own name, the upper one first.
        let contacts = Self.springboard.alerts["kTCCServiceAddressBook-staged-alert"].buttons.firstMatch
        if contacts.waitForExistence(timeout: 5) { contacts.tap(); sleep(1) }
        let location = Self.springboard.alerts.matching(NSPredicate(format: "label CONTAINS 'location'"))
            .buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
        if location.waitForExistence(timeout: 5) { location.tap() }
        sleep(3)
        snap("calendar-apple")
        let sara = calendar.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'تولد سارا'"))
        XCTAssertTrue(sara.firstMatch.waitForExistence(timeout: 5), calendar.debugDescription)
        let places = Set(sara.allElementsBoundByIndex.map { Int($0.frame.midY / 12) })
        print("Sara's birthday in Calendar at \(places)")
        let english = calendar.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '34 years'"))
        XCTAssertFalse(english.firstMatch.exists, "the birthday is there twice, once from each language")
    }

    /// In a sheet the switch is at the end of its row: on the left in Persian, on the right in English,
    /// also after the language was changed in the running app (2026-12-25: English was laid out from right
    /// to left). A heading's frame is as wide as its section and would tell nothing.
    func checkSide(_ row: XCUIElement, rightToLeft: Bool) {
        for _ in 1...3 where !row.exists { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 3), app.debugDescription)
        let knob = row.switches.firstMatch
        XCTAssertTrue(knob.exists, app.debugDescription)
        XCTAssertLessThan(knob.frame.width, row.frame.width / 2)
        XCTAssertEqual(knob.frame.midX < row.frame.midX, rightToLeft, "the switch is at \(knob.frame) of \(row.frame)")
    }

    /// Picks an option in Settings and closes Settings again.
    func change(_ picker: String, to option: String) {
        tap("settings")
        tap(picker)
        let item = app.buttons[option].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), "no option \(option)")
        step("Choose \(option)", "انتخاب \(option)")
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
        step("Turn cultural occasions off or on", "روشن یا خاموش کردن مناسبت‌ها")
        toggle.switches.firstMatch.tap()
        sleep(1)
        tap("done")
        _ = el("done").waitForNonExistence(timeout: 3)
        sleep(1)
    }

    /// Every setting, changed on screen with its effect on the app checked, then changed back.
    /// Slow on purpose (a pause after each change) so the CI screen recording shows each one.
    func testSettings() {
        launch(.en)
        step("Show the Persian calendar", "نمایش تقویم شمسی")
        app.buttons["Persian"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(el("monthButton").label.contains("Azar"))

        // Week start: the grid's first column follows it.
        XCTAssertTrue(el("weekdays").label.hasPrefix("Mon"), el("weekdays").label)
        change("weekStart", to: "Saturday")
        step("The week now starts on Saturday", "هفته اکنون از شنبه آغاز می‌شود")
        XCTAssertTrue(el("weekdays").label.hasPrefix("Sat"), el("weekdays").label)
        snap("settings-effect-week-saturday")
        change("weekStart", to: "Monday")
        XCTAssertTrue(el("weekdays").label.hasPrefix("Mon"))

        // Afghan month names: Azar becomes Qaws in the month control and the day header.
        change("monthNames", to: "Hamal… (Afghan)")
        XCTAssertTrue(el("monthButton").label.contains("Qaws"), el("monthButton").label)
        XCTAssertTrue(el("selectedDay").label.contains("27 Qaws 1405"), el("selectedDay").label)
        step("Afghan month names: Azar is now Qaws", "نام‌های افغانی: آذر اکنون قوس است")
        snap("settings-effect-afghan-names")

        // Language: the whole app turns Persian (and right to left), Afghan names included.
        change("language", to: "فارسی")
        XCTAssertTrue(el("today").label.contains("امروز"), el("today").label)
        XCTAssertTrue(el("monthButton").label.contains("قوس"), el("monthButton").label)
        step("The whole app is now Persian, right to left", "همه برنامه اکنون فارسی و راست به چپ است")
        snap("settings-effect-persian")
        // The sheet's bar has turned too: its button is on the left.
        tap("settings")
        XCTAssertTrue(el("done").waitForExistence(timeout: 3))
        settle()
        snap("settings-turned-persian")
        checkSide(app.switches["occasions"].firstMatch, rightToLeft: true)
        tap("done")
        sleep(1)
        // So has the grid of months: the first one is on the right.
        tap("monthButton")
        XCTAssertTrue(el("month-3").waitForExistence(timeout: 3))
        settle()
        snap("month-picker-turned-persian")
        XCTAssertGreaterThan(el("month-1").frame.midX, el("month-3").frame.midX)
        tap("month-9") // Qaws, the month it was on
        settle()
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
        step("Yalda night is gone from the day's list", "شب یلدا از فهرست روز رفته است")
        snap("settings-effect-no-occasions")
        toggleOccasions()
        XCTAssertTrue(app.staticTexts["Yalda night"].waitForExistence(timeout: 3))

        // Show the tour again: its first step opens.
        tap("settings")
        tap("tourAgain")
        XCTAssertTrue(app.staticTexts[AppLang.en.strings.tour(.calendar).title].firstMatch.waitForExistence(timeout: 8))
        step("The tour starts again", "راهنما دوباره آغاز می‌شود")
        snap("settings-effect-tour")
        app.buttons[AppLang.en.strings.tourSkip].tap()
        XCTAssertTrue(app.buttons[AppLang.en.strings.tourNext].waitForNonExistence(timeout: 3))
        sleep(1)
    }

    // MARK: closing and reopening

    /// Kills the app and opens it again on the data it saved, as after an update or when iOS closes
    /// it. The device language stays English, so a language the app did not save would be lost too.
    func reopen(in lang: AppLang) {
        endClip()
        app.launchArguments = ["-GahshomarToday", "2026-12-18", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-GahshomarAppearance", "light"]
        self.lang = lang
        openApp(app) // closes the one that runs, then opens it
        XCTAssertTrue(el("today").waitForExistence(timeout: 15))
        step("The app was closed and opened again", "برنامه بسته و دوباره باز شد")
        if recording { sleep(1) }
    }

    /// The whole list row of a pinned date, with its ⊖ and ≡.
    func pinRow(_ date: String) -> CGRect {
        let row = el("pin-\(date)")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no pinned \(date)")
        let inside = app.cells.containing(NSPredicate(format: "identifier == %@", "pin-\(date)")).firstMatch
        return inside.exists ? inside.frame : row.frame
    }

    /// The visible part of the list of pinned dates.
    func pinList() -> CGRect {
        let list = app.tables.containing(NSPredicate(format: "identifier BEGINSWITH 'pin-'")).firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5), "no list of pinned dates")
        var seen = list.frame.intersection(app.windows.firstMatch.frame)
        // The iPhone's list runs on behind the tab bar.
        if pinnedTab.exists { seen.size.height = min(seen.maxY, app.tabBars.firstMatch.frame.minY) - seen.minY }
        return seen
    }

    /// With more pinned dates than fit, one is dragged to the list's edge, where the finger rests while
    /// the list scrolls past several rows: it lands there, and comes back up the same way.
    func testPinsInALongList() { checkPinsInALongList() }
    func testTabletPinsInALongList() { checkPinsInALongList() }

    func checkPinsInALongList() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .portrait }
        launch(.en, demo: false)
        let board = !pinnedTab.exists
        for day in 21...27 {
            tap("day-2026-12-\(day)")
            tap("pinButton")
        }
        if !board {
            openPinnedTab()
            checkClearAllBesideTitle("pins-long") // nine dates under the folded month
        }
        /// The pinned dates on screen, from the top.
        func shown() -> [String] {
            let list = pinList()
            return app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'pin-20'"))
                .allElementsBoundByIndex.map { ($0.identifier, $0.frame.midY) }
                .filter { list.minY < $0.1 && $0.1 < list.maxY }
                .sorted { $0.1 < $1.1 }.map { String($0.0.dropFirst(4)) }
        }
        let today = "2026-12-18"
        let list = pinList(), first = pinRow(today)
        print("Pinned dates: list \(list), at the start \(shown())")
        step("Drag the first date down while the list scrolls", "کشیدن نخستین تاریخ به پایین، همراه با پیمایش فهرست")
        point(first.maxX - 28, first.midY).press(forDuration: 0.8, thenDragTo: point(first.maxX - 28, list.maxY - 24),
                                                withVelocity: .slow, thenHoldForDuration: 4)
        sleep(1)
        snap("pins-long-down")
        let down = shown()
        print("Pinned dates: after the drag down \(down)")
        XCTAssertTrue((down.firstIndex(of: today) ?? 0) > 0, "the date did not land where the finger let go: \(down)")

        step("And up again", "و دوباره به بالا")
        if down.contains(today) {
            let low = pinRow(today)
            point(low.maxX - 28, low.midY).press(forDuration: 0.8, thenDragTo: point(low.maxX - 28, list.minY + 24),
                                                withVelocity: .slow, thenHoldForDuration: 4)
            sleep(1)
            snap("pins-long-up")
            let up = shown()
            print("Pinned dates: after the drag up \(up)")
            XCTAssertTrue((up.firstIndex(of: today) ?? 9) <= 1, "the date did not come back up: \(up)")
        }
        // Nine dates under the folded month: the end of a long list comes above the tab bar too.
        if !board {
            step("To the end of the list: nothing stays under the tabs", "تا پایان فهرست: چیزی زیر زبانه‌ها نمی‌ماند")
            checkTabBarHidesNothing("pins-long-end", list: "pinnedList")
        }
    }

    /// The first of two pinned dates dragged below the second, again and again: with ≡ at once, with ≡
    /// after the finger rested on it, and let go under the rows. Every one has to land
    /// (qa/decisions.yml pinned-dates-drag).
    func testPinDrags() { checkPinDrags() }
    func testTabletPinDrags() { checkPinDrags() }

    func checkPinDrags() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .portrait }
        launch(.en, demo: false)
        if pinnedTab.exists { openPinnedTab() } // today and Nowruz are pinned
        var order = ["2026-12-18", "2027-03-21"]
        var lost: [String] = []
        for (way, en, fa, rest) in [("at once", "Drag ≡ at once", "کشیدن ≡ بی‌درنگ", 0.05),
                                    ("after a rest", "Rest on ≡, then drag it", "نگه داشتن ≡ و سپس کشیدن", 0.8),
                                    ("under the rows", "Let go under the rows", "رها کردن زیر ردیف‌ها", 0.3)] {
            step(en, fa)
            for i in 1...3 {
                // A drag past the end scrolls a list that is longer than its place (iPhone SE).
                if pinRow(order[0]).minY < pinList().minY + 10 { app.tables.firstMatch.swipeDown(); sleep(1) }
                let first = pinRow(order[0]), second = pinRow(order[1])
                let y = way == "under the rows" ? min(second.maxY + 30, pinList().maxY - 10) : second.midY + second.height * 0.3
                point(first.maxX - 28, first.midY).press(forDuration: rest, thenDragTo: point(first.maxX - 28, y),
                                                         withVelocity: .slow, thenHoldForDuration: 0.5)
                sleep(1)
                let landed = pinRow(order[0]).midY > pinRow(order[1]).midY
                print("Pinned dates: \(way), drag \(i) \(landed ? "landed" : "jumped back")")
                if landed { order.reverse() } else { lost.append("\(way) \(i)"); snap("pin-jumped-back-\(way.replacingOccurrences(of: " ", with: "-"))-\(i)") }
            }
        }
        XCTAssertEqual(lost, [], "these drags jumped back")
    }

    func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /// Pinned dates (order, removals, an emptied table), events, every setting and the calendar
    /// are the same after the app was closed (qa/decisions.yml: pinned-dates-kept,
    /// events-and-settings-kept). The board of a big iPad shows the pinned dates all the time.
    func checkKeptAfterReopening() {
        launch(.en, demo: false)
        let board = !pinnedTab.exists
        func openPins() { if !board { openPinnedTab() } }
        func closePins() { if !board { openCalendarTab() } }
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'row-' AND label CONTAINS 'Violin exam'")).firstMatch

        // Every setting away from its English default (the language comes last).
        step("Show the Persian calendar", "نمایش تقویم شمسی")
        app.segmentedControls["calendarSwitch"].buttons["Persian"].tap()
        change("weekStart", to: "Saturday")
        change("monthNames", to: "Hamal… (Afghan)")
        toggleOccasions()

        // An event of one's own.
        tap("day-2026-12-21")
        tap("newEvent")
        XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 3))
        step("Give the event a title", "نوشتن عنوان رویداد")
        el("eventTitle").tap()
        el("eventTitle").typeText("Violin exam")
        tap("save")
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        sleep(1)

        // Pins: today and Nowruz are there; add a third, move today below Nowruz, then remove today.
        tap("pinButton")
        openPins()
        let first = pinRow("2026-12-18"), second = pinRow("2027-03-21")
        XCTAssertLessThan(first.midY, second.midY)
        step("Move the first pinned date down", "بردن تاریخ نخست به پایین")
        point(first.maxX - 28, first.midY).press(forDuration: 0.8, thenDragTo: point(second.maxX - 28, second.midY + second.height * 0.3),
                                                withVelocity: .slow, thenHoldForDuration: 0.5)
        sleep(1)
        XCTAssertGreaterThan(pinRow("2026-12-18").midY, pinRow("2027-03-21").midY, "the pinned date did not move")
        closePins()

        // The side column of the board, made wider. It is 320 points at first and goes from 300 points
        // to 40% of the window (TabletView.clampedWidth): narrower has 20 points of room, wider has 50
        // on a big iPad upright and less on a small one, where the column stops at its limit.
        var sideX: CGFloat = 0
        if board {
            sideX = el("selectedDay").frame.minX
            let window = app.windows.firstMatch.frame
            let widest = max(300, window.width * 0.4)
            let width = min(320, widest)
            let wider = min(width + 50, widest) - width
            step("Drag the divider: a wider side column", "کشیدن مرز: ستون کناری پهن‌تر")
            // The divider is 12 points wide, right before the column.
            point(window.width - width - 6, window.height / 2).press(forDuration: 0.2, thenDragTo: point(window.width - width - 56, window.height / 2),
                                                                     withVelocity: .slow, thenHoldForDuration: 0.3)
            sleep(1)
            XCTAssertEqual(el("selectedDay").frame.minX, sideX - wider, accuracy: 12, "the divider did not follow the finger")
            sideX = el("selectedDay").frame.minX
        }

        reopen(in: .en)
        XCTAssertTrue(el("weekdays").label.hasPrefix("Sat"), el("weekdays").label)
        XCTAssertTrue(el("monthButton").label.contains("Qaws"), el("monthButton").label)
        if board { XCTAssertEqual(el("selectedDay").frame.minX, sideX, accuracy: 2) }
        tap("day-2026-12-21")
        XCTAssertTrue(row.waitForExistence(timeout: 3), "the event is gone")
        XCTAssertFalse(app.staticTexts["Yalda night"].exists, "cultural occasions are on again")
        openPins()
        // The board's table may need scrolling for its third row; it is checked below, as the second.
        if !board {
            let added = el("pin-2026-12-21")
            for _ in 0..<3 where !added.waitForExistence(timeout: 2) { el("pinnedList").swipeUp(velocity: .slow) }
            XCTAssertTrue(added.exists, "the added date is gone")
            el("pinnedList").swipeDown()
            sleep(1)
        }
        XCTAssertGreaterThan(pinRow("2026-12-18").midY, pinRow("2027-03-21").midY, "the order is lost")
        snap("kept-after-reopening\(board ? "-ipad" : "")")
        let table = pinList()
        if pinRow("2026-12-18").maxY > table.maxY - 24 {
            point(table.midX, table.maxY - 30).press(forDuration: 0.05, thenDragTo: point(table.midX, table.minY + 20))
            sleep(1)
        }
        let moved = pinRow("2026-12-18")
        step("Remove a pinned date", "برداشتن یک تاریخ")
        point(moved.minX + 26, moved.midY).tap()
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        delete.tap()
        XCTAssertTrue(el("pin-2026-12-18").waitForNonExistence(timeout: 3))
        closePins()

        reopen(in: .en)
        openPins()
        XCTAssertLessThan(pinRow("2027-03-21").midY, pinRow("2026-12-21").midY)
        XCTAssertFalse(el("pin-2026-12-18").exists, "the removed date is back")
        tap("clearAll") // beside the title, on the phone too: nothing to scroll to
        XCTAssertTrue(el("pin-2027-03-21").waitForNonExistence(timeout: 3))
        closePins()
        tap("day-2026-12-21")
        step("Open the event", "باز کردن رویداد")
        row.tap()
        tap("deleteEvent")
        XCTAssertTrue(row.waitForNonExistence(timeout: 3))
        sleep(1)
        change("language", to: "فارسی")
        snap("language-turned-\(board ? "ipad" : "iphone")") // in the running app, before it is closed

        reopen(in: .fa)
        XCTAssertTrue(el("today").label.contains("امروز"), el("today").label)
        XCTAssertTrue(el("monthButton").label.contains("قوس"), el("monthButton").label)
        tap("day-2026-12-21")
        XCTAssertFalse(row.waitForExistence(timeout: 1), "the deleted event is back")
        XCTAssertFalse(app.staticTexts["شب یلدا"].exists, "cultural occasions are on again")
        openPins()
        XCTAssertTrue(app.staticTexts[board ? AppLang.fa.strings.noPins : AppLang.fa.strings.tapToPin].waitForExistence(timeout: 3), "the emptied table is not empty")
        closePins()
    }

    func testKeptAfterReopening() { checkKeptAfterReopening() }

    /// The same on the iPad's board, in portrait.
    func testTabletKeptAfterReopening() {
        XCUIDevice.shared.orientation = .portrait
        checkKeptAfterReopening()
    }

    // MARK: the tour

    /// The first launch opens the tour. Each step's card names one control and sits right at it, and
    /// Next goes through all of them: Persian in light mode, English in dark.
    func testTour() {
        checkTour(at: [
            .calendar: "calendarSwitch", .today: "today", .month: "monthButton", .grid: "grid",
            .day: "selectedDay", .other: "otherDate", .events: "dayList", .new: "newEvent",
            .export: "more", .pin: "pinButton", .pins: "pinnedList", .settings: "more",
        ])
    }

    /// The same on the iPad's board, Persian upright and English on its side.
    func testTabletTour() {
        checkTour(at: [
            .calendar: "calendarSwitch", .today: "today", .month: "monthButton", .grid: "grid",
            .day: "selectedDay", .other: "otherDate", .events: "", .new: "newEventSide",
            .export: "export", .pin: "pinButton", .pins: "pinnedTable", .settings: "settings",
        ], tablet: true)
    }

    /// The first run: only today is pinned, with a line about pinning another date, which goes with the second.
    private func checkOnlyTodayPinned(_ t: Strings) {
        let phone = pinnedTab.exists
        if phone { openPinnedTab() }
        let hint = app.staticTexts[t.onePin]
        XCTAssertTrue(el("pin-2026-12-18").waitForExistence(timeout: 3) && hint.waitForExistence(timeout: 3), "no line under the only pinned date")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'pin-20'")).count, 1)
        settle()
        snap("\(phone ? "" : "ipad-")first-run-pinned-\(lang.rawValue)")
        tap("day-2026-12-20")
        if !phone { tap("pinButton") }
        XCTAssertTrue(el("pin-2026-12-20").waitForExistence(timeout: 3) && hint.waitForNonExistence(timeout: 3), "the line stays under two dates")
        settle()
        snap("\(phone ? "" : "ipad-")first-run-two-pinned-\(lang.rawValue)")
    }

    /// `targets`: the id of each step's control; empty: the rows of the iPad's Coming up.
    private func checkTour(at targets: [TourStep: String], tablet: Bool = false) {
        // One misplaced card does not hide what the next steps look like.
        continueAfterFailure = true
        for lang in AppLang.allCases {
            if tablet { XCUIDevice.shared.orientation = lang == .fa ? .portrait : .landscapeLeft }
            let t = launch(lang, dark: lang == .en, demo: false, tour: true)
            for step in TourStep.allCases {
                let text = t.tour(step, inMenu: !tablet)
                self.step("Tour step \(step.rawValue + 1): \(text.title)",
                          "راهنما، گام \(Self.faDigits(step.rawValue + 1)): \(text.title)")
                // Wait for the card's text: a title such as "Today" is on the screen without it too.
                let body = app.staticTexts.matching(NSPredicate(format: "label == %@", text.body)).firstMatch
                guard body.waitForExistence(timeout: 8) else {
                    snap("FAILED-\(tablet ? "ipad-" : "")tour-\(lang.rawValue)-\(step.rawValue + 1)")
                    return XCTFail("\(lang) step \(step) did not show")
                }
                settle()
                let id = targets[step] ?? ""
                let target = id.isEmpty
                    ? app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'row-'")).firstMatch : el(id)
                XCTAssertTrue(target.exists, "no target for \(step)")
                let last = step == TourStep.allCases.last
                let next = app.buttons[last ? t.tourDone : t.tourNext].firstMatch
                XCTAssertTrue(next.exists)
                // The card's own title: the one right above its text.
                let bf = body.frame
                let title = app.staticTexts.matching(NSPredicate(format: "label == %@", text.title))
                    .allElementsBoundByIndex.map(\.frame).first { abs(bf.minY - $0.maxY) < 30 }
                XCTAssertNotNil(title, "\(lang) step \(step) title")
                var card = bf.union(title ?? bf).union(next.frame)
                let skip = app.buttons[t.tourSkip].firstMatch
                XCTAssertEqual(skip.exists, !last)
                if !last { card = card.union(skip.frame) }
                snap("\(tablet ? "ipad-" : "")tour-\(lang.rawValue)-\(step.rawValue + 1)-\(step)")
                // Right above, under or beside its control, not somewhere else, and not on it.
                // The month's own frame is its days'; what's coming is its rows' (occasions have no id).
                var control = target.frame
                let parts: NSPredicate? = step == .grid ? NSPredicate(format: "identifier BEGINSWITH 'day-'")
                    : id.isEmpty ? NSPredicate(format: "label ENDSWITH %@", t.occasion) : nil
                if let parts {
                    control = app.descendants(matching: .any).matching(parts)
                        .allElementsBoundByIndex.map(\.frame).reduce(control) { $0.union($1) }
                }
                // The pinned dates' title belongs to them: the outline once went through it (2026-12-30).
                if step == .pins { control = control.union(el("pinnedTitle").frame) }
                let screen = app.windows.firstMatch.frame
                XCTAssertTrue(screen.contains(card), "\(lang) step \(step): the card leaves the screen")
                let up = max(card.minY - control.maxY, control.minY - card.maxY)
                let aside = max(card.minX - control.maxX, control.minX - card.maxX)
                XCTAssertLessThan(max(up, aside), 60, "\(lang) step \(step): the card is \(up) pt above or under and \(aside) pt beside its control")
                XCTAssertGreaterThanOrEqual(max(up, aside), 0, "\(lang) step \(step): the card covers its control")
                next.tap()
            }
            XCTAssertTrue(app.buttons[t.tourDone].waitForNonExistence(timeout: 3), "the tour does not end")
            checkOnlyTodayPinned(t)
        }
        if tablet { XCUIDevice.shared.orientation = .portrait }
    }
}
