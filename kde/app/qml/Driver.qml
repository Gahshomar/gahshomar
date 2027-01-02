// The UI test driver, off unless GAHSHOMAR_DRIVE is set ("<script>:<output dir>"):
//  - shots: screenshots of every screen and dialog, Persian and English (CI runs it once per
//    colour scheme and text size);
//  - sweep: resizes the window from phone width to wide desktop and fails on controls that
//    overlap, run off the window, or cut a date short; saves a picture of each width;
//  - flows: plays the key flows at human speed with a visible pointer, for the CI video, and
//    checks each step's effect;
//  - plasmoid (spec "plasmoid:<out>:<kde/plasmoid folder>"): the Plasma applet's views
//    (plasmoid/tests/Harness.qml) against the running D-Bus service: screenshots, checks of
//    what each control does, and the same width checks.
//  - restart-1 … restart-5: change everything, close or be killed, and check what a new run
//    shows (tests/restart.sh starts, closes and kills the app).
//  - new-day: says which day is on screen each time it is another, for linux/tests/new-day.py,
//    which moves the clock over midnight. It only reads, and ends with the app.
// Every check that fails prints "[drive] FAIL ..." and the app exits with status 1.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.gahshomar.kde

Item {
    id: drv
    property string script: ""
    property string out: ""
    property var queue: []
    property int failures: 0
    property var scope: null      // where find() looks first (the applet harness)
    property string appletDir: ""
    property bool slow: script.startsWith("flows") || script.startsWith("plasmoidflows") || script.startsWith("plasmoidhandover")
    parent: QQC2.Overlay.overlay
    anchors.fill: parent
    z: 2000

    function log(s) { Backend.log(s) }
    property bool quiet: false
    function fail(s) { failures++; if (!quiet) log("FAIL " + s) }
    function expect(cond, what) { if (!cond) fail(what); else log("ok " + what) }

    function start(spec) {
        const k = spec.indexOf(":")
        script = k < 0 ? spec : spec.slice(0, k)
        out = k < 0 ? "/tmp" : spec.slice(k + 1)
        const k2 = out.indexOf(":")
        if (k2 >= 0) { appletDir = out.slice(k2 + 1); out = out.slice(0, k2) }
        log("start " + script + " -> " + out)
        if (script === "new-day") { newDay.start(); return }
        root.requestActivate() // inactive windows draw selections pale
        if (script === "shots") shots()
        else if (script === "sweep") sweep()
        else if (script === "reorder") reorder()
        else if (script === "flows-fa" || script === "flows-en") flows(script.slice(6))
        else if (script === "plasmoid") plasmoid(false)
        else if (script === "plasmoidflows" || script === "plasmoidflows-en") plasmoid(true, script.endsWith("-en") ? "en" : "fa")
        // tests/plasma-film.sh: the applet film, then a pause in which KRunner is called up over it
        else if (script === "plasmoidhandover" || script === "plasmoidhandover-en") plasmoid(true, script.endsWith("-en") ? "en" : "fa", true)
        else if (script.startsWith("restart-")) restart(Number(script.slice(8)))
        else { fail("unknown script " + script) }
        then(() => { log("done, failures: " + failures); Qt.exit(failures ? 1 : 0) })
        next()
    }

    // ---- the step queue ----
    function then(fn, wait) { queue.push({ fn: fn, wait: wait === undefined ? (slow ? 700 : 250) : wait }) }
    function next() {
        if (!queue.length) return
        const s = queue.shift()
        let r
        try { r = s.fn() } catch (e) { fail("step threw: " + e + " " + (e.stack || "")) }
        if (r === "hold") return // the step goes on by itself (waitFor)
        tick.interval = s.wait
        tick.start()
    }
    Timer { id: tick; onTriggered: drv.next() }

    // ---- the day on screen: the selected date, the day marked as today, the days left to an event ----
    Timer {
        id: newDay
        interval: 300; repeat: true
        property string seen: ""
        onTriggered: {
            const date = drv.find("selLong"), up = drv.find("ev-n1"), stack = [drv.find("c-grid")]
            let mark = null
            while (!mark && stack.length) {
                const it = stack.pop()
                if (it && it.objectName.startsWith("day-") && it.modelData.today) mark = it
                else if (it) stack.push(...it.children)
            }
            const now = JSON.stringify({
                date: date ? drv.find("selWday").text + " " + date.text : "", mark: mark ? mark.objectName.slice(4) : "",
                left: up ? up.Accessible.name.split(", ").pop() : "" })
            if (now !== seen) { seen = now; drv.log("day " + now) }
        }
    }

    // ---- finding and pressing things ----
    function find(name, from) {
        if (!from && scope) return findIn(name, scope) || findIn(name, QQC2.Overlay.overlay)
        return findIn(name, from || QQC2.Overlay.overlay.parent)
    }
    function findIn(name, start) {
        const stack = [start]
        while (stack.length) {
            const it = stack.pop()
            if (!it) continue
            if ((it.objectName === name || it.action && it.action.objectName === name) && it.visible !== false) return it
            const kids = it.children || []
            for (let i = kids.length - 1; i >= 0; i--) stack.push(kids[i])
        }
        return null
    }
    function press(name) {
        then(() => {
            const it = find(name)
            if (!it) { fail("no " + name); return }
            if (slow) moveTo(it)
        }, slow ? 450 : 0)
        then(() => {
            const it = find(name)
            if (!it) return
            if (it.popup && typeof it.popup.open === "function") it.popup.open()
            else if (typeof it.animateClick === "function" && slow) it.animateClick()
            else if (typeof it.click === "function") it.click()
            else if (typeof it.clicked === "function") it.clicked()
            else fail("cannot press " + name)
        })
    }
    // Drags a pinned row by its handle into another row's place, with simulated mouse or touch
    // events on the real window (Qt's own test tools, loaded only here).
    property var tc: null
    property var touch: null
    property var held: ({})
    // `pace`: "flick", "hand" (a quarter of a second) or "slow" (three seconds, and a rest half way).
    function dragRow(how, from, to, what, pace) {
        const at = {}, n = pace === "slow" ? 40 : pace === "flick" ? 2 : 12
        let iso
        then(() => {
            if (!tc) tc = Qt.createQmlObject('import QtTest; TestCase { name: "drive"; when: false; optional: true }', drv)
            iso = root.v.pins.map(p => p.iso)
            const a = find("grip-" + iso[from]), b = find("grip-" + iso[to])
            const p = a.mapToItem(drv, a.width / 2, a.height / 2), q = b.mapToItem(drv, b.width / 2, b.height / 2)
            at.x = p.x; at.y = p.y; at.dy = q.y - p.y
            pointer.x = p.x; pointer.y = p.y
        }, slow ? 450 : 50)
        const send = (y, kind) => {
            pointer.x = at.x; pointer.y = y
            if (how === "touch") {
                touch = touch || tc.touchEvent(drv)
                touch[kind](0, drv, at.x, y).commit()
                if (kind === "release") touch = null
            } else if (kind === "press") tc.mousePress(drv, at.x, y)
            else if (kind === "move") tc.mouseMove(drv, at.x, y, -1, Qt.LeftButton)
            else tc.mouseRelease(drv, at.x, y)
        }
        then(() => { pointer.held = true; send(at.y, "press") }, 100)
        // The held row stays with the pointer: it trails by less than a row from the start.
        const heldAt = () => { const r = find("pin-" + iso[from]); return r.mapToItem(drv, 0, r.height / 2).y }
        const stays = () => Math.abs(heldAt() - pointer.y) < find("pin-" + iso[from]).height
        for (let k = 1; k <= n; k++) {
            then(() => send(at.y + at.dy * k / n, "move"), pace === "flick" ? 5 : pace === "slow" ? 60 : k === n ? 350 : 20)
            if (pace !== "slow") continue
            then(() => { if (!stays()) fail(what + ": the row is not with the pointer at step " + k) }, 0)
            if (k !== n / 2) continue
            then(() => { at.rest = heldAt(); at.order = root.v.pins.map(p => p.iso).join() }, 1500)
            then(() => expect(Math.abs(heldAt() - at.rest) < 1 && stays() && find("grip-" + iso[from]).dragActive && root.v.pins.map(p => p.iso).join() === at.order,
                              what + ": resting half way, the row stays held where it is"))
            if (!slow) grab("reorder-" + what.slice(0, what.indexOf(":")).replace(" ", "-") + "-" + how + "-resting")
        }
        if (what.indexOf("three with") > 0) grab("reorder-" + what.slice(0, what.indexOf(":")).replace(" ", "-") + "-held")
        then(() => { send(at.y + at.dy, "release"); pointer.held = false }, 500) // until the rows have slid into place
        then(() => {
            const want = iso.slice()
            want.splice(to, 0, want.splice(from, 1)[0])
            expect(root.v.pins.map(p => p.iso).join() === want.join(), what)
            // the rows on screen follow the saved order
            const ys = want.map(i => find("pin-" + i).mapToItem(drv, 0, 0).y)
            expect(ys.every((y, i) => i === 0 || y > ys[i - 1]), what + ": the table shows the same order")
            expect(want.every(i => find("pin-" + i).y === 0), what + ": every row is in its place")
        }, 50)
    }
    // Moves a row with the keyboard: Alt+arrow on the row, and Space then arrows on the handle.
    function keyRows(lang) {
        const order = () => root.v.pins.map(p => p.iso)
        let was
        then(() => { was = order(); find("pin-" + was[1]).forceActiveFocus(); tc.keyClick(Qt.Key_Up, Qt.AltModifier) })
        then(() => {
            expect(order()[0] === was[1] && find("pin-" + was[1]).activeFocus, lang + ": Alt+Up moves the row and it keeps the focus")
            tc.keyClick(Qt.Key_Down, Qt.AltModifier); tc.keyClick(Qt.Key_Down, Qt.AltModifier)
        }, 500)
        then(() => {
            expect(order()[2] === was[1], lang + ": Alt+Down twice moves it on")
            find("grip-" + was[1]).forceActiveFocus(); tc.keyClick(Qt.Key_Space); tc.keyClick(Qt.Key_Up)
        }, 500)
        then(() => {
            expect(order().join() === was.join(), lang + ": Space, then Up on the handle moves it back")
            tc.keyClick(Qt.Key_Escape); expect(!find("grip-" + was[1]).reorderModeActive, lang + ": Escape ends moving")
        }, 500)
    }
    // Every way of moving a pinned row, in both languages, in a wide and a narrow window.
    function reorder() {
        for (const lang of ["fa", "en"]) {
            seed(lang)
            // a table too short for its rows scrolls while a row is held at its edge
            resize(1240, 420)
            then(() => {
                const list = find("pinList"), g = find("grip-" + root.v.pins[0].iso)
                expect(list.contentHeight > list.height + 20, lang + ": the short table has more rows than it shows")
                if (!tc) tc = Qt.createQmlObject('import QtTest; TestCase { name: "drive"; when: false; optional: true }', drv)
                const p = g.mapToItem(drv, g.width / 2, g.height / 2), end = list.mapToItem(drv, 0, list.height).y
                held.x = p.x; held.y = p.y; held.end = end; held.iso = root.v.pins[0].iso
                tc.mousePress(drv, p.x, p.y)
            })
            for (let k = 1; k <= 10; k++) then(() => tc.mouseMove(drv, held.x, held.y + (held.end + 20 - held.y) * k / 10, -1, Qt.LeftButton), 30)
            waitFor(() => find("pinList").atYEnd && root.v.pins[root.v.pins.length - 1].iso === held.iso, lang + ": held at the edge, the table scrolls and the row reaches the end")
            then(() => tc.mouseRelease(drv, held.x, held.end + 20), 400)
            seed(lang)
            for (const [w, h] of [[1240, 720], [440, 1180]]) {
                resize(w, h)
                then(() => { if (w < 900 && scrollToPins()) pinsFlick.contentY = pinsFlick.contentHeight - pinsFlick.height }, 200)
                const tag = lang + " " + w + ": "
                // every row to every place, at a hand's pace and with a quick flick (the mouse in one language, touch in the other)
                for (const how of w < 900 ? [] : [lang === "fa" ? "mouse" : "touch"])
                    for (const pace of ["hand", "flick"])
                        for (let a = 0; a < 5; a++) for (let b = 0; b < 5; b++)
                            if (a !== b) dragRow(how, a, b, tag + how + (pace === "flick" ? " flicks " : " ") + (a + 1) + " to " + (b + 1), pace)
                dragRow("mouse", 0, 3, tag + "drag the first row down three with the mouse")
                dragRow("mouse", 4, 0, tag + "drag the last row to the top with the mouse")
                dragRow("touch", 0, 2, tag + "drag the first row down two by touch")
                dragRow("touch", 3, 1, tag + "drag a row up two by touch")
                for (const how of ["mouse", "touch"]) {
                    dragRow(how, 4, 0, tag + "slowly to the top, with a rest half way, by " + how, "slow")
                    dragRow(how, 0, 4, tag + "slowly back down, with a rest half way, by " + how, "slow")
                }
                keyRows(tag.slice(0, -2))
                then(() => scrollBack(), 50)
            }
        }
    }
    function moveTo(it) {
        const p = it.mapToItem(drv, it.width / 2, it.height / 2)
        pointer.x = p.x; pointer.y = p.y
    }
    // The pointer seen in the videos.
    Kirigami.Icon {
        id: pointer
        visible: drv.slow
        width: 22; height: 22
        source: "cursor-arrow"
        fallback: "input-mouse"
        x: -40; y: -40
        property bool held: false // while dragging it is exactly where the events are
        Behavior on x { enabled: !pointer.held; NumberAnimation { duration: 380; easing.type: Easing.InOutQuad } }
        Behavior on y { enabled: !pointer.held; NumberAnimation { duration: 380; easing.type: Easing.InOutQuad } }
        Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: "transparent"; border.color: "#3daee9"; border.width: 2; z: -1 }
    }

    function grab(name, item) {
        then(() => {
            const target = item ? item() : QQC2.Overlay.overlay.parent
            if (!target) { fail("nothing to grab for " + name); return }
            target.grabToImage(r => { if (!r.saveToFile(drv.out + "/" + name + ".png")) drv.fail("could not save " + name) })
        }, 400)
    }
    // Without a window manager the window can lose the focus when a dialog closes: take it back.
    function resize(w, h) { then(() => { root.width = w; root.height = h; root.requestActivate() }, 600) }
    // Waits (up to 10 s) until cond() holds; fails with `what` if it never does.
    function waitFor(cond, what) {
        then(() => {
            poll.cond = cond; poll.what = what; poll.n = 0
            poll.start()
            return "hold"
        }, 0)
    }
    Timer {
        id: poll
        property var cond
        property string what
        property int n
        interval: 100; repeat: true
        onTriggered: {
            let ok = false
            try { ok = cond() } catch (e) {}
            if (!ok && ++n < 100) return
            stop()
            if (ok) drv.log("ok " + what); else drv.fail(what)
            drv.next()
        }
    }

    // The same sample data as the mockups and the other apps' screenshots.
    function seed(lang) {
        then(() => {
            root.act("setPref", { key: "lang", value: lang })
            root.act("setCal", lang === "fa" ? "persian" : "gregorian")
            root.act("setPref", { key: "weekStart", value: lang === "fa" ? "saturday" : "monday" })
            root.act("setPref", { key: "monthNames", value: "iranian" })
            root.act("setPref", { key: "occasions", value: true })
            root.act("toured")
            for (const e of Backend.export_info() ? JSON.parse(Backend.export_info()).events : []) root.act("deleteEvent", e.id)
            const fa = lang === "fa"
            root.act("saveEvent", { id: "", title: fa ? "تولد سارا" : "Sara’s birthday", cal: "persian", m: 9, d: 28, y: "1371", alarm: 1, note: "" })
            root.act("saveEvent", { id: "", title: fa ? "سالگرد پدربزرگ" : "Baba Bozorg’s memorial", cal: "persian", m: 11, d: 3, y: "1380", alarm: 1, note: "" })
            root.act("saveEvent", { id: "", title: fa ? "تولد مامان" : "Maman’s birthday", cal: "persian", m: 12, d: 5, y: "", alarm: 3, note: "" })
            root.act("clearPins")
            for (const p of ["2026-12-18", "2026-12-21", "2027-03-21", "2027-01-23", "2027-01-30"]) root.act("togglePin", p)
            root.act("today")
            root.act("select", "2026-12-21")
        }, 500)
    }

    // Pictures and films show dates of one's own (rule pinned-dates-own-dates): 6 and 8 days apart.
    function ownPins() {
        then(() => { root.act("clearPins"); for (const p of ["2026-12-28", "2027-01-03", "2027-01-11"]) root.act("togglePin", p) })
    }

    // ---- scripts ----
    function shots() {
        for (const lang of ["fa", "en"]) {
            seed(lang)
            ownPins()
            resize(1240, 720)
            grab(lang + "-main")
            press("monthBtn")
            grab(lang + "-month-popup")
            then(() => root.closePopups())
            press("yearBox")
            then(() => {}, 400)
            then(() => { // it opens at the year on show, in view and marked
                const l = root.targets.yearList, it = l.currentItem
                expect(it && it.text === root.v.month.yearText && it.y >= l.contentY && it.y + it.height <= l.contentY + l.height, lang + ": the year list opens at the shown year")
            })
            grab(lang + "-year-popup")
            then(() => root.closePopups())
            then(() => { const ev = JSON.parse(Backend.export_info()).events[0]; root.editEvent(ev.id) }, 600)
            grab(lang + "-editor")
            press("edMonth")
            grab(lang + "-editor-month")
            then(() => { root.targets.edMonths.close(); eventDialog.close() })
            then(() => root.newEvent(), 600)
            grab(lang + "-editor-new")
            then(() => eventDialog.close())
            then(() => root.exportIcs(), 600)
            grab(lang + "-export")
            then(() => exportDialog.close())
            then(() => root.settings(), 900)
            grab(lang + "-settings-general", () => settingsDialog.configViewItem ? settingsDialog.configViewItem.contentItem.children[0] : null)
            then(() => { scope = settingsDialog.configViewItem.contentItem; find("prefWeek").popup.open() }, 300)
            grab(lang + "-settings-week", () => find("prefWeek").popup.contentItem.parent)
            then(() => { find("prefWeek").popup.close(); scope = null; settingsDialog.configViewItem.close() }, 300)
            then(() => settingsDialog.openDialog("events"), 900)
            grab(lang + "-settings-events", () => settingsDialog.configViewItem ? settingsDialog.configViewItem.contentItem.children[0] : null)
            then(() => settingsDialog.configViewItem.close(), 300)
            then(() => settingsDialog.openDialog("about"), 900)
            grab(lang + "-settings-about", () => settingsDialog.configViewItem ? settingsDialog.configViewItem.contentItem.children[0] : null)
            then(() => settingsDialog.configViewItem.close(), 300)
            then(() => { tour.begin(); tour.i = 7 }, 500)
            then(() => expect(tour.step && tour.step.title !== "" && find("tourFrame").width > 0, "the tour names a control and frames it"))
            grab(lang + "-tour")
            then(() => { tour.running = false })
            resize(1600, 820)
            grab(lang + "-wide")
            resize(440, 900)
            grab(lang + "-narrow")
            then(() => { root.act("clearPins") })
            resize(1240, 720)
            grab(lang + "-nopins")
            // no pins and nothing in the next 60 days: both empty texts, side by side and stacked
            then(() => { root.act("setPref", { key: "occasions", value: false }); root.act("select", "2027-04-10") })
            then(() => expect(root.v.list.length === 0, "nothing coming up"))
            grab(lang + "-empty")
            resize(440, 1000)
            grab(lang + "-empty-narrow")
        }
    }

    // Leaf items to check: visible, sized, and not inside something that scrolls them out of view.
    function leaves(top) {
        const res = []
        const stack = [{ it: top, clip: null }]
        while (stack.length) {
            const { it, clip } = stack.pop()
            if (!it || !it.visible || it.opacity === 0) continue
            const c = it.clip ? it : clip
            const kids = it.children || []
            if (kids.length === 0 || isText(it)) res.push({ it: it, clip: c })
            for (const k of kids) stack.push({ it: k, clip: c })
        }
        return res
    }
    // Text and Label (whatever the style calls its type).
    function isText(it) { return typeof it.contentWidth === "number" && typeof it.text === "string" && it.elide !== undefined && it.wrapMode !== undefined && it.truncated !== undefined }
    function rectOf(it) { const p = it.mapToItem(null, 0, 0); return Qt.rect(p.x, p.y, it.width, it.height) }
    function overlap(a, b) { return a.x + 1 < b.x + b.width && b.x + 1 < a.x + a.width && a.y + 1 < b.y + b.height && b.y + 1 < a.y + a.height }
    // The only text that may be cut short: event names in the month's day boxes.
    readonly property var mayCut: ["dayEv"]

    function check(tag, top) {
        top = top || QQC2.Overlay.overlay.parent
        const W = root.width, H = root.height
        let n = 0, texts = 0
        // 1. text that does not fit its box and is not elided or wrapped spills over its neighbours
        for (const { it, clip } of leaves(top)) {
            if (!isText(it) || it.text === "" || it.width <= 0) continue
            texts++
            if (clip) {
                const r = rectOf(it), c = rectOf(clip)
                if (r.y + r.height <= c.y || r.y >= c.y + c.height) continue // scrolled out of view
                if (r.width > 0 && (r.x < c.x - 1 || r.x + r.width > c.x + c.width + 1)) { fail(tag + ": cut off at the side of its pane: '" + it.text + "'"); n++ }
            }
            if (it.elide === Text.ElideNone && it.wrapMode === Text.NoWrap && it.contentWidth > it.width + 2 && it.width > 0) {
                fail(tag + ": text spills out of its box: '" + it.text + "' (" + Math.round(it.contentWidth) + " > " + Math.round(it.width) + ")"); n++
            }
            if (it.truncated && mayCut.indexOf(it.objectName) < 0) {
                fail(tag + ": cut short: '" + it.text + "'"); n++
            }
            const r = rectOf(it)
            if (r.x < -1 || r.x + r.width > W + 1) { fail(tag + ": runs off the window: '" + it.text + "'"); n++ }
            // Persian joins parts with "، ": a middle dot reads like the Persian zero.
            if (root.v.lang === "fa" && String(it.text).indexOf("·") >= 0) { fail(tag + ": middle dot in Persian text: '" + it.text + "'"); n++ }
        }
        // 2. no text under a scroll bar that is showing
        const bars = []
        const walk = [top]
        while (walk.length) {
            const it = walk.pop()
            if (!it || !it.visible) continue
            if (typeof it.size === "number" && it.policy !== undefined && it.orientation === Qt.Vertical && it.size < 1 && it.width > 0 && it.opacity > 0) bars.push(it)
            for (const k of it.children || []) walk.push(k)
        }
        for (const { it } of leaves(top)) {
            if (!isText(it) || it.text === "" || it.width <= 0) continue
            const r = rectOf(it)
            const w = Math.min(it.width, it.contentWidth)
            const tr = Qt.rect(it.effectiveHorizontalAlignment === Text.AlignRight ? r.x + r.width - w : r.x, r.y, w, r.height)
            for (const b of bars) if (overlap(tr, rectOf(b))) { fail(tag + ": text under a scroll bar: '" + it.text + "'"); n++ }
        }
        // ...nor a button
        const bs = [top]
        while (bs.length) {
            const it = bs.pop()
            if (!it || !it.visible || it.opacity === 0) continue
            if (typeof it.checkable === "boolean" && typeof it.pressed === "boolean" && it.width > 1 && bars.indexOf(it) < 0) {
                for (const b of bars) if (overlap(rectOf(it), rectOf(b)) && !isInside(b, it)) { fail(tag + ": button under a scroll bar: " + desc(it)); n++ }
            }
            for (const k of it.children || []) bs.push(k)
        }
        // 3. controls side by side in one row or flow must not overlap
        const stack = [top]
        while (stack.length) {
            const it = stack.pop()
            if (!it || !it.visible) continue
            const s = String(it)
            const kids = (it.children || []).filter(k => k.visible && k.width > 1 && k.height > 1 && k.opacity > 0 && !String(k).startsWith("QQuickRepeater"))
            if (/^QQuick(Row|Flow|RowLayout|Grid|GridLayout)\b|^QQuick(Row|Flow|Grid)\(/.test(s) || s.startsWith("QQuickRowLayout") || s.startsWith("QQuickFlow") || s.startsWith("QQuickGridLayout")) {
                for (let a = 0; a < kids.length; a++)
                    for (let b = a + 1; b < kids.length; b++)
                        if (overlap(rectOf(kids[a]), rectOf(kids[b]))) {
                            fail(tag + ": overlap in " + s.split("(")[0] + ": " + desc(kids[a]) + " / " + desc(kids[b])); n++
                        }
            }
            for (const k of it.children || []) stack.push(k)
        }
        // 4. every month in a month grid fits its button
        const ms = [top]
        while (ms.length) {
            const it = ms.pop()
            if (!it || !it.visible) continue
            if (/^(edM|m)onth-\d+$/.test(it.objectName || "")) {
                nameMetrics.font = it.font
                nameMetrics.text = it.text
                if (nameMetrics.advanceWidth > it.availableWidth + 1) {
                    fail(tag + ": month name cut in its grid button: '" + it.text + "' (" + Math.round(nameMetrics.advanceWidth) + " > " + Math.round(it.availableWidth) + ")"); n++
                }
            }
            for (const k of it.children || []) ms.push(k)
        }
        // 5. a pinned row holds all its lines (dates, event, days)
        for (const { it } of leaves(top)) {
            const col = it.parent
            const tall = col && col.objectName === "pinDates" && col.implicitHeight > col.parent.height + 1
            if (tall || it.objectName === "pinEv" && it.contentHeight > col.height + 1) {
                fail(tag + ": pinned row too short for its lines: '" + it.text + "'"); n++
                break
            }
        }
        if (!n) log("ok " + tag + " (" + texts + " texts)")
    }
    TextMetrics { id: nameMetrics }
    function isInside(a, b) { for (let p = a; p; p = p.parent) if (p === b) return true; return false }
    function inside(r, c) { return r.x >= c.x - 1 && r.y >= c.y - 1 && r.x + r.width <= c.x + c.width + 1 && r.y + r.height <= c.y + c.height + 1 }
    function desc(it) { return (it.objectName || String(it).split("(")[0]) + (it.text ? " '" + it.text + "'" : "") }

    // The checks must be able to fail: a row whose labels overlap, and one whose text spills.
    Component { id: probe; Row { objectName: "probe"; spacing: -30; Text { text: "overlapping"; width: 60; elide: Text.ElideNone } Text { text: "labels" } } }
    function selfTest() {
        then(() => {
            const p = probe.createObject(QQC2.Overlay.overlay.parent, { x: 10, y: 10 })
            const before = failures
            quiet = true
            check("self-test", p)
            quiet = false
            const caught = failures - before
            failures = before
            p.destroy()
            if (caught < 2) fail("the sweep checks did not catch a planted overlap and spill (" + caught + ")")
            else log("ok self-test caught " + caught)
        }, 100)
    }

    function sweep() {
        selfTest()
        const sizes = [[360, 740], [412, 900], [600, 960], [719, 960], [720, 960], [768, 1024], [834, 1112], [1024, 768], [1180, 820], [1280, 800], [1359, 768], [1360, 768], [1440, 900], [1600, 900], [1920, 1080]]
        for (const lang of ["fa", "en"]) {
            seed(lang)
            for (const [w, h] of sizes) {
                resize(w, h)
                then(() => check(lang + " " + w + "x" + h), 50)
                grab("sweep-" + lang + "-" + w + "x" + h)
                then(() => {
                    const l = find("c-events"), rows = l ? l.contentItem.children.filter(r => r.visible && r.height > 0 && r.modelData) : []
                    if (l && !l.interactive && !(rows.length === root.v.list.length && rows.every(r => r.mapToItem(null, 0, r.height).y <= find("c-side").footer.mapToItem(null, 0, 0).y + 1)))
                        fail(lang + " " + w + "x" + h + ": Coming up is cut on a narrow window")
                }, 0)
                // where the pinned table is below the fold, scroll to it and check and picture it too
                then(() => { pinsScrolled = scrollToPins() }, 50)
                then(() => { if (pinsScrolled) check(lang + " " + w + "x" + h + " pinned rows") }, 300)
                then(() => { if (pinsScrolled) grabNow("sweep-" + lang + "-" + w + "x" + h + "-pins") }, 50)
                then(() => scrollBack(), 50)
            }
            // the date that takes the most room, selected and pinned: on one line at the normal text size
            then(() => { root.act("select", "2026-05-21"); root.act("togglePin", "2026-05-21"); root.act("setCal", "persian") }, 300)
            for (const [w, h] of [[360, 740], [719, 960], [720, 960], [1240, 720], [1359, 768], [1360, 768]]) {
                resize(w, h)
                then(() => {
                    check(lang + " " + w + "x" + h + " long date")
                    if (Kirigami.Theme.defaultFont.pointSize <= 10 && find("selLong").lineCount > 1) fail(lang + " " + w + "x" + h + ": the selected day's date is on two lines")
                    if (w > 640 && w < 720 && find("c-day").width > 640) fail(lang + " " + w + "x" + h + ": the column is wider than 640")
                }, 50)
                if (w < 720) then(() => { pinsScrolled = scrollToPins(); if (pinsScrolled) pinsFlick.contentY = pinsFlick.contentHeight - pinsFlick.height }, 300)
                then(() => { if (w >= 720) find("pinList").positionViewAtEnd(); check(lang + " " + w + "x" + h + " long date pinned") }, 200)
                then(() => grabNow("sweep-" + lang + "-" + w + "x" + h + "-long-date"), 50)
                then(() => scrollBack(), 50)
            }
            then(() => { root.act("togglePin", "2026-05-21"); root.act("setCal", lang === "fa" ? "persian" : "gregorian"); root.act("select", "2026-12-21") }, 300)
            // a very long event name: whole in the pinned table and in Coming up at every width
            then(() => {
                const fa = lang === "fa"
                root.act("saveEvent", { id: "", title: fa ? "سالگرد ازدواج مادربزرگ و پدربزرگ، ناهار با همهٔ خانواده در باغ دایی بهرام" : "Grandmother and Grandfather’s wedding anniversary, lunch with the whole family", cal: "persian", m: 11, d: 10, y: "1340", alarm: 1, note: "" })
            }, 300)
            for (const [w, h] of [[360, 740], [360, 1180], [600, 960], [1024, 768], [1280, 800]]) {
                resize(w, h)
                // the whole name in Coming up, then in the pinned table
                if (w < 900) {
                    then(() => { if (scrollToPins()) pinsFlick.contentY = Math.max(0, find("c-events").mapToItem(pinsFlick.contentItem, 0, 0).y) }, 50)
                    then(() => check(lang + " " + w + "x" + h + " long name coming up"), 300)
                    then(() => grabNow("sweep-" + lang + "-" + w + "x" + h + "-long-name-coming-up"), 50)
                    then(() => scrollBack(), 50)
                }
                then(() => {
                    pinsScrolled = scrollToPins()
                    if (pinsScrolled) pinsFlick.contentY = pinsFlick.contentHeight - pinsFlick.height
                    else find("pinList").positionViewAtEnd()
                }, 50)
                then(() => { check(lang + " " + w + "x" + h + " long name"); if (!find("pin-2027-01-30")) fail("no pinned row for the long name") }, 300)
                then(() => grabNow("sweep-" + lang + "-" + w + "x" + h + "-long-name"), 50)
                then(() => scrollBack(), 50)
            }
            for (const [w, h] of [[360, 740], [360, 1180], [1280, 800]]) {
                resize(w, h)
                then(() => root.exportIcs(), 600)
                then(() => { check(lang + " " + w + "x" + h + " long name export", exportDialog.background.parent) }, 50)
                grab("sweep-" + lang + "-" + w + "x" + h + "-long-name-export")
                then(() => exportDialog.close(), 300)
            }
            then(() => { for (const e of JSON.parse(Backend.export_info()).events) if (e.title.length > 60) root.act("deleteEvent", e.id) }, 300)
            // the first run's table: only today, and a line about pinning another date
            then(() => { root.act("clearPins"); root.act("togglePin", "2026-12-19") })
            for (const [w, h] of [[360, 740], [768, 1024], [1280, 800], [1600, 900]]) {
                const at = lang + " " + w + "x" + h + " one pin"
                resize(w, h)
                then(() => { pinsScrolled = scrollToPins() }, 50)
                then(() => { check(at); const l = find("onePin"); if (!l || !l.visible || l.height < 10) fail(at + ": no line under the only pinned date") }, 300)
                then(() => grabNow("sweep-" + at.replace(/ /g, "-")), 50)
                then(() => scrollBack(), 50)
            }
            then(() => root.act("togglePin", "2026-12-28"))
            then(() => { const l = find("onePin"); if (l && l.visible) fail(lang + ": the line stays under two dates") })
            // the dialogs, at a phone and a desktop size
            for (const [w, h] of [[360, 740], [1280, 800]]) {
                resize(w, h)
                then(() => { const ev = JSON.parse(Backend.export_info()).events[0]; root.editEvent(ev.id) }, 600)
                then(() => check(lang + " " + w + "x" + h + " editor", eventDialog.background.parent), 50)
                press("edMonth")
                then(() => { check(lang + " " + w + "x" + h + " editor month grid", eventDialog.background.parent); check(lang + " " + w + "x" + h + " editor month grid", root.targets.edMonths.contentItem) }, 600)
                grab("sweep-" + lang + "-" + w + "x" + h + "-editor-month")
                then(() => { root.targets.edMonths.close(); eventDialog.close() }, 300)
                then(() => root.exportIcs(), 600)
                then(() => check(lang + " " + w + "x" + h + " export", exportDialog.background.parent), 50)
                grab("sweep-" + lang + "-" + w + "x" + h + "-export")
                then(() => exportDialog.close(), 300)
            }
            // the tour on a phone and a tablet width: every step frames its control beside the strip, not under it
            for (const [w, h] of [[360, 740], [768, 1024]]) {
                const at = lang + " " + w + "x" + h + " tour"
                resize(w, h)
                then(() => tour.begin(), 500)
                for (let k = 0; k < root.tourSteps.length; k++) {
                    then(() => {
                        const r = find("tourFrame"), f = r.mapToItem(null, 0, 0), s = tour.mapToItem(null, 0, 0), t = tour.target.mapToItem(null, tour.target.width / 2, 0)
                        if (!tour.running || tour.i !== k) return fail(at + ": step " + (k + 1) + " is missing")
                        if (!r.visible || r.height < 10 || t.x < f.x || t.x > f.x + r.width || t.y < f.y - 1 || t.y > f.y + r.height) fail(at + ": " + tour.step.id + " is not framed")
                        if (f.y < s.y + tour.height - 1 && f.y + r.height > s.y + 1 + 3) fail(at + ": the strip covers " + tour.step.id)
                        if (k === 0 || k === 7 || k === 11) grabNow("sweep-" + lang + "-" + w + "x" + h + "-tour-" + (k + 1))
                    }, 100)
                    then(() => tour.go(1), 350)
                }
                then(() => { if (tour.running) fail(at + ": more steps than checked"); tour.running = false; scrollBack() }, 300)
            }
        }
    }

    // The scrolling page the pinned table sits in on narrow windows, if any.
    property bool pinsScrolled: false
    property var pinsFlick: null
    function scrollToPins() {
        const t = root.targets.pins
        if (!t || !t.visible) return false
        for (let p = t.parent; p; p = p.parent) {
            if (p.contentY !== undefined && p.contentHeight > p.height + 1) {
                const y = t.mapToItem(p.contentItem, 0, 0).y
                p.contentY = Math.max(0, Math.min(p.contentHeight - p.height, y))
                pinsFlick = p
                return true
            }
        }
        return false
    }
    function scrollBack() { if (pinsFlick) pinsFlick.contentY = 0; pinsFlick = null }
    function grabNow(name) {
        QQC2.Overlay.overlay.parent.grabToImage(r => { if (!r.saveToFile(drv.out + "/" + name + ".png")) drv.fail("could not save " + name) })
    }

    // Names the step about to happen, in the video's language, for its caption (drive.sh).
    property string capLang: "en"
    function step(fa, en) { then(() => log("step " + (capLang === "fa" ? fa : en)), 0) }
    // Lets the result of a step stay on screen before the next caption.
    function hold(ms) { then(() => {}, ms || 1600) }

    function flows(lang) {
        const fa = lang === "fa"
        capLang = lang
        seed(lang)
        ownPins()
        resize(1400, 900)
        then(() => root.act("today"), 1200)
        step("امروز: ۲۸ آذر ۱۴۰۵، شنبه ۱۹ دسامبر ۲۰۲۶", "Today: 28 Azar 1405, Saturday December 19, 2026")
        hold(2200)
        step("رفتن به ماه میلادی", "Switch the month to Persian")
        press(fa ? "cal-gregorian" : "cal-persian")
        then(() => expect(root.v.cal === (fa ? "gregorian" : "persian"), "switch calendar"))
        hold()
        step("برگشت به ماه شمسی", "Back to the Gregorian month")
        press(fa ? "cal-persian" : "cal-gregorian")
        then(() => expect(root.v.cal === (fa ? "persian" : "gregorian"), "switch back"))
        hold()
        step("انتخاب ماه از جدول ماه‌ها، سه در چهار", "Pick a month from the 3×4 grid")
        press("monthBtn")
        hold(900)
        press("month-1")
        then(() => expect(root.v.month.num === 1, "pick the first month from the 3×4 grid"))
        hold()
        step("ماه بعد", "Next month")
        press("nextBtn")
        then(() => expect(root.v.month.num === 2 && root.v.days.some(d => d.sel && d.inMonth), "next month, and the selected day moves along"))
        hold()
        step("دو ماه قبل، به سال پیش", "Two months back, into last year")
        press("prevBtn")
        press("prevBtn")
        then(() => expect(root.v.month.num === 12, "previous month twice"))
        hold()
        step("برگشت به امروز", "Back to today")
        press("c-today")
        then(() => expect(root.v.month.isToday && root.v.sel.isToday, "back to today"))
        hold()
        step("انتخاب یک روز: ۴ دی ۱۴۰۵", "Pick a day: Friday December 25")
        press("day-2026-12-25")
        then(() => expect(root.v.sel.iso === "2026-12-25", "select a day"))
        hold()
        step("سنجاق کردن روز در جدول تاریخ‌ها", "Pin the day to the dates table")
        press("pinBtn")
        then(() => expect(root.v.pins.some(p => p.iso === "2026-12-25"), "pin the day"))
        hold()
        step("کشیدن ردیف سنجاق‌شده به بالای جدول", "Drag the pinned row to the top")
        dragRow("mouse", 3, 0, "drag the pinned row to the top", "slow")
        hold()
        step("برداشتن سنجاق از جدول", "Unpin it from the table")
        press("unpin-2026-12-25")
        then(() => expect(!root.v.pins.some(p => p.iso === "2026-12-25"), "unpin from the table"))
        hold()
        step("کلیک روی تاریخ تقویم دیگر، ماه آن را نشان می‌دهد", "Click the date in the other calendar to show its month")
        press("altDate")
        then(() => expect(root.v.cal === (fa ? "gregorian" : "persian"), "click the other calendar's date to switch"))
        hold()
        press(fa ? "cal-persian" : "cal-gregorian")
        step("رویداد سالانه‌ی تازه: تولد آرش", "New yearly event: Arash’s birthday")
        press("newBtn")
        then(() => { const f = find("edTitle"); if (f) { f.text = ""; typing.target = f; typing.text = fa ? "تولد آرش" : "Arash’s birthday"; typing.start() } }, 2200)
        then(() => { const y = find("edYear"); if (y) y.text = fa ? "۱۳۹۸" : "1398" }, 1000)
        step("ماه رویداد از جدول ماه‌ها، سه در چهار: دی", "The event's month from the 3×4 grid: Dey")
        press("edMonth")
        then(() => expect(root.targets.edMonths && root.targets.edMonths.opened, "the editor's month opens a 3×4 grid"), 1400)
        press("edMonth-10")
        then(() => expect(find("edMonth").text === (fa ? "دی" : "Dey"), "pick the event's month"))
        hold()
        step("ذخیره‌ی رویداد", "Save the event")
        press("edSave")
        then(() => expect(JSON.parse(Backend.export_info()).events.some(e => e.title === (fa ? "تولد آرش" : "Arash’s birthday")), "save a new yearly event"))
        hold(2000)
        step("افزودن به تقویم خودم: یک پرونده‌ی تقویم", "Add to my calendar: an ICS file")
        press("expBtn")
        then(() => expect(find("xSum") && find("xSum").text !== "", "export summary shown"), 2200)
        then(() => exportDialog.close(), 600)
        // settings, each with its effect on the main window beside it
        step("باز کردن تنظیمات", "Open the settings")
        resize(1050, 900)
        then(() => {
            root.settings()
            const w = settingsDialog.configViewItem
            if (w && w.x !== undefined) { w.x = 1050; w.y = 0; w.width = 550; w.height = 900 }
        }, 2300)
        step("پنهان کردن مناسبت‌های فرهنگی", "Hide cultural occasions")
        then(() => root.act("setPref", { key: "occasions", value: false }), 300)
        then(() => expect(root.v.list.every(x => x.event), "hide cultural occasions"))
        hold(2000)
        step("نشان دادن دوباره‌ی مناسبت‌ها", "Show the occasions again")
        then(() => root.act("setPref", { key: "occasions", value: true }))
        hold()
        step("نام ماه‌های افغانستان: حمل، ثور، جوزا", "Afghan month names: Hamal, Sawr, Jawza")
        then(() => { root.act("setPref", { key: "monthNames", value: "afghan" }); root.act("setCal", "persian") }, 300)
        then(() => expect(root.v.monthNames[8] === (fa ? "قوس" : "Qaws") && root.v.monthNames[0] === (fa ? "حمل" : "Hamal"), "Afghan month names"))
        hold(2000)
        step("برگشت به نام ماه‌های ایران", "Back to the Iranian month names")
        then(() => { root.act("setPref", { key: "monthNames", value: "iranian" }); root.act("setCal", fa ? "persian" : "gregorian") })
        hold()
        step("شروع هفته از دوشنبه", "Week starts on Saturday")
        then(() => root.act("setPref", { key: "weekStart", value: fa ? "monday" : "saturday" }), 300)
        then(() => expect(root.v.weekdays[0].long === (fa ? "دوشنبه" : "Saturday"), "week start changed"))
        hold(2000)
        step("برگشت به شنبه", "Back to Monday")
        then(() => root.act("setPref", { key: "weekStart", value: fa ? "saturday" : "monday" }))
        hold()
        step("زبان: انگلیسی", "Language: Persian")
        then(() => root.act("setPref", { key: "lang", value: fa ? "en" : "fa" }), 300)
        then(() => expect(root.v.lang === (fa ? "en" : "fa"), "switch the language"))
        hold(2500)
        step("زبان: برگشت به فارسی", "Language: back to English")
        then(() => root.act("setPref", { key: "lang", value: lang }), 300)
        then(() => expect(root.v.lang === lang, "switch the language back"))
        hold(2000)
        then(() => settingsDialog.configViewItem && settingsDialog.configViewItem.close(), 600)
        resize(1400, 900)
        // the tour, step by step, each captioned with its own title
        const tourCap = () => log("step " + (tour.running ? tour.step.title + (capLang === "fa" ? "، " : ", ") + tour.step.count : capLang === "fa" ? "پایان راهنما" : "The tour ends"))
        then(() => { tour.begin(); tourCap() }, 2300)
        for (let k = 0; k < 13; k++) then(() => { tour.go(1); tourCap() }, 2300)
        then(() => expect(!tour.running, "tour runs to the end"))
        step("پنجره‌ی باریک: تقویم و تاریخ‌ها زیر هم", "Narrow window: everything in one column")
        resize(440, 900)
        hold(2200)
        step("پنجره‌ی پهن: سه ستون", "Wide window: three panes")
        resize(1600, 900)
        hold(2500)
    }

    // ---- what a restart must keep (tests/restart.sh) ----
    // Everything the user entered or chose, as the app shows it now.
    function kept() {
        const events = JSON.parse(Backend.export_info()).events.map(e => {
            const x = JSON.parse(Backend.editor(e.id))
            return { id: x.id, title: x.title, cal: x.cal, m: x.m, d: x.d, y: x.y, alarm: x.alarm, note: x.note }
        })
        return JSON.stringify({ prefs: root.v.prefs, cal: root.v.cal, pins: root.v.pins.map(p => p.iso), events: events, state: root.v.state })
    }
    function pick(combo, value) {
        then(() => {
            const c = find(combo)
            if (!c) { fail("no " + combo); return }
            c.currentIndex = c.indexOfValue(value)
            c.activated(c.currentIndex)
        }, 400)
    }
    function setChecked(name, on) {
        then(() => { const c = find(name); if (!c) { fail("no " + name); return } if (c.checked !== on) { c.toggle(); c.toggled() } }, 400)
    }
    // The settings are a window of their own.
    function inSettings(fn) {
        then(() => root.settings(), 900)
        then(() => { scope = settingsDialog.configViewItem ? settingsDialog.configViewItem.contentItem : null; if (!scope) fail("no settings window") })
        fn()
        then(() => { scope = null; settingsDialog.configViewItem.close() }, 600)
    }
    function addEvent(title, year, note) {
        press("newBtn")
        then(() => { find("edTitle").text = title; find("edYear").text = year; find("edNote").text = note }, 400)
        press("edSave")
        then(() => expect(JSON.parse(Backend.export_info()).events.some(e => e.title === title), "add " + title), 400)
    }
    function pinDay(iso) {
        then(() => root.act("select", iso))
        press("pinBtn")
        then(() => expect(root.v.pins.some(p => p.iso === iso), "pin " + iso))
    }
    // The third pinned row, dragged by its handle to the top with the real pointer by the shell.
    function shellDrag() {
        then(() => {
            const row = n => find("pin-" + root.v.pins[n].iso), w = root.targets.pins.gripW / 2
            const x = root.v.rtl ? row(2).width - w : w
            const a = row(2).mapToGlobal(x, row(2).height / 2), b = row(0).mapToGlobal(x, 3)
            log("drag " + [a.x, a.y, b.x, b.y].map(Math.round).join(" "))
        }, 300)
    }
    function restart(run) {
        resize(1240, 760)
        if (run === 1) {
            // a first run, in English: change everything with the app's own controls, then close the window
            then(() => { expect(tour.running === false && !root.v.state.toured, "a first run"); tour.begin() })
            then(() => tour.end())
            then(() => expect(root.v.pins.length === 1 && root.v.pins[0].iso === "2026-12-19" && find("onePin").visible, "only today is pinned, with a line about pinning another date"))
            grab("restart-1-first-run")
            press("clearPins")
            for (const iso of ["2026-12-25", "2027-03-21", "2027-01-23", "2026-12-21"]) pinDay(iso)
            press("unpin-2027-01-23")
            shellDrag()
            waitFor(() => root.v.pins[0].iso === "2026-12-21", "drag the last pinned row to the top")
            addEvent("Sara’s birthday", "1371", "Cake")
            addEvent("Book club", "", "")
            addEvent("To delete", "", "")
            then(() => root.editEvent(JSON.parse(Backend.export_info()).events.find(e => e.title === "Book club").id), 400)
            then(() => { find("edTitle").text = "Reading club" }, 300)
            press("edSave")
            then(() => root.act("deleteEvent", JSON.parse(Backend.export_info()).events.find(e => e.title === "To delete").id))
            press("cal-persian")
            inSettings(() => {
                pick("prefWeek", "sunday")
                setChecked("prefNamesAf", true)
                setChecked("prefOccasions", false)
                pick("prefLang", "fa")
            })
            // the divider, dragged with the real pointer by the shell
            then(() => { const side = find("c-side"), p = side.mapToGlobal(root.v.rtl ? side.width : 0, side.height / 2); log("drag " + [p.x, p.y, p.x + 60, p.y].map(Math.round).join(" ")) }, 0)
            waitFor(() => root.v.state.side > 0, "drag the divider")
            then(() => {
                const v = root.v
                expect(v.pins.map(p => p.iso).join() === "2026-12-21,2026-12-25,2027-03-21", "three pinned dates, the last one moved first")
                expect(v.lang === "fa" && v.prefs.weekStart === "sunday" && v.prefs.monthNames === "afghan" && !v.prefs.occasions && v.cal === "persian", "every setting changed")
            })
            grab("restart-1-before")
            then(() => log("kept " + kept()))
            then(() => { log("closing"); root.close(); return "hold" })
        } else if (run === 2) {
            // after a normal close: all there; then empty the table, change again, and be killed
            then(() => log("found " + kept()), 600)
            then(() => expect(!tour.running, "the tour does not start again"))
            grab("restart-2-after-close")
            press("clearPins")
            then(() => root.act("deleteEvent", JSON.parse(Backend.export_info()).events.find(e => e.title === "Reading club").id))
            inSettings(() => { setChecked("prefOccasions", true); pick("prefWeek", "monday"); setChecked("prefNamesIr", true) })
            press("cal-gregorian")
            then(() => { log("kept " + kept()); log("kill"); return "hold" })
        } else if (run === 3) {
            // after a kill: the emptied table stays empty; pin one day and be killed at once
            then(() => log("found " + kept()), 600)
            then(() => expect(root.v.pins.length === 0, "an emptied table stays empty"))
            grab("restart-3-after-kill")
            then(() => { root.act("select", "2026-12-25"); find("pinBtn").click(); log("kept " + kept()); log("kill"); return "hold" })
        } else if (run === 4) {
            // after a kill: the pinned day is there; pin two more, drag the last to the top, be killed
            then(() => log("found " + kept()), 600)
            grab("restart-4-after-kill")
            pinDay("2027-01-23")
            pinDay("2027-03-21")
            then(() => expect(root.v.pins.map(p => p.iso).join() === "2026-12-25,2027-01-23,2027-03-21", "three pinned dates before dragging"), 300)
            shellDrag()
            waitFor(() => root.v.pins[0].iso === "2027-03-21", "drag the last pinned row to the top, then be killed")
            grab("restart-4-dragged")
            then(() => { log("kept " + kept()); log("kill"); return "hold" })
        } else {
            then(() => log("found " + kept()), 600)
            then(() => expect(root.v.pins.map(p => p.iso).join() === "2027-03-21,2026-12-25,2027-01-23", "the dragged order is there after the kill"))
            grab("restart-5-after-drag-and-kill")
        }
    }

    // ---- the Plasma applet ----
    property var harness: null
    function fitWindow() {
        then(() => {
            const f = harness.frame
            root.width = Math.max(f.x + f.width, harness.pages.x + harness.pages.width) + 8
            root.height = f.y + f.height + 8
        }, 600)
    }
    function frameSize(wGu, hGu) {
        // Plasma never makes the applet smaller than its minimum size.
        then(() => {
            const pad = 2 * Kirigami.Units.largeSpacing, v = harness.view
            v.onDesktop = wGu < 30
            harness.frame.width = Math.max(Kirigami.Units.gridUnit * wGu, v.minWidth + pad)
            harness.frame.height = Math.max(Kirigami.Units.gridUnit * hGu, v.minHeight + pad)
        }, 100)
        fitWindow()
    }
    function appletShows(lang) {
        const fa = lang === "fa"
        waitFor(() => harness.svc.lang === lang && harness.view.coming.length > 2 && harness.view.coming.some(e => e.title === (fa ? "تولد سارا" : "Sara’s birthday")) && !harness.view.coming.some(e => e.sample) && harness.svc.today && harness.svc.today.day === (fa ? "۲۸" : "28")
                && harness.view.grid && harness.view.grid.monthName === (fa ? "آذر" : "Azar"),
                lang + ": the applet shows today, the month and what is coming up")
        then(() => {}, 700) // painted, before a film or a picture begins
    }
    // On panels along an edge and at the side: both parts whole and inside, the month only where it can be read.
    function panelDates(lang, month, day) {
        for (const name of ["panel-16", "panel-24", "panel-32", "panel-36", "panel-44", "panel-64", "side-24", "side-44", "side-64"]) {
            const p = find(name), kid = n => Array.from(p.children).find(c => c.objectName === n), m = kid("panelMonth"), d = kid("panelDay"), at = lang + ": " + name + " with " + month
            expect(d.text === day && m.text === month && m.visible === (p.monthPx >= 8), at)
            for (const t of m.visible ? [m, d] : [d])
                if (t.x < -0.5 || t.x + t.width > p.width + 0.5 || t.contentWidth > t.width + 0.5) fail(at + ": '" + t.text + "' does not fit")
        }
        expect(find("panel-32").showMonth && !find("panel-24").showMonth, lang + ": the month from 32 px")
    }
    // `filmed`: at human speed for the video, in one language (filmLang) and without the width checks.
    function plasmoid(filmed, filmLang, handover) {
        then(() => {
            const c = Qt.createComponent("file://" + appletDir + "/tests/Harness.qml")
            if (c.status !== Component.Ready) { fail("applet harness: " + c.errorString()); return }
            harness = c.createObject(QQC2.Overlay.overlay.parent, { z: 1500 })
            harness.width = Qt.binding(() => root.width)
            harness.height = Qt.binding(() => root.height)
            scope = harness
        })
        const v = () => harness.view
        const shows = (date, other) => find("heading").text === date && find("headOther").text === other // in the popup
        if (filmed) capLang = filmLang
        for (const lang of filmed ? [filmLang] : ["fa", "en"]) {
            const fa = lang === "fa"
            seed(lang)
            frameSize(34, 23)
            appletShows(lang)
            // The film starts at its first caption, once the applet shows the film's language.
            if (filmed) {
                step("ابزارک پلاسما در قاب آزمایشی", "The Plasma applet in a test frame")
                hold(3000)
            }
            step("روی پنل: ماه شمسی بالای روز، و در پنل‌های باریک فقط روز", "On the panel: the Persian month over the day, and on thin panels the day alone")
            then(() => expect(shows(fa ? "شنبه ۲۸ آذر ۱۴۰۵" : "Saturday 28 Azar 1405", fa ? "۱۹ دسامبر ۲۰۲۶" : "December 19, 2026"), lang + ": today in both calendars"))
            then(() => panelDates(lang, fa ? "آذر" : "Azar", fa ? "۲۸" : "28"))
            grab(lang + "-applet-icons", () => harness.pages)
            grab(lang + "-applet-popup")
            if (!filmed) { // the widest date
                then(() => { harness.month = fa ? "اردیبهشت" : "Ordibehesht"; harness.day = fa ? "۳۱" : "31" }, 200)
                then(() => panelDates(lang, harness.month, harness.day))
                grab(lang + "-applet-icons-long", () => harness.pages)
                then(() => { harness.month = Qt.binding(() => harness.svc.today.month); harness.day = Qt.binding(() => harness.svc.today.day) })
            }
            if (filmed) hold(1800)
            step("انتخاب فروردین از جدول ماه‌ها، سه در چهار", "Pick Farvardin from the 3×4 month grid")
            press("monthBtn")
            then(() => check(lang + " applet month grid", find("month-1").parent))
            grab(lang + "-applet-month")
            if (filmed) hold(800)
            press("month-1")
            waitFor(() => v().grid.month === 1 && v().grid.calendar === "persian", lang + ": pick Farvardin from the 3×4 grid")
            if (filmed) hold()
            step("ماه بعد", "Next month")
            press("nextBtn")
            waitFor(() => v().grid.month === 2, lang + ": next month")
            if (filmed) hold()
            step("دو ماه قبل، به سال ۱۴۰۴", "Two months back, into 1404")
            press("prevBtn")
            press("prevBtn")
            waitFor(() => v().grid.month === 12 && v().grid.year === 1404, lang + ": previous month across the year")
            if (filmed) hold()
            step("برگشت به ماه امروز", "Back to today's month")
            press("todayBtn")
            waitFor(() => v().grid.month === 9 && v().grid.year === 1405, lang + ": back to today's month")
            if (filmed) hold()
            step("انتخاب سال بعد از فهرست سال‌ها", "Pick next year from the year list")
            press("yearBox")
            then(() => { const y = find("yearBox"); y.popup.close(); y.activated(61) })
            waitFor(() => v().grid.month === 9 && v().grid.year === 1406, lang + ": pick next year from the year list")
            if (filmed) hold()
            press("todayBtn")
            step("زدن روی ۳۰ آذر: تاریخش در هر دو تقویم", "Tap 30 Azar: its date in both calendars")
            press("day-2026-12-21")
            waitFor(() => shows(fa ? "دوشنبه ۳۰ آذر ۱۴۰۵" : "Monday 30 Azar 1405", fa ? "۲۱ دسامبر ۲۰۲۶" : "December 21, 2026"), lang + ": a tapped day in both calendars")
            grab(lang + "-applet-day")
            if (filmed) hold()
            step("ماه میلادی همان روز؛ هر دو تاریخ می‌مانند", "The day's Gregorian month; both dates stay")
            press("cal-gregorian")
            waitFor(() => v().grid.calendar === "gregorian" && v().grid.month === 12 && v().grid.year === 2026, lang + ": Gregorian month of the tapped day")
            then(() => expect(shows(fa ? "دوشنبه ۳۰ آذر ۱۴۰۵" : "Monday 30 Azar 1405", fa ? "۲۱ دسامبر ۲۰۲۶" : "December 21, 2026"), lang + ": both dates stay in the Gregorian month"))
            grab(lang + "-applet-gregorian")
            if (filmed) hold()
            step("زدن روی ۲۵ دسامبر: ۴ دی و ۲۵ دسامبر", "Tap December 25: 4 Dey and December 25")
            press("day-2026-12-25")
            waitFor(() => shows(fa ? "جمعه ۴ دی ۱۴۰۵" : "Friday 4 Dey 1405", fa ? "۲۵ دسامبر ۲۰۲۶" : "December 25, 2026"), lang + ": a day tapped in the Gregorian month, in both calendars")
            if (filmed) hold()
            step("برگشت به شمسی، روی ماه همان روز", "Back to Persian, on that day's month")
            press("cal-persian")
            waitFor(() => v().grid.calendar === "persian" && v().grid.month === 10 && v().grid.year === 1405, lang + ": back to Persian on the tapped day's month")
            if (filmed) hold()
            press("todayBtn")
            frameSize(18, 28)
            step("ابزارک روی میز کار", "The widget on the desktop")
            grab(lang + "-applet-desktop")
            if (filmed) hold(2000)
        }
        // Width checks: from the narrowest the applet allows to a wide desktop widget.
        for (const lang of filmed ? [] : ["fa", "en"]) {
            seed(lang)
            appletShows(lang)
            // on the date that takes the most room
            then(() => { harness.view.locate("2026-05-21"); harness.view.select("2026-05-21") }, 400)
            waitFor(() => harness.view.other === (lang === "fa" ? "۲۱ مه ۲۰۲۶" : "May 21, 2026") && find("day-2026-05-21").picked, lang + ": 31 Ordibehesht in both calendars, marked in the month")
            for (const [w, h] of [[18, 26], [22, 26], [26, 28], [29, 24], [30, 23], [34, 23], [40, 26], [50, 30]]) {
                frameSize(w, h)
                then(() => {
                    check(lang + " applet " + w + "x" + h + " gu", harness.frame)
                    const whole = find("comingList").contentItem.children.filter(r => r.modelData && r.opacity > 0).length
                    if (whole < 2) fail(lang + " applet " + w + "x" + h + " gu: only " + whole + " coming events")
                }, 50)
                grab("applet-sweep-" + lang + "-" + w + "x" + h, () => harness.frame)
            }
        }
        // Its buttons start the app; a running app takes the request instead (start.cpp). In the
        // video the applet steps aside while the app's window shows the result.
        step("«رویداد سالانه‌ی تازه» در ابزارک، ویرایشگر برنامه را باز می‌کند", "New Yearly Event in the applet opens the app's editor")
        frameSize(34, 23)
        press("todayBtn")
        press("newBtn")
        // the app has another day selected: the editor must take the applet's day
        waitFor(() => eventDialog.visible && eventDialog.ed.m === 9 && eventDialog.ed.d === 28, "New Yearly Event in the applet opens the app's editor on the applet's day")
        if (filmed) then(() => { harness.visible = false }, 2500)
        then(() => { eventDialog.close(); harness.visible = true }, 600)
        step("«باز کردن گاه‌شمار» برنامه را روی روز انتخاب‌شده باز می‌کند", "Open Gahshomar shows the picked day in the app")
        press("day-2026-12-25")
        press("openBtn")
        waitFor(() => root.v.sel.iso === "2026-12-25", "Open Gahshomar shows the tapped day in the app")
        if (filmed) then(() => { harness.visible = false }, 2500)
        then(() => { harness.visible = true })
        step("دکمه‌ی تنظیمات ابزارک، تنظیمات برنامه را باز می‌کند", "The applet's settings button opens the app's settings")
        press("settingsBtn")
        waitFor(() => settingsDialog.configViewItem && settingsDialog.configViewItem.visible, "the applet's settings button opens the app's settings")
        if (filmed) then(() => {
            const w = settingsDialog.configViewItem
            if (w.x !== undefined) { w.x = 20; w.y = 60; w.width = 600; w.height = 560; w.raise() }
        }, 2500)
        then(() => settingsDialog.configViewItem.close(), 600)
        // tests/plasma-film.sh opens KRunner on "handover", over the applet (lowered so KRunner
        // shows on top), so no frame is empty.
        if (handover) { then(() => { log("handover"); root.lower() }, 300); hold(8000) }
    }

    // Types into a field one letter at a time, for the video.
    Timer {
        id: typing
        property var target
        property string text
        property int k: 0
        interval: 120; repeat: true
        onTriggered: { if (!target || k >= text.length) { stop(); k = 0; return } target.text += text[k++] }
    }
}
