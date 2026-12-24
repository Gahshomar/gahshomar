import XCTest

/// The Apple Watch app driven like a person would: the three pages, the Digital Crown through the
/// months and years, the 12 months, Today and the calendar switch, in Persian and English. Slow on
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

    func swipeToMonth() {
        let title = el("monthButton")
        for _ in 0..<8 where !title.waitForExistence(timeout: 1) { app.swipeUp() }
        XCTAssertTrue(title.waitForExistence(timeout: 5))
    }

    func testWatch() {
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

            // The month, one more page down (past the end of the coming-up list).
            step("Swipe up to the month", "رفتن به ماه")
            let title = el("monthButton")
            swipeToMonth()
            let start = title.label
            sleep(1)

            // The crown steps through the months.
            step("Turn the Digital Crown: next months", "چرخاندن تاج دیجیتال: ماه‌های بعد")
            XCUIDevice.shared.rotateDigitalCrown(delta: 1.0)
            sleep(2)
            XCTAssertNotEqual(title.label, start, "the crown did not change the month")
            XCUIDevice.shared.rotateDigitalCrown(delta: 1.0)
            sleep(2)

            // Today goes back.
            step("Back to today", "بازگشت به امروز")
            el("today").tap()
            sleep(2)
            XCTAssertEqual(title.label, start)

            // The title opens the 12 months; pick Farvardin / January.
            step("Tap the title: the 12 months", "زدن عنوان: دوازده ماه")
            title.tap()
            XCTAssertTrue(el("month-1").waitForExistence(timeout: 5))
            sleep(2)
            step("Pick the first month", "برگزیدن ماه نخست")
            el("month-1").tap()
            sleep(2)
            XCTAssertTrue(title.label.contains(fa ? "فروردین" : "January") || title.label.contains("Farvardin"), title.label)

            // The calendar switch: the other calendar's month.
            step("Switch to the other calendar", "رفتن به تقویم دیگر")
            el("calendarToggle").tap()
            sleep(2)
            XCTAssertNotEqual(title.label, start)
            step("Back to today", "بازگشت به امروز")
            el("today").tap()
            sleep(2)

            // Closed and opened again: the events and the calendar chosen on the watch are kept.
            let chosen = title.label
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
            step("Swipe up to the month", "رفتن به ماه")
            swipeToMonth()
            XCTAssertEqual(title.label, chosen, "the calendar chosen on the watch is lost")
            // The month's last week (Azar 1405 has six) stays clear of the buttons, the smallest watch included.
            let last = app.staticTexts.matching(NSPredicate(format: "label == %@", fa ? "۳۰" : "30")).allElementsBoundByIndex.map(\.frame.maxY).max()
            XCTAssertLessThanOrEqual(last ?? .infinity, el("today").frame.minY + 1, "the buttons cover the last week")
            step("The calendar chosen on the watch is kept", "تقویم برگزیده روی ساعت مانده است")
            sleep(2)
        }
        endClip()
    }
}
