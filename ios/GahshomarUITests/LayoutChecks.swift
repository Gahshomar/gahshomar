import GahshomarKit
import XCTest

/// Layout at every width the app can get: iPhone sizes, iPad portrait and landscape, and the
/// Split View and Slide Over widths (the app laid out in a strip of that width with the size
/// class iPadOS would give it), in Persian and English, at the default and larger text sizes.
/// Fails when controls or texts overlap each other or reach past the window's edge, and saves a
/// screenshot of each case for the visual review.
extension GahshomarUITests {
    func testLayouts() {
        continueAfterFailure = true
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let big = "UICTContentSizeCategoryXXXL", huge = "UICTContentSizeCategoryAccessibilityL"
        var cases: [(name: String, landscape: Bool, width: Double?, text: String?, sheets: Bool)] = []
        if pad {
            cases.append(("pad-portrait", false, nil, nil, true))
            cases.append(("pad-landscape", true, nil, nil, false))
            for w in [320.0, 375, 507, 590, 678, 744, 820] { cases.append(("split-\(Int(w))", false, w, nil, w == 375 || w == 678)) }
            cases.append(("split-981", true, 981, nil, false))
            cases.append(("pad-portrait-xxxl", false, nil, big, false))
            cases.append(("split-678-xxxl", false, 678, big, false))
            cases.append(("pad-portrait-ax", false, nil, huge, false))
        } else {
            cases.append(("phone", false, nil, nil, true))
            cases.append(("phone-xxxl", false, nil, big, true))
            cases.append(("phone-ax", false, nil, huge, false))
        }
        for c in cases {
            for lang in AppLang.allCases {
                XCUIDevice.shared.orientation = c.landscape ? .landscapeLeft : .portrait
                launch(lang, width: c.width, textSize: c.text)
                let tag = "\(c.name)-\(lang.rawValue)"
                settle()
                checkLayout("layout-\(tag)", width: c.width)
                if pinnedTab.exists {
                    openPinnedTab()
                    settle()
                    checkLayout("layout-\(tag)-pinned", width: c.width)
                    checkPinsShowBothDates(lang, tag)
                    openCalendarTab()
                } else {
                    checkPinsShowBothDates(lang, tag) // the tablet's pinned table
                    // Its columns are too narrow for "December" here: both dates in one, not a split word.
                    let one = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Gregorian / Persian'"))
                    if tag == "pad-portrait-xxxl-en", !one.firstMatch.exists {
                        report("\(tag): the pinned dates are still in two columns")
                    }
                }
                guard c.sheets else { continue }
                tap("newEvent")
                // Right after a rotation the first tap can land before the toolbar is ready.
                if !el("eventTitle").waitForExistence(timeout: 3) && el("newEvent").isHittable { tap("newEvent") }
                XCTAssertTrue(el("eventTitle").waitForExistence(timeout: 5), "\(tag): New event did not open the editor")
                settle()
                checkLayout("layout-\(tag)-editor", width: nil)
                tap("cancel")
                _ = el("eventTitle").waitForNonExistence(timeout: 3)
                sleep(1)
                tap("export")
                XCTAssertTrue(el("exportSummary").waitForExistence(timeout: 5) || el("toCalendar").exists, "\(tag): no export")
                settle()
                checkLayout("layout-\(tag)-export", width: nil)
                openCalendars()
                settle()
                checkLayout("layout-\(tag)-calendars", width: nil)
                tap("cancelCalendar")
                _ = el("cancelCalendar").waitForNonExistence(timeout: 3)
                sleep(1)
                tap("close")
                _ = el("toCalendar").waitForNonExistence(timeout: 3)
                sleep(1)
                tap("settings")
                _ = el("language").waitForExistence(timeout: 3)
                settle()
                checkLayout("layout-\(tag)-settings", width: nil)
            }
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// Every pinned date shows both calendars, whatever the width (today and Nowruz are pinned).
    func checkPinsShowBothDates(_ lang: AppLang, _ tag: String) {
        let want: [(String, [String])] = lang == .fa
            ? [("2026-12-18", ["۲۷ آذر ۱۴۰۵", "۱۸ دسامبر ۲۰۲۶"]), ("2027-03-21", ["۱ فروردین ۱۴۰۶", "۲۱ مارس ۲۰۲۷"])]
            : [("2026-12-18", ["27 Azar 1405", "December 18, 2026"]), ("2027-03-21", ["1 Farvardin 1406", "March 21, 2027"])]
        for (date, texts) in want {
            var row = el("pin-\(date)")
            if !row.exists, el("pin-2026-12-18").exists { // at the largest text sizes the list scrolls
                el("pin-2026-12-18").swipeUp()
                row = el("pin-\(date)")
            }
            guard row.exists else { report("\(tag): pinned \(date) not shown"); continue }
            for text in texts where !row.label.contains(text) {
                report("\(tag): pinned \(date) does not show \(text) (\(row.label))")
            }
        }
    }

    /// Saves a screenshot and fails for every pair of controls or texts that overlap, and every one
    /// that reaches past the edge of the app's area. Elements inside a scrolling list are compared
    /// only with others in the same list (rows slide under the toolbars on purpose).
    func checkLayout(_ name: String, width: Double?) {
        snap(name)
        guard let root = try? app.snapshot() else { return XCTFail("\(name): no snapshot") }
        let window = app.windows.firstMatch.frame
        let area = width.map { CGRect(x: window.minX, y: window.minY, width: $0, height: window.height) } ?? window
        let kinds: Set<XCUIElement.ElementType> = [.button, .staticText, .textField, .switch, .slider, .image]
        let scrollers: Set<XCUIElement.ElementType> = [.table, .collectionView, .scrollView]

        struct Leaf { let label: String; let frame: CGRect; let scroller: Int }
        var leaves: [Leaf] = []
        var nextScroller = 0
        func has(_ e: XCUIElementSnapshot) -> Bool { kinds.contains(e.elementType) || e.children.contains { has($0) } }
        func walk(_ e: XCUIElementSnapshot, _ scroller: Int) {
            var s = scroller
            if scrollers.contains(e.elementType) { nextScroller += 1; s = nextScroller }
            let interesting = e.children.contains { has($0) }
            if kinds.contains(e.elementType) && !interesting {
                let f = e.frame
                // A full-screen image is the system's backdrop behind a sheet, not content.
                let backdrop = e.elementType == .image && f.width >= window.width * 0.9 && f.height >= window.height * 0.6
                // Undo, Redo and Paste are the system's keyboard shortcut bar on iPad.
                let shortcutBar = ["undo", "Redo", "Paste"].contains(e.label) && f.minY >= window.maxY - 120
                // The keyboard's own shade, wider than the screen on purpose.
                let keyboardShade = e.elementType == .image && (e.identifier + e.label).contains("AdditionalDimmingOverlay")
                if f.width > 1, f.height > 1, !backdrop, !shortcutBar, !keyboardShade, f.intersects(area.insetBy(dx: 0, dy: 1)) {
                    let text = e.label.isEmpty ? e.identifier : e.label
                    leaves.append(Leaf(label: "\(e.elementType.rawValue):\(text.prefix(40))", frame: f, scroller: s))
                }
            }
            for c in e.children { walk(c, s) }
        }
        walk(root, 0)

        var problems: [String] = []
        for l in leaves where l.frame.minX < area.minX - 1 || l.frame.maxX > area.maxX + 1 {
            problems.append("past the edge: \(l.label) \(l.frame)")
        }
        for i in leaves.indices {
            for j in leaves.indices where j > i && leaves[i].scroller == leaves[j].scroller {
                let a = leaves[i].frame, b = leaves[j].frame
                let o = a.intersection(b)
                guard !o.isNull, o.width > 2, o.height > 2 else { continue }
                if a.contains(b) || b.contains(a) { continue } // a label inside its own control
                problems.append("overlap: \(leaves[i].label) \(a) / \(leaves[j].label) \(b)")
            }
        }
        if !problems.isEmpty {
            report("\(name): \(problems.count) layout problems\n" + problems.prefix(12).joined(separator: "\n"))
        }
    }

    /// Fails, and adds the message to problems.txt next to the screenshots, so CI can print every
    /// problem (with two simulators side by side, xcodebuild's log only names the failing test).
    func report(_ message: String) {
        XCTFail(message)
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("problems.txt")
        let line = Data(("[\(UIDevice.current.name)] " + message + "\n\n").utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line); try? h.close() }
        else { try? line.write(to: url) }
    }
}
