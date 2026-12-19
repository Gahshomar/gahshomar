// The UI test driver, off unless GAHSHOMAR_DRIVE is set ("<script>:<output dir>"):
//  - shots: screenshots of every screen and dialog, Persian and English (CI runs it once per
//    colour scheme and text size);
//  - sweep: resizes the window from phone width to wide desktop and fails on controls that
//    overlap, run off the window, or cut a date short; saves a picture of each width;
//  - flows: plays the key flows at human speed with a visible pointer, for the CI video, and
//    checks each step's effect.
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
    property bool slow: script === "flows"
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
        log("start " + script + " -> " + out)
        if (script === "shots") shots()
        else if (script === "sweep") sweep()
        else if (script === "flows") flows()
        else { fail("unknown script " + script) }
        then(() => { log("done, failures: " + failures); Qt.exit(failures ? 1 : 0) })
        next()
    }

    // ---- the step queue ----
    function then(fn, wait) { queue.push({ fn: fn, wait: wait === undefined ? (slow ? 700 : 250) : wait }) }
    function next() {
        if (!queue.length) return
        const s = queue.shift()
        try { s.fn() } catch (e) { fail("step threw: " + e + " " + (e.stack || "")) }
        tick.interval = s.wait
        tick.start()
    }
    Timer { id: tick; onTriggered: drv.next() }

    // ---- finding and pressing things ----
    function find(name, from) {
        const start = from || QQC2.Overlay.overlay.parent
        const stack = [start]
        while (stack.length) {
            const it = stack.pop()
            if (!it) continue
            if (it.objectName === name && it.visible !== false) return it
            const kids = it.children || []
            for (let i = kids.length - 1; i >= 0; i--) stack.push(kids[i])
            if (it.contentItem && it.contentItem !== it && kids.indexOf(it.contentItem) < 0) stack.push(it.contentItem)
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
        Behavior on x { NumberAnimation { duration: 380; easing.type: Easing.InOutQuad } }
        Behavior on y { NumberAnimation { duration: 380; easing.type: Easing.InOutQuad } }
        Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: "transparent"; border.color: "#3daee9"; border.width: 2; z: -1 }
    }

    function grab(name, item) {
        then(() => {
            const target = item ? item() : QQC2.Overlay.overlay.parent
            if (!target) { fail("nothing to grab for " + name); return }
            target.grabToImage(r => { if (!r.saveToFile(drv.out + "/" + name + ".png")) drv.fail("could not save " + name) })
        }, 400)
    }
    function resize(w, h) { then(() => { root.width = w; root.height = h }, 600) }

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

    // ---- scripts ----
    function shots() {
        for (const lang of ["fa", "en"]) {
            seed(lang)
            resize(1240, 720)
            grab(lang + "-main")
            press("monthBtn")
            grab(lang + "-month-popup")
            then(() => root.closePopups())
            press("yearBox")
            grab(lang + "-year-popup")
            then(() => root.closePopups())
            then(() => { const ev = JSON.parse(Backend.export_info()).events[0]; root.editEvent(ev.id) }, 600)
            grab(lang + "-editor")
            then(() => eventDialog.close())
            then(() => root.newEvent(), 600)
            grab(lang + "-editor-new")
            then(() => eventDialog.close())
            then(() => root.exportIcs(), 600)
            grab(lang + "-export")
            then(() => exportDialog.close())
            then(() => root.settings(), 900)
            grab(lang + "-settings-general", () => settingsDialog.configViewItem ? settingsDialog.configViewItem.contentItem.children[0] : null)
            then(() => settingsDialog.configViewItem.close(), 300)
            then(() => settingsDialog.openDialog("events"), 900)
            grab(lang + "-settings-events", () => settingsDialog.configViewItem ? settingsDialog.configViewItem.contentItem.children[0] : null)
            then(() => settingsDialog.configViewItem.close(), 300)
            then(() => { tour.begin(); tour.i = 7 }, 500)
            grab(lang + "-tour")
            then(() => { tour.running = false })
            resize(1600, 820)
            grab(lang + "-wide")
            resize(440, 900)
            grab(lang + "-narrow")
            then(() => { root.act("clearPins") })
            resize(1240, 720)
            grab(lang + "-nopins")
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
    // Dates and the month must never be cut short.
    readonly property var keep: ["pinMain", "pinOther", "pinOther2", "selLong", "selWday", "wdHead", "monthBtn"]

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
            if (it.truncated && (keep.indexOf(it.objectName) >= 0 || keep.indexOf(it.parent && it.parent.objectName) >= 0)) {
                fail(tag + ": cut short: '" + it.text + "'"); n++
            }
            const r = rectOf(it)
            if (r.x < -1 || r.x + r.width > W + 1) { fail(tag + ": runs off the window: '" + it.text + "'"); n++ }
        }
        // 2. controls side by side in one row or flow must not overlap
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
        if (!n) log("ok " + tag + " (" + texts + " texts)")
    }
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
        const sizes = [[360, 740], [412, 900], [600, 960], [768, 1024], [834, 1112], [1024, 768], [1180, 820], [1280, 800], [1366, 768], [1440, 900], [1600, 900], [1920, 1080]]
        for (const lang of ["fa", "en"]) {
            seed(lang)
            for (const [w, h] of sizes) {
                resize(w, h)
                then(() => check(lang + " " + w + "x" + h), 50)
                grab("sweep-" + lang + "-" + w + "x" + h)
            }
        }
    }

    function flows() {
        seed("fa")
        resize(1240, 720)
        then(() => root.act("select", "2026-12-18"))
        // switch calendar both ways
        press("cal-gregorian")
        then(() => expect(root.v.cal === "gregorian", "switch to Gregorian"))
        press("cal-persian")
        then(() => expect(root.v.cal === "persian", "switch to Persian"))
        // month grid, year, arrows, today
        press("monthBtn")
        press("month-1")
        then(() => expect(root.v.month.num === 1, "pick Farvardin from the 3×4 grid"))
        press("nextBtn")
        then(() => expect(root.v.month.num === 2, "next month"))
        press("prevBtn")
        press("prevBtn")
        then(() => expect(root.v.month.num === 12, "previous month twice"))
        press("c-todayEnd")
        then(() => expect(root.v.month.isToday && root.v.sel.isToday, "back to today"))
        // pick a day and pin it, then unpin it
        press("day-2026-12-25")
        then(() => expect(root.v.sel.iso === "2026-12-25", "select a day"))
        press("pinBtn")
        then(() => expect(root.v.pins.some(p => p.iso === "2026-12-25"), "pin the day"))
        then(() => root.act("movePin", { from: root.v.pins.length - 1, to: 0 }))
        then(() => expect(root.v.pins[0].iso === "2026-12-25", "move the pinned row to the top"))
        press("unpin-2026-12-25")
        then(() => expect(!root.v.pins.some(p => p.iso === "2026-12-25"), "unpin from the table"))
        press("altDate")
        then(() => expect(root.v.cal === "gregorian", "click the other calendar's date to switch"))
        press("cal-persian")
        // new event
        press("newBtn")
        then(() => { const f = find("edTitle"); if (f) { f.text = ""; typing.target = f; typing.text = "تولد آرش"; typing.start() } }, 1800)
        then(() => { const y = find("edYear"); if (y) y.text = "1398" }, 900)
        press("edSave")
        then(() => expect(JSON.parse(Backend.export_info()).events.some(e => e.title === "تولد آرش"), "save a new yearly event"))
        // edit it from the list
        then(() => { const e = JSON.parse(Backend.export_info()).events.find(e => e.title === "تولد آرش"); root.editEvent(e.id) }, 1200)
        then(() => eventDialog.close(), 900)
        // export
        press("expBtn")
        then(() => expect(find("xSum") && find("xSum").text !== "", "export summary shown"), 1500)
        then(() => exportDialog.close())
        // settings: every one, with its effect
        then(() => root.settings(), 1200)
        then(() => root.act("setPref", { key: "occasions", value: false }), 900)
        then(() => expect(root.v.list.every(x => x.event), "hide cultural occasions"))
        then(() => root.act("setPref", { key: "occasions", value: true }), 900)
        then(() => root.act("setPref", { key: "monthNames", value: "afghan" }), 900)
        then(() => expect(root.v.month.name === "قوس", "Afghan month names"))
        then(() => root.act("setPref", { key: "monthNames", value: "iranian" }), 900)
        then(() => root.act("setPref", { key: "weekStart", value: "monday" }), 900)
        then(() => expect(root.v.weekdays[0].long === "دوشنبه", "week starts on Monday"))
        then(() => root.act("setPref", { key: "weekStart", value: "saturday" }), 900)
        then(() => root.act("setPref", { key: "lang", value: "en" }), 1200)
        then(() => expect(root.v.lang === "en" && root.v.rtl === false, "switch to English"))
        then(() => root.act("setPref", { key: "lang", value: "fa" }), 1200)
        then(() => settingsDialog.configViewItem && settingsDialog.configViewItem.close(), 900)
        // the tour, step by step
        then(() => tour.begin(), 1200)
        for (let k = 0; k < 13; k++) then(() => tour.go(1), 1300)
        then(() => expect(!tour.running, "tour runs to the end"))
        // narrow and wide layouts
        resize(440, 860)
        then(() => {}, 1500)
        resize(1600, 860)
        then(() => {}, 1500)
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
