import GahshomarKit
import XCTest

/// The main window at every width from its minimum to a large display, around both pane
/// breakpoints, in Persian and English, light and dark. Fails when controls or texts overlap or reach
/// past the window's edge, or when a pinned date misses either calendar, and saves a screenshot of
/// each case for the visual review.
extension MacUITests {
    func testLayouts() {
        continueAfterFailure = true
        let sizes = ["800x600", "900x700", "1024x700", "1180x680", "1359x760", "1360x760", "1440x900", "1560x680", "1920x1050"]
        for size in sizes {
            for lang in AppLang.allCases {
                let dark = size.hasPrefix("1440") || size.hasPrefix("900")
                launch(lang, dark: dark, size: size)
                let tag = "\(size)-\(lang.rawValue)"
                click("day-2026-12-21")
                settle()
                checkLayout("layout-\(tag)")
                checkPinsShowBothDates(lang, tag)
                checkPanes(size, tag)
                app.terminate()
            }
        }
        // The longest date, 31 Ordibehesht 1405: in the window, in the widgets and on the Dock icon.
        for lang in AppLang.allCases {
            let date = lang == .fa ? "۳۱ اردیبهشت ۱۴۰۵" : "31 Ordibehesht 1405"
            launch(lang, pins: "2026-05-21,2026-12-28", today: "2026-05-21")
            checkLayout("layout-longest-\(lang.rawValue)")
            // Any element: in English the Persian date is the text of a button (otherDate).
            if !app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", date, date)).firstMatch.exists {
                report("\(date) is not whole")
            }
            app.terminate()
            launch(lang, widgets: true, size: "700x520", today: "2026-05-21")
            snap("layout-longest-\(lang.rawValue)-widgets", of: app.windows.firstMatch)
            app.terminate()
        }
    }

    /// Three panes from 1360 points: the pinned table beside the month, not under it.
    func checkPanes(_ size: String, _ tag: String) {
        let width = Double(size.split(separator: "x")[0]) ?? 0
        let grid = el("grid").frame, pins = el("pinnedTable").frame
        guard !grid.isEmpty, !pins.isEmpty else { return report("\(tag): no grid or pinned table") }
        let beside = pins.minY < grid.maxY - 20
        if width >= 1360 && !beside { report("\(tag): pinned table not in a pane of its own") }
        if width < 1360 && beside { report("\(tag): pinned table should be under the month") }
    }

    /// Every pinned date shows both calendars (today and Nowruz are pinned).
    func checkPinsShowBothDates(_ lang: AppLang, _ tag: String) {
        let want: [(String, [String])] = lang == .fa
            ? [("2026-12-18", ["۲۷ آذر ۱۴۰۵", "۱۸ دسامبر ۲۰۲۶"]), ("2027-03-21", ["۱ فروردین ۱۴۰۶", "۲۱ مارس ۲۰۲۷"])]
            : [("2026-12-18", ["27 Azar 1405", "December 18, 2026"]), ("2027-03-21", ["1 Farvardin 1406", "March 21, 2027"])]
        for (date, texts) in want {
            let row = el("pin-\(date)")
            guard row.exists else { report("\(tag): pinned \(date) not shown"); continue }
            let all = ([row.label] + row.descendants(matching: .staticText).allElementsBoundByIndex.map { $0.label + " " + ($0.value as? String ?? "") })
                .joined(separator: " ")
            for text in texts where !all.contains(text) {
                report("\(tag): pinned \(date) does not show \(text) (\(all))")
            }
        }
    }

    /// Saves a screenshot and fails for every pair of controls or texts that overlap, and every one
    /// that reaches past the window's edge. Elements inside a scrolling list are compared only with
    /// others in the same list.
    func checkLayout(_ name: String) {
        snap(name)
        guard let root = try? window.snapshot() else { return XCTFail("\(name): no snapshot") }
        let area = window.frame
        let kinds: Set<XCUIElement.ElementType> = [.button, .staticText, .textField, .radioButton, .popUpButton,
                                                   .menuButton, .checkBox, .image]
        let scrollers: Set<XCUIElement.ElementType> = [.table, .outline, .scrollView, .collectionView]

        struct Leaf { let label: String; let frame: CGRect; let scroller: Int }
        var leaves: [Leaf] = []
        var nextScroller = 0
        func has(_ e: XCUIElementSnapshot) -> Bool { kinds.contains(e.elementType) || e.children.contains { has($0) } }
        func walk(_ e: XCUIElementSnapshot, _ scroller: Int, _ clip: CGRect) {
            var s = scroller, c = clip
            if scrollers.contains(e.elementType) { nextScroller += 1; s = nextScroller; c = e.frame }
            let interesting = e.children.contains { has($0) }
            // The window's own buttons (close, minimise, zoom) and the title bar are the system's.
            let system = ["_XCUI:CloseWindow", "_XCUI:MinimizeWindow", "_XCUI:FullScreenWindow", "_XCUI:ZoomWindow"]
                .contains(e.identifier)
            if kinds.contains(e.elementType) && !interesting && !system {
                let f = e.frame
                // Rows scrolled out of a list's view are not on screen.
                if f.width > 1, f.height > 1, f.intersects(c.insetBy(dx: 0, dy: 1)) {
                    let text = e.label.isEmpty ? e.identifier : e.label
                    leaves.append(Leaf(label: "\(e.elementType.rawValue):\(text.prefix(40))", frame: f.intersection(c), scroller: s))
                }
            }
            for ch in e.children { walk(ch, s, c) }
        }
        walk(root, 0, area)

        var problems: [String] = []
        for l in leaves where l.frame.minX < area.minX - 1 || l.frame.maxX > area.maxX + 1 || l.frame.maxY > area.maxY + 1 {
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

    /// Fails, and adds the message to problems.txt next to the screenshots, so CI can print every problem.
    func report(_ message: String) {
        XCTFail(message)
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let url = URL(fileURLWithPath: dir).appendingPathComponent("problems.txt")
        let line = Data((message + "\n\n").utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line); try? h.close() }
        else { try? line.write(to: url) }
    }
}
