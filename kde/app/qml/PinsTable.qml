// Pinned dates: a table in the user's own order, both calendars on every row, the day's
// first event, and the days from the row above. Drag a row by its grip (or Alt+Up/Down on the
// focused row) to reorder; click a row to select its day. Narrow tables merge the two date
// columns into one, whose header names both calendars; neither date is ever dropped, and when
// there is no room for the events column the event goes under the dates.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.Page {
    id: tbl
    objectName: "c-pins"
    // Narrow layout: part of one long scrolling page.
    property bool embedded: false
    readonly property var v: root.v
    readonly property var pins: v.pins
    // The rows are updated in place, so the list keeps its scroll position when a row is
    // selected, moved or removed (a new JS array as the model would scroll it back to the top).
    ListModel { id: pinRows }
    function syncRows() {
        for (let i = 0; i < pins.length; i++) {
            const j = JSON.stringify(pins[i])
            if (i < pinRows.count) { if (pinRows.get(i).j !== j) pinRows.set(i, { j: j }) }
            else pinRows.append({ j: j })
        }
        while (pinRows.count > pins.length) pinRows.remove(pinRows.count - 1)
    }
    onPinsChanged: syncRows()
    // The place where the row would sit closest to y (the middle of the row, in the list's content).
    function nearestPlace(from, y) {
        const own = list.itemAtIndex(from).height
        let best = from, off = Infinity, top = 0
        for (let i = 0, k = 0; i < list.count; i++, k++) {
            if (k === from) k++ // the other rows, in order
            const d = Math.abs(top + own / 2 - y)
            if (d < off) { off = d; best = i }
            const next = list.itemAtIndex(k)
            top += next ? next.height : own
        }
        return best
    }
    // The row itself moves first, so it keeps its focus and a drag goes on; saving the new order
    // then only refreshes the day counts.
    function movePin(from, to) {
        if (from === to) return
        pinRows.move(from, to, 1)
        root.act("movePin", { from: from, to: to })
    }
    // Columns are sized to their longest text; when the dates do not fit side by side they
    // stack in one column, then the weekday goes, then the events. Dates are never cut.
    // The rows leave room for the scroll bar when it shows (on the left in Persian).
    readonly property real w: list.width - list.barW
    // Which columns show and how rows wrap is decided as if the scroll bar always showed:
    // row heights decide whether it shows, so asking for it here would loop.
    readonly property real fitW: list.width - (embedded ? 0 : vbar.implicitWidth)
    readonly property real pad: Kirigami.Units.smallSpacing * 2 + 2
    FontMetrics { id: fm; font: Kirigami.Theme.defaultFont }
    FontMetrics { id: fmb; font.family: Kirigami.Theme.defaultFont.family; font.pointSize: Kirigami.Theme.defaultFont.pointSize; font.weight: Font.DemiBold }
    function widest(m, key) { let x = 0; for (const p of pins) x = Math.max(x, m.advanceWidth(p[key])); return Math.ceil(x) + pad }
    // Each column is wide enough for its heading too, also when every value is short.
    FontMetrics { id: fms; font: Kirigami.Theme.smallFont }
    function headW(text) { return Math.ceil(fms.advanceWidth(text)) + pad }
    readonly property real wdNeed: Math.max(widest(fm, "wd"), headW(root.t("wdCol")))
    readonly property real mainNeed: Math.max(widest(fmb, "main"), headW(root.v.pinHead.main))
    readonly property real otherNeed: Math.max(widest(fm, "other"), headW(root.v.pinHead.other))
    readonly property real gapNeed: Math.max(widest(fm, "gap"), headW(root.t("gap")), Kirigami.Units.gridUnit * 3)
    // Fit ordinary names in two lines. A very long title must not hide the entire column.
    readonly property real evNeed: widest(fm, "ev") + 8 + Kirigami.Units.smallSpacing * 3
    readonly property real wordNeed: { let x = 0; for (const p of pins) for (const word of p.ev.split(" ")) x = Math.max(x, fm.advanceWidth(word)); return Math.ceil(x) + 8 + Kirigami.Units.smallSpacing * 3 + pad }
    // The narrowest width that still fits each name in two lines: the best place to break it.
    readonly property real twoLineNeed: {
        let x = 0
        for (const p of pins) {
            const words = p.ev.split(" ")
            let best = fm.advanceWidth(p.ev)
            for (let i = 1; i < words.length; i++)
                best = Math.min(best, Math.max(fm.advanceWidth(words.slice(0, i).join(" ")), fm.advanceWidth(words.slice(i).join(" "))))
            x = Math.max(x, best)
        }
        return Math.ceil(x) + 8 + Kirigami.Units.smallSpacing * 3 + pad + 2
    }
    readonly property real evMin: Math.max(Kirigami.Units.gridUnit * 5, Math.min(evNeed, Math.max(Math.min(twoLineNeed, Kirigami.Units.gridUnit * 14), wordNeed)))
    readonly property real gripW: Kirigami.Units.gridUnit * 1.6
    readonly property real xW: Kirigami.Units.gridUnit * 1.9
    // The narrowest tables put the day count under the dates too.
    readonly property bool gapUnder: gripW + xW + gapNeed + Math.max(mainNeed, otherNeed) > fitW
    readonly property real fixed: gripW + xW + (gapUnder ? 0 : gapNeed)
    readonly property bool merged: fixed + wdNeed + mainNeed + otherNeed + evMin > fitW
    readonly property real dateNeed: Math.max(mainNeed, otherNeed, headW(root.v.pinHead.both))
    readonly property bool showWd: !merged || fixed + wdNeed + dateNeed + evMin <= fitW
    readonly property bool showEv: fixed + dateNeed + evMin <= fitW
    // Event names that do not fit their column wrap onto a second line rather than being cut.
    readonly property bool evWraps: showEv && colW(3, fitW) < evNeed
    // With no room for an events column, the event goes on a line of its own under the dates.
    readonly property bool evUnder: !showEv && pins.some(p => p.ev !== "")
    // ...in two lines when a name is wider than the dates column.
    readonly property bool evUnderWraps: evUnder && evNeed - pad > colW(1, fitW)
    readonly property int lines: 1 + (merged || evWraps ? 1 : 0) + (gapUnder ? 1 : 0) + (evUnder ? 1 : 0) + (evUnderWraps ? 1 : 0)
    // One line of the table's own text: Persian lines are taller than the Latin font's metrics.
    Text { id: lineProbe; visible: false; font: Kirigami.Theme.defaultFont; text: tbl.pins.map(p => p.main + p.other + p.ev).join(" ") || "x" }
    readonly property real lineH: Math.max(fm.height, lineProbe.implicitHeight)
    readonly property real rowH: lines > 1 ? lineH * lines + Kirigami.Units.smallSpacing * 3 : Math.max(lineH + Kirigami.Units.smallSpacing * 3, Kirigami.Units.gridUnit * 1.8)
    // The room an event name has, not counting its dot. A name that needs more lines than the
    // others makes its own row taller: names are never cut.
    readonly property real evTextW: Math.max(1, colW(showEv ? 3 : 1, fitW) - 8 - Kirigami.Units.smallSpacing * 4)
    readonly property int dateLines: 1 + (merged ? 1 : 0) + (gapUnder ? 1 : 0)
    // Widths of: weekday, main date (both dates when merged), other date, events, gap.
    // Spare room goes to the events column, or spreads over the dates when it is hidden.
    function colW(i, width) {
        const wd = showWd ? wdNeed : 0, d1 = merged ? dateNeed : mainNeed, d2 = merged ? 0 : otherNeed
        const spare = Math.max(0, (width === undefined ? w : width) - fixed - wd - d1 - d2 - (showEv ? evMin : 0))
        // With room to spare, the columns before the events stand further apart.
        const air = showEv ? Math.min(Kirigami.Units.gridUnit * 1.5, spare / 6) : 0
        return [wd + (wd ? air : 0), d1 + (showEv ? air : spare), d2 + (d2 ? air : 0), showEv ? evMin + spare - air * (1 + (wd ? 1 : 0) + (d2 ? 1 : 0)) : 0, gapUnder ? 0 : gapNeed][i]
    }
    readonly property var parts: [showWd ? 1 : 0, 1, merged ? 0 : 1, showEv ? 1 : 0, gapUnder ? 0 : 1]

    implicitHeight: embedded ? header.implicitHeight + (pins.length ? list.contentHeight + headRow.height : noPins.implicitHeight + Kirigami.Units.gridUnit * 2) + Kirigami.Units.largeSpacing * 2 : 0
    Component.onCompleted: { syncRows(); root.register("pins", tbl) }

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    background: Rectangle { color: Kirigami.Theme.backgroundColor }
    readonly property real side: Kirigami.Units.largeSpacing

    header: Item {
        implicitHeight: headLine.implicitHeight + Kirigami.Units.largeSpacing
        RowLayout {
            id: headLine
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: tbl.side + Kirigami.Units.smallSpacing
            anchors.rightMargin: tbl.side
            Kirigami.Heading { id: pinsTitle; level: 3; font.weight: Font.DemiBold; text: root.t("pins"); elide: Text.ElideRight; Layout.fillWidth: true; objectName: "pinsTitle" }
            QQC2.ToolButton {
                objectName: "clearPins"
                // Keeps its height when hidden, so the page does not move with the first pinned date.
                opacity: tbl.pins.length > 0 ? 1 : 0
                enabled: opacity > 0
                text: root.t("clear")
                icon.name: display === QQC2.AbstractButton.IconOnly ? "edit-clear-all" : ""
                // Just an icon (its name as a tooltip) where the title and the text do not fit.
                display: pinsTitle.implicitWidth + fm.advanceWidth(text) + Kirigami.Units.gridUnit * 1.5 > headLine.width ? QQC2.AbstractButton.IconOnly : QQC2.AbstractButton.TextOnly
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: display === QQC2.AbstractButton.IconOnly && hovered
                onClicked: root.act("clearPins")
            }
        }
    }

    contentItem: Item {
        Item {
            id: frame
            anchors.fill: parent
            anchors.leftMargin: tbl.side
            anchors.rightMargin: tbl.side
            anchors.bottomMargin: Kirigami.Units.smallSpacing
            visible: tbl.pins.length > 0

            Row {
                id: headRow
                width: parent.width
                height: Kirigami.Units.gridUnit * 1.5
                Item { width: tbl.gripW; height: parent.height }
                Repeater {
                    model: [
                        { k: 0, t: root.t("wdCol") },
                        { k: 1, t: tbl.merged ? root.v.pinHead.both : root.v.pinHead.main },
                        { k: 2, t: root.v.pinHead.other },
                        { k: 3, t: root.t("evCol") },
                        { k: 4, t: root.t("gap") },
                    ]
                    QQC2.Label {
                        required property var modelData
                        objectName: "pinHead-" + modelData.k
                        visible: tbl.parts[modelData.k] > 0
                        width: visible ? tbl.colW(modelData.k) : 0
                        height: parent.height
                        text: modelData.t
                        font: Kirigami.Theme.smallFont
                        color: Kirigami.Theme.disabledTextColor
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: Kirigami.Units.smallSpacing; rightPadding: Kirigami.Units.smallSpacing
                    }
                }
            }
            ListView {
                id: list
                objectName: "pinList"
                anchors.top: headRow.bottom
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                clip: true
                interactive: !tbl.embedded
                model: pinRows
                // With a single date: how to go on.
                footer: Item {
                    width: ListView.view.width
                    visible: tbl.pins.length === 1
                    height: visible ? oneHint.implicitHeight : 0
                    QQC2.Label {
                        id: oneHint
                        objectName: "onePin"
                        width: parent.width
                        text: root.t("onePin")
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.disabledTextColor
                        padding: Kirigami.Units.largeSpacing
                    }
                }
                QQC2.ScrollBar.vertical: QQC2.ScrollBar { id: vbar }
                readonly property real barW: vbar.visible && vbar.size < 1 ? vbar.width : 0
                // The rows that make way slide, as in KDE's own lists.
                move: Transition { NumberAnimation { property: "y"; duration: Kirigami.Units.longDuration; easing.type: Easing.InOutCubic } }
                moveDisplaced: Transition { NumberAnimation { property: "y"; duration: Kirigami.Units.longDuration; easing.type: Easing.InOutCubic } }

                // The delegate keeps the row's place in the list while its child, the row, is dragged.
                delegate: Item {
                    id: slot
                    required property string j
                    required property int index
                    readonly property var modelData: JSON.parse(j)
                    width: ListView.view.width
                    height: Math.max(tbl.rowH, tbl.lineH * (tbl.evUnder ? tbl.dateLines + evLines : Math.max(tbl.dateLines, evLines)) + Kirigami.Units.smallSpacing * 3)
                    readonly property int evLines: modelData.ev === "" ? 0 : evProbe.lineCount
                    Text { id: evProbe; visible: false; text: slot.modelData.ev; font: Kirigami.Theme.defaultFont; wrapMode: Text.Wrap; width: tbl.evTextW }
                    Rectangle {
                        id: r
                        readonly property var modelData: slot.modelData
                        readonly property bool hovered: hover.hovered
                        objectName: "pin-" + modelData.iso
                        width: slot.width
                        height: slot.height
                        // Opaque, also when selected: a dragged row passes over the others.
                        radius: Kirigami.Units.cornerRadius
                        color: Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(Kirigami.Theme.highlightColor, modelData.sel ? 0.18 : hovered || grip.dragActive ? 0.1 : 0))
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Row
                        Accessible.name: modelData.main + ", " + modelData.other
                        Accessible.description: root.t("reorder")
                        Keys.onPressed: (e) => {
                            if (!(e.modifiers & Qt.AltModifier)) return
                            const to = e.key === Qt.Key_Up ? slot.index - 1 : e.key === Qt.Key_Down ? slot.index + 1 : -1
                            if (to < 0 || to >= tbl.pins.length) return
                            tbl.movePin(slot.index, to) // the focus moves along with the row
                            list.positionViewAtIndex(to, ListView.Contain)
                            e.accepted = true
                        }
                        HoverHandler { id: hover }
                        Rectangle { anchors.fill: parent; color: "transparent"; radius: parent.radius; border.color: Kirigami.Theme.focusColor; visible: r.activeFocus }
                        TapHandler { onTapped: { r.forceActiveFocus(); root.act("select", r.modelData.iso) } }

                        Row {
                            anchors.fill: parent
                            anchors.rightMargin: list.barW // mirrored to the left in Persian
                            // KDE's own drag handle: mouse and touch, scrolls at the edges, and Space
                            // starts moving with the arrow keys.
                            Kirigami.ListItemDragHandle {
                                id: grip
                                objectName: "grip-" + r.modelData.iso
                                width: tbl.gripW; height: parent.height
                                text: root.t("grip")
                                QQC2.ToolTip.text: root.t("gripKeys")
                                Accessible.description: reorderModeActive ? root.t("gripKeys") : root.t("gripSpace")
                                padding: 0
                                icon.width: Kirigami.Units.iconSizes.small
                                icon.height: Kirigami.Units.iconSizes.small
                                listItem: r
                                listView: list
                                onMoveRequested: (from, to) => tbl.movePin(from, to)
                                property bool dragged: false
                                onDragActiveChanged: if (dragActive) dragged = true
                                // After a quick start the row trails the pointer, and the handle does not
                                // look at the last bit of a flick: put the row where the pointer let go.
                                property real grabbedAt // the pointer, measured from the middle of the row
                                property real pointerY // and in the list
                                Item { // above the handle's own mouse area, which would keep the press to itself
                                    anchors.fill: parent
                                    PointHandler {
                                        onActiveChanged: if (active) grip.grabbedAt = grip.mapToItem(slot, point.position).y - slot.height / 2
                                        onPointChanged: if (active) grip.pointerY = list.mapFromItem(null, point.scenePosition).y
                                    }
                                }
                                onDropped: {
                                    if (dragged) {
                                        const half = r.height / 2
                                        const y = Math.max(half, Math.min(list.height - half, pointerY - grabbedAt))
                                        tbl.movePin(slot.index, tbl.nearestPlace(slot.index, y + list.contentY - list.originY))
                                    }
                                    dragged = false
                                }
                            }
                            QQC2.Label {
                                visible: tbl.parts[0] > 0
                                width: visible ? tbl.colW(0) : 0; height: parent.height
                                text: r.modelData.wd
                                elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
                                leftPadding: Kirigami.Units.smallSpacing; rightPadding: Kirigami.Units.smallSpacing
                            }
                            // the main date, with the other calendar's date under it when merged
                            Column {
                                objectName: "pinDates"
                                width: tbl.colW(1); anchors.verticalCenter: parent.verticalCenter
                                QQC2.Label {
                                    objectName: "pinMain"
                                    width: parent.width
                                    text: r.modelData.main; font.weight: Font.DemiBold
                                    elide: Text.ElideNone; wrapMode: Text.NoWrap
                                    leftPadding: Kirigami.Units.smallSpacing; rightPadding: Kirigami.Units.smallSpacing
                                }
                                QQC2.Label {
                                    objectName: "pinOther"
                                    visible: tbl.merged
                                    width: parent.width
                                    text: r.modelData.other
                                    color: Kirigami.Theme.disabledTextColor
                                    leftPadding: Kirigami.Units.smallSpacing; rightPadding: Kirigami.Units.smallSpacing
                                }
                                RowLayout {
                                    visible: tbl.evUnder && r.modelData.ev !== ""
                                    width: parent.width
                                    spacing: Kirigami.Units.smallSpacing
                                    Item { width: Kirigami.Units.smallSpacing - parent.spacing; height: 1 }
                                    Rectangle { visible: r.modelData.evColor !== ""; width: 8; height: 8; radius: 4; color: r.modelData.evColor || "transparent" }
                                    QQC2.Label { objectName: "pinEv"; text: r.modelData.ev; wrapMode: Text.Wrap; Layout.fillWidth: true; rightPadding: Kirigami.Units.smallSpacing }
                                }
                                QQC2.Label {
                                    visible: tbl.gapUnder && text !== ""
                                    width: parent.width
                                    text: r.modelData.gap
                                    font: Kirigami.Theme.smallFont
                                    color: Kirigami.Theme.disabledTextColor
                                    elide: Text.ElideRight
                                    leftPadding: Kirigami.Units.smallSpacing; rightPadding: Kirigami.Units.smallSpacing
                                }
                            }
                            QQC2.Label {
                                objectName: "pinOther2"
                                visible: !tbl.merged
                                width: visible ? tbl.colW(2) : 0; height: parent.height
                                text: r.modelData.other
                                verticalAlignment: Text.AlignVCenter
                                leftPadding: Kirigami.Units.smallSpacing; rightPadding: Kirigami.Units.smallSpacing
                            }
                            Item {
                                visible: tbl.parts[3] > 0
                                width: visible ? tbl.colW(3) : 0; height: parent.height
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Kirigami.Units.smallSpacing; anchors.rightMargin: Kirigami.Units.smallSpacing
                                    spacing: Kirigami.Units.smallSpacing
                                    Rectangle { visible: r.modelData.evColor !== ""; width: 8; height: 8; radius: 4; color: r.modelData.evColor || "transparent" }
                                    QQC2.Label { objectName: "pinEv"; text: r.modelData.ev; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                }
                            }
                            QQC2.Label {
                                visible: !tbl.gapUnder
                                width: visible ? tbl.colW(4) : 0; height: parent.height
                                text: r.modelData.gap
                                color: Kirigami.Theme.disabledTextColor
                                elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
                                leftPadding: Kirigami.Units.smallSpacing; rightPadding: Kirigami.Units.smallSpacing
                            }
                            QQC2.ToolButton {
                                objectName: "unpin-" + r.modelData.iso
                                width: tbl.xW; height: Math.min(parent.height, Kirigami.Units.gridUnit * 1.6)
                                anchors.verticalCenter: parent.verticalCenter
                                icon.name: "window-close"
                                display: QQC2.AbstractButton.IconOnly
                                text: root.t("remove")
                                onClicked: root.act("unpin", r.modelData.iso)
                            }
                        }
                    }
                }
            }
        }
        // One quiet line.
        QQC2.Label {
            id: noPins
            objectName: "noPins"
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: tbl.pins.length === 0
            color: Kirigami.Theme.disabledTextColor
            text: root.t("none")
        }
    }
}
