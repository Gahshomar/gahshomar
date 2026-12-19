import XCTest

/// The Apple Watch app driven like a person would: the three pages, the Digital Crown through the
/// months and years, the 12 months, Today and the calendar switch, in Persian and English. Slow on
/// purpose (pauses) so the CI screen recording shows every step.
final class WatchUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testWatch() {
        for lang in ["fa", "en"] {
            let fa = lang == "fa"
            app = XCUIApplication()
            app.launchArguments = [
                "-AppleLanguages", "(\(lang))", "-AppleLocale", fa ? "fa_IR" : "en_US",
                "-GahshomarReset", "YES", "-GahshomarDemo", "YES", "-GahshomarToday", "2026-12-18",
            ]
            app.launch()

            // Today: the Persian date and what is next.
            XCTAssertTrue(app.staticTexts[fa ? "۲۷ آذر ۱۴۰۵" : "27 Azar 1405"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.staticTexts[fa ? "تولد سارا" : "Sara’s birthday"].exists)
            sleep(2)

            // Coming up, one page down.
            app.swipeUp()
            XCTAssertTrue(app.staticTexts[fa ? "شب یلدا" : "Yalda night"].waitForExistence(timeout: 5))
            sleep(2)

            // The month, one more page down (past the end of the coming-up list).
            let title = el("monthButton")
            for _ in 0..<8 where !title.waitForExistence(timeout: 1) { app.swipeUp() }
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            let start = title.label
            sleep(1)

            // The crown steps through the months.
            XCUIDevice.shared.rotateDigitalCrown(delta: 1.0)
            sleep(2)
            XCTAssertNotEqual(title.label, start, "the crown did not change the month")
            XCUIDevice.shared.rotateDigitalCrown(delta: 1.0)
            sleep(2)

            // Today goes back.
            el("today").tap()
            sleep(2)
            XCTAssertEqual(title.label, start)

            // The title opens the 12 months; pick Farvardin / January.
            title.tap()
            XCTAssertTrue(el("month-1").waitForExistence(timeout: 5))
            sleep(2)
            el("month-1").tap()
            sleep(2)
            XCTAssertTrue(title.label.contains(fa ? "فروردین" : "January") || title.label.contains("Farvardin"), title.label)

            // The calendar switch: the other calendar's month.
            el("calendarToggle").tap()
            sleep(2)
            XCTAssertNotEqual(title.label, start)
            el("today").tap()
            sleep(2)
        }
    }
}
