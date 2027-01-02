import GahshomarKit
import XCTest

/// The Apple Watch app driven like a person would: the three pages, the converter's wheels turned with
/// the Digital Crown and a finger, and swapping the calendars, in Persian and English. Slow on
/// purpose (pauses) so the CI screen recording shows every step.
final class WatchUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    var fa = false

    /// Names the next action for the recording's caption band (see GahshomarUITests.step).
    func step(_ en: String, _ faText: String) { write(["text": fa ? faText : en]) }

    /// Ends the current video clip, before a relaunch or when the test ends.
    func endClip() { write(["end": true]) }

    private func write(_ fields: [String: Any]) {
        guard let file = ProcessInfo.processInfo.environment["STEPS_FILE"], !file.isEmpty else { return }
        var line: [String: Any] = ["wall": Date().timeIntervalSince1970, "test": "testWatch", "lang": fa ? "fa" : "en"]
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

    /// A picture next to the app's other watch pictures, named by the screen's width. `known` is that width when
    /// the app is not in front and cannot be asked.
    func snap(_ name: String, width known: Int? = nil) {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let width = known ?? Int(app.windows.firstMatch.frame.width)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "\(dir)/watch-\(width)-\(name)-\(fa ? "fa" : "en").png"))
    }

    /// The third page.
    func swipeToConverter() {
        let result = el("converted")
        for _ in 0..<8 where !result.waitForExistence(timeout: 1) { app.swipeUp() }
        XCTAssertTrue(result.waitForExistence(timeout: 5))
    }

    /// The whole converter is on the screen, one part under the other.
    func checkConverterFits() {
        let screen = app.windows.firstMatch.frame, swap = el("swapCalendars").frame, result = el("converted").frame
        for id in ["swapCalendars", "wheelDay", "wheelMonth", "wheelYear", "convertedWeekday", "converted"] {
            let f = el(id).frame
            XCTAssertTrue(f.minX >= -1 && f.maxX <= screen.maxX + 1 && f.maxY <= screen.maxY + 1, "\(id) leaves the screen: \(f)")
        }
        let wheel = el("wheelMonth").frame
        XCTAssertGreaterThanOrEqual(wheel.minY, swap.maxY - 1, "the wheels cover the swap button")
        XCTAssertLessThanOrEqual(wheel.maxY, el("convertedWeekday").frame.minY + 1, "the wheels cover the result")
        XCTAssertGreaterThan(wheel.height, 60, "the wheels are too low to show the next and previous values")
        XCTAssertGreaterThan(result.height, 10)
    }

    /// The watch's part of ios/scripts/watch-sync-test.sh: opened after a change on the iPhone (SYNC),
    /// the app shows it.
    func testSync() throws {
        let change = ProcessInfo.processInfo.environment["SYNC"] ?? ""
        try XCTSkipIf(change.isEmpty, "runs with an iPhone simulator")
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-GahshomarToday", "2026-12-18"]
        app.launch()
        XCTAssertTrue(app.staticTexts["27 Azar 1405"].waitForExistence(timeout: 15))
        let old = app.staticTexts["Violin exam"], new = app.staticTexts["Violin exam moved"]
        defer { snap("sync-\(change)") }
        // A minute: it comes within a second or two of opening when it comes (ios.yml 52809953857), but
        // in run 52854191661 it was not there after 20 s, and a wait that short cannot tell late from never.
        switch change {
        case "add": XCTAssertTrue(old.waitForExistence(timeout: 60), "the new event did not arrive")
        case "change": XCTAssertTrue(new.waitForExistence(timeout: 60), "the changed event did not arrive")
        default:
            XCTAssertTrue(new.waitForNonExistence(timeout: 60), "the deleted event is still there")
        }
    }

    /// Without the tests' fixed day the app is on the clock's day, as for a person. Every other test here but
    /// testMidnight fixes the day, and none of them could see that the app showed tomorrow (issue #379).
    /// Runs after testWatch, whose last clip has ended.
    func testWatchOnTheClock() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SYNC"] != nil, "testSync runs then")
        // No midnight may pass between reading the clock here and looking at the app.
        let midnight = DayTimeline.days(ahead: 1)[1].date
        if midnight.timeIntervalSinceNow < 180 { while Date() < midnight.addingTimeInterval(5) { sleep(1) } }
        let days = DayTimeline.days(ahead: 1), fmt = Fmt(lang: .en, names: .iranian)
        fa = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-GahshomarReset", "YES", "-GahshomarDemo", "YES"]
        app.launch()
        let today = app.staticTexts[fmt.long(days[0].iso, .persian)].firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 30), "the app is not on the clock's day, \(days[0].iso)")
        XCTAssertTrue(app.staticTexts[fmt.weekday(days[0].iso)].firstMatch.exists, "not the weekday of \(days[0].iso)")
        XCTAssertFalse(app.staticTexts[fmt.long(days[1].iso, .persian)].firstMatch.exists, "the app shows tomorrow")
        swipeToConverter()
        XCTAssertEqual(el("converted").label, fmt.long(days[0].iso, .gregorian), "the converter is not on the clock's day")
    }

    func testWatch() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SYNC"] != nil, "testSync runs then")
        for lang in ["fa", "en"] {
            endClip()
            fa = lang == "fa"
            app = XCUIApplication()
            app.launchArguments = [
                "-AppleLanguages", "(\(lang))", "-AppleLocale", fa ? "fa_IR" : "en_US",
                "-GahshomarReset", "YES", "-GahshomarDemo", "YES", "-GahshomarToday", "2026-12-18",
            ]
            app.launch()

            // Today: the Persian date and what is next.
            XCTAssertTrue(app.staticTexts[fa ? "۲۷ آذر ۱۴۰۵" : "27 Azar 1405"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.staticTexts[fa ? "تولد سارا" : "Sara’s birthday"].exists)
            // Named once the app is on screen, so the clip opens on it (not on the watch face).
            step("Today, and what is next", "امروز و رویداد بعدی")
            sleep(3)

            // Coming up, one page down.
            step("Swipe up to Coming up", "رفتن به پیش رو")
            app.swipeUp()
            XCTAssertTrue(app.staticTexts[fa ? "شب یلدا" : "Yalda night"].waitForExistence(timeout: 5))
            sleep(2)

            // The converter, one more page down (past the end of the coming-up list). It opens on today.
            step("Swipe up to the converter", "رفتن به تبدیل تاریخ")
            swipeToConverter()
            let result = el("converted")
            let gregorian = fa ? "۱۸ دسامبر ۲۰۲۶" : "December 18, 2026", persian = fa ? "۲۷ آذر ۱۴۰۵" : "27 Azar 1405"
            XCTAssertEqual(result.label, gregorian)
            XCTAssertTrue(el("convertedWeekday").label.contains(fa ? "جمعه" : "Friday"), el("convertedWeekday").label)
            // The same line names the result's calendar, as nothing else on the watch does
            // (qa/decisions.yml two-dates-unnamed, its exception).
            XCTAssertTrue(el("convertedWeekday").label.contains(fa ? "میلادی" : "Gregorian"), el("convertedWeekday").label)
            checkConverterFits()
            snap("convert")
            sleep(1)

            // The button swaps the calendars and keeps the day.
            step("Swap the calendars: the same day", "جابه‌جایی دو تقویم: همان روز")
            el("swapCalendars").tap()
            sleep(2)
            XCTAssertEqual(result.label, persian, "swapping changed the day")
            XCTAssertTrue(el("convertedWeekday").label.contains(fa ? "شمسی" : "Persian"), el("convertedWeekday").label)
            checkConverterFits()
            snap("convert-swapped")
            step("Swap back", "بازگشت به تقویم نخست")
            el("swapCalendars").tap()
            sleep(1)
            XCTAssertEqual(result.label, gregorian, "swapping back changed the day")

            // Each wheel changes the result: with the crown, and with a finger.
            for (id, en, faText) in [("wheelDay", "Tap the day, turn the Digital Crown", "زدن روز و چرخاندن تاج دیجیتال"),
                                     ("wheelMonth", "The month", "ماه"), ("wheelYear", "The year", "سال")] {
                step(en, faText)
                let before = result.label
                el(id).tap()
                XCUIDevice.shared.rotateDigitalCrown(delta: 0.3)
                sleep(2)
                XCTAssertNotEqual(result.label, before, "the crown did not turn \(id)")
            }
            step("Slide a finger on the day", "کشیدن انگشت روی روز")
            let before = result.label
            let day = el("wheelDay")
            // Down, to an earlier day: the crown has left it on the last day of a month.
            day.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
                .press(forDuration: 0.1, thenDragTo: day.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)))
            sleep(2)
            XCTAssertNotEqual(result.label, before, "a finger did not turn the day")
            snap("convert-turned")

            // The calendar on the wheels is kept; the day is not, so it opens on today.
            step("Swap the calendars", "جابه‌جایی دو تقویم")
            el("swapCalendars").tap()
            sleep(2)

            // Closed and opened again: the events and the calendar on the wheels are kept.
            endClip()
            app.terminate()
            app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", fa ? "fa_IR" : "en_US", "-GahshomarToday", "2026-12-18"]
            app.launch()
            XCTAssertTrue(app.staticTexts[fa ? "تولد سارا" : "Sara’s birthday"].waitForExistence(timeout: 15), "the events are gone")
            step("Closed and opened again: the events are kept", "بسته و دوباره باز شد: رویدادها مانده‌اند")
            sleep(2)
            step("Swipe up to Coming up", "رفتن به پیش رو")
            app.swipeUp()
            XCTAssertTrue(app.staticTexts[fa ? "شب یلدا" : "Yalda night"].waitForExistence(timeout: 5))
            sleep(2)
            step("The converter: today again, the calendar kept", "تبدیل تاریخ: دوباره امروز، با همان تقویم")
            swipeToConverter()
            XCTAssertEqual(result.label, persian, "the converter does not open on today, or the calendar chosen on the watch is lost")
            sleep(2)
        }
        endClip()
    }
}
