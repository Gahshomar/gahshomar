import GahshomarKit
import XCTest

/// Layout at every width the app can get: iPhone sizes, iPad portrait and landscape, and the
/// Split View and Slide Over widths (the app laid out in a strip of that width with the size
/// class iPadOS would give it), in Persian and English, at the default and larger text sizes.
/// Fails when controls or texts overlap each other, reach past the window's edge or stay under the
/// tab bar, and saves a screenshot of each case for the visual review.
extension GahshomarUITests {
    func testLayouts() {
        continueAfterFailure = true
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let big = "UICTContentSizeCategoryXXXL", huge = "UICTContentSizeCategoryAccessibilityL"
        var cases: [(name: String, landscape: Bool, width: Double?, text: String?, sheets: Bool)] = []
        if pad {
            cases.append(("pad-portrait", false, nil, nil, true))
            cases.append(("pad-landscape", true, nil, nil, false))
            for w in [320.0, 375, 507, 590, 669, 720, 820] { cases.append(("split-\(Int(w))", false, w, nil, w == 375 || w == 669)) }
            cases.append(("split-981", true, 981, nil, false))
            cases.append(("pad-portrait-xxxl", false, nil, big, false))
            cases.append(("split-669-xxxl", false, 669, big, false))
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
                    checkTabBarHidesNothing("layout-\(tag)-end", list: "dayList")
                    openPinnedTab()
                    settle()
                    checkLayout("layout-\(tag)-pinned", width: c.width)
                    checkClearAllBesideTitle("layout-\(tag)-pinned") // at rest, before the list is moved
                    checkPinsShowBothDates(lang, tag)
                    checkTabBarHidesNothing("layout-\(tag)-pinned-end", list: "pinnedList")
                    // The drags are on the rows: the list's end would look fine with no dates left.
                    if !el("pin-2026-12-18").exists, !el("pin-2027-03-21").exists {
                        report("\(tag): the drag to the list's end removed the pinned dates")
                    }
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
        checkLongestDate()
    }

    /// 31 Ordibehesht 1405, the longest date, in every place that shows it: whole, in the texts and in the pictures.
    func checkLongestDate() {
        for lang in AppLang.allCases {
            let date = lang == .fa ? "۳۱ اردیبهشت ۱۴۰۵" : "31 Ordibehesht 1405", tag = "longest-\(lang.rawValue)"
            launch(lang, pins: "2026-05-21,2026-12-28", today: "2026-05-21")
            settle()
            checkLayout("layout-\(tag)", width: nil)
            if pinnedTab.exists {
                openPinnedTab()
                settle()
                checkLayout("layout-\(tag)-pinned", width: nil)
            }
            if !el("pin-2026-05-21").label.contains(date) { report("\(tag): \(date) is not whole in the pinned dates") }
            launch(lang, widgets: true, today: "2026-05-21")
            settle()
            snap("layout-\(tag)-widgets")
            el("widgetGallery").swipeUp()
            settle()
            snap("layout-\(tag)-widgets-lower")
        }
    }

    /// Every pinned date shows both calendars, whatever the width (today and Nowruz are pinned).
    func checkPinsShowBothDates(_ lang: AppLang, _ tag: String) {
        let want: [(String, [String])] = lang == .fa
            ? [("2026-12-18", ["۲۷ آذر ۱۴۰۵", "۱۸ دسامبر ۲۰۲۶"]), ("2027-03-21", ["۱ فروردین ۱۴۰۶", "۲۱ مارس ۲۰۲۷"])]
            : [("2026-12-18", ["27 Azar 1405", "December 18, 2026"]), ("2027-03-21", ["1 Farvardin 1406", "March 21, 2027"])]
        for (date, texts) in want {
            var row = el("pin-\(date)")
            if !row.exists, el("pin-2026-12-18").exists { // at the largest text sizes the list scrolls
                scrollPinsUp()
                row = el("pin-\(date)")
            }
            guard row.exists else { report("\(tag): pinned \(date) not shown"); continue }
            for text in texts where !row.label.contains(text) {
                report("\(tag): pinned \(date) does not show \(text) (\(row.label))")
            }
        }
    }

    /// Brings the next pinned dates up. On the phone the finger goes down in the part of the list that
    /// is above the tab bar, as in `checkTabBarHidesNothing`: with the largest text on an iPhone SE the
    /// middle of the first row is behind the bar, where a swipe on the row is a touch on the bar and
    /// moves nothing (the title line over the rows took about 40 points from them, 2026-12-30).
    func scrollPinsUp() {
        let tabs = app.tabBars.firstMatch, list = el("pinnedList")
        guard tabs.exists, list.exists else { return el("pin-2026-12-18").swipeUp() } // the tablet's table: no bar over it
        let bar = tabs.frame, window = app.windows.firstMatch.frame, place = list.frame
        let top = max(place.minY, window.minY)
        guard bar.minY > window.midY, bar.minY - top > 60 else { return el("pin-2026-12-18").swipeUp() }
        point(place.midX, bar.minY - 30).press(forDuration: 0.05, thenDragTo: point(place.midX, max(top + 10, bar.minY - 330)),
                                               withVelocity: .fast, thenHoldForDuration: 0)
        usleep(700_000)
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

    /// The tab bar may hide nothing for good. A phone's lists run on behind it (on iOS 26 it floats
    /// over them), so a list that is longer than its room rests with a row under the bar, and is
    /// scrolled to see the rest. Fails when something that does not scroll lies under the bar, and
    /// when the list, scrolled to its end, still has its last text or control under it: on the Pinned
    /// tab that is the line under the rows ("Clear All" was the last row there until 2026-12-30; it
    /// is over the rows now, see `checkClearAllBesideTitle`). Saves a screenshot of the list's end.
    ///
    /// Called only where the phone's tabs are on screen. Where it cannot look (no bar, no list, a
    /// list that cannot be read) it fails and says so: a check that passes without having looked
    /// would go on passing after a list was renamed.
    func checkTabBarHidesNothing(_ name: String, list id: String) {
        let tabs = app.tabBars.firstMatch, list = el(id)
        guard tabs.exists, list.exists else {
            return report("\(name): there is no \(tabs.exists ? "list \(id)" : "tab bar"), so nothing was checked")
        }
        let bar = tabs.frame, window = app.windows.firstMatch.frame, place = list.frame
        // The phone's tabs are along the bottom at every width (RootView keeps them there).
        guard bar.height > 1, bar.minY > window.midY, place.width > 1, place.height > 1 else {
            return report("\(name): the tab bar \(bar) is not along the bottom of \(window), or the list \(id) \(place) has no size, so nothing was checked")
        }
        let kinds: Set<XCUIElement.ElementType> = [.button, .staticText, .textField, .switch, .slider]
        let scrollers: Set<XCUIElement.ElementType> = [.table, .collectionView, .scrollView]

        var fixed: [String] = []
        func outsideLists(_ e: XCUIElementSnapshot) {
            // What scrolls may rest under the bar, and the bar's own buttons are in it.
            if scrollers.contains(e.elementType) || e.elementType == .tabBar { return }
            let under = e.frame.intersection(bar)
            if kinds.contains(e.elementType), !under.isNull, under.width > 2, under.height > 2 {
                fixed.append("\(e.elementType.rawValue):\((e.label.isEmpty ? e.identifier : e.label).prefix(40)) \(e.frame)")
            }
            for c in e.children { outsideLists(c) }
        }
        guard let root = try? app.snapshot() else { return report("\(name): no snapshot, so nothing was checked") }
        outsideLists(root)
        if !fixed.isEmpty {
            report("\(name): under the tab bar \(bar), and it does not scroll\n" + fixed.prefix(6).joined(separator: "\n"))
        }

        /// The list's lowest text or control; nil when the list cannot be read or shows none.
        func lowest() -> (label: String, frame: CGRect)? {
            guard let root = try? list.snapshot() else { return nil }
            var found: (label: String, frame: CGRect)?
            func walk(_ e: XCUIElementSnapshot) {
                let f = e.frame
                if kinds.contains(e.elementType), f.width > 1, f.height > 1, f.maxY > (found?.frame.maxY ?? -CGFloat.infinity) {
                    found = (String((e.label.isEmpty ? e.identifier : e.label).prefix(40)), f)
                }
                for c in e.children { walk(c) }
            }
            walk(root)
            return found
        }
        let unread = "\(name): the list \(id) could not be read or shows no text or control, so its end was not judged"
        // The finger goes down in the part of the list that is above the bar. With the largest text an
        // iPhone SE leaves the Calendar tab's list 10 to 30 points there (2026-12-26), where a touch
        // can land on the bar instead: a list that then stays where it is says nothing, so its end is
        // not judged. GitHub shows a line of this form as a warning on the run's page, so the list that
        // was left out is named there and not only in the log.
        let top = max(place.minY, window.minY), room = bar.minY - top
        guard room > 60 else {
            print("::warning title=A list's end was not checked::\(name) on \(UIDevice.current.name): \(Int(room)) points of the list \(id) "
                + "are above the tab bar, too few to drag it by, so whether its end comes above the bar was not checked.")
            return snap(name)
        }
        let from = point(place.midX, bar.minY - 30)
        let to = point(place.midX, max(window.minY + 60, bar.minY - 330))
        // At its end once two drags in a row have moved nothing: one alone can be lost. The list stays
        // at its end: what follows in a test must not expect it at its top.
        guard var end = lowest() else { snap(name); return report(unread) }
        var drags = 0, still = 0
        while drags < 14, still < 2 {
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0)
            drags += 1
            usleep(700_000)
            guard let now = lowest() else { snap(name); return report(unread) }
            still = now.frame == end.frame ? still + 1 : 0
            end = now
        }
        snap(name)
        if still < 2 {
            report("\(name): the list did not come to its end in \(drags) drags")
        } else if end.frame.maxY > bar.minY + 1 {
            report("\(name): at the end of the list, \(end.label) \(end.frame) is under the tab bar \(bar)")
        }
    }

    /// "Clear All" is beside the title over the pinned dates, on the phone's Pinned tab as on the iPad
    /// and the Mac, and is no row of the list (qa/decisions.yml clear-all-beside-title). As the last row
    /// it rested half under the tab bar on an iPhone 16 with three dates under the whole month
    /// (pinned-en-dark of ios.yml run 51920699566). Looked at with the list at rest, before anything is
    /// scrolled: the title and the button are on screen side by side, above the list and so above the
    /// tab bar, and the button can be touched. Where it cannot look it fails and says so.
    func checkClearAllBesideTitle(_ name: String) {
        let tabs = app.tabBars.firstMatch, list = el("pinnedList"), title = el("pinnedTitle"), clear = el("clearAll")
        let needed = [("the tab bar", tabs), ("the list pinnedList", list), ("the title pinnedTitle", title), ("the button clearAll", clear)]
        let missing = needed.filter { !$0.1.exists }.map { $0.0 }
        guard missing.isEmpty else {
            return report("\(name): there is no \(missing.joined(separator: ", ")), so the place of \"Clear All\" was not checked")
        }
        let bar = tabs.frame, top = list.frame.minY
        for (what, e) in [("the title of the pinned dates", title), ("\"Clear All\"", clear)] {
            let f = e.frame
            if f.width <= 1 || f.height <= 1 {
                report("\(name): \(what) has no size (\(f))")
            } else if f.maxY > bar.minY + 1 {
                report("\(name): \(what) \(f) is under the tab bar \(bar) with the list at rest")
            } else if f.maxY > top + 1 {
                report("\(name): \(what) \(f) is not above the list of pinned dates, which begins at \(top)")
            }
        }
        if title.frame.maxY <= clear.frame.minY || clear.frame.maxY <= title.frame.minY {
            report("\(name): \"Clear All\" \(clear.frame) is not beside the title \(title.frame)")
        }
        if list.descendants(matching: .any)["clearAll"].exists {
            report("\(name): \"Clear All\" is inside the list of pinned dates, where it scrolls under the tab bar")
        }
        if !clear.isHittable { report("\(name): \"Clear All\" \(clear.frame) cannot be touched") }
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
