// The month: weekday names over whole weeks. Today is filled with the accent colour, the
// selected day gets an accent frame, a dot under a day marks an event (orange) or a cultural
// occasion (purple). Days never turn red. Click to select; arrow keys move the selection,
// the mouse wheel changes the month.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: grid
    objectName: "c-grid"
    // Compact: the grid is a little shorter on big screens, so more pinned rows fit under it.
    property bool compact: false
    readonly property var v: root.v
    readonly property int rows: v.days.length / 7
    readonly property real cellH: compact ? Kirigami.Units.gridUnit * 1.75 : Kirigami.Units.gridUnit * 2.2
    implicitHeight: head.height + rows * cellH + Kirigami.Units.largeSpacing
    Component.onCompleted: root.register("grid", grid)

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    Rectangle { anchors.fill: parent; color: Kirigami.Theme.backgroundColor }

    WheelHandler {
        property real acc: 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (e) => {
            acc += e.angleDelta.y
            if (acc >= 120) { root.act("prev"); acc = 0 }
            else if (acc <= -120) { root.act("next"); acc = 0 }
        }
    }

    focus: true
    activeFocusOnTab: true
    Keys.onPressed: (e) => {
        const step = { [Qt.Key_Left]: root.v.rtl ? 1 : -1, [Qt.Key_Right]: root.v.rtl ? -1 : 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 }[e.key]
        if (step === undefined) return
        const i = v.days.findIndex(d => d.sel)
        const j = i + step
        if (i >= 0 && j >= 0 && j < v.days.length) root.act("select", v.days[j].iso)
        else if (i >= 0) {
            // off the grid: step through the date itself
            const d = new Date(v.sel.iso + "T12:00:00Z"); d.setUTCDate(d.getUTCDate() + step)
            root.act("select", d.toISOString().slice(0, 10))
        }
        e.accepted = true
    }

    Row {
        id: head
        FontMetrics { id: metrics; font: Kirigami.Theme.smallFont }
        readonly property string headForm: ["long", "short", "narrow"].find(k => grid.v.weekdays.every(w => metrics.advanceWidth(w[k]) <= width / 7 - 4)) || "narrow"
        x: Kirigami.Units.largeSpacing
        y: Kirigami.Units.smallSpacing
        width: parent.width - 2 * Kirigami.Units.largeSpacing
        Repeater {
            model: grid.v.weekdays
            QQC2.Label {
                required property var modelData
                width: head.width / 7
                horizontalAlignment: Text.AlignHCenter
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
                objectName: "wdHead"
                // Full names when every one fits, then short ones, then one or two letters: the same
                // form in every column.
                text: modelData[head.headForm]
                elide: Text.ElideRight
                height: Kirigami.Units.gridUnit * 1.4
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    Grid {
        id: cells
        anchors.top: head.bottom
        x: head.x
        width: head.width
        columns: 7
        Repeater {
            model: grid.v.days
            delegate: QQC2.AbstractButton {
                id: cell
                required property var modelData
                objectName: "day-" + modelData.iso
                width: cells.width / 7
                height: grid.cellH
                hoverEnabled: true
                focusPolicy: Qt.NoFocus
                Accessible.name: modelData.label
                onClicked: { grid.forceActiveFocus(); root.act("select", modelData.iso) }
                onDoubleClicked: root.act("togglePin", modelData.iso)
                contentItem: Item {}
                background: Item {
                    readonly property real s: Math.min(cell.height - 4, Kirigami.Units.gridUnit * 1.9)
                    Rectangle {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        width: Math.min(cell.width - 4, parent.s * 1.25)
                        height: parent.s
                        radius: Kirigami.Units.cornerRadius
                        color: cell.modelData.today ? Kirigami.Theme.highlightColor
                             : cell.modelData.sel ? Qt.alpha(Kirigami.Theme.highlightColor, 0.18)
                             : cell.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.1) : "transparent"
                        border.width: cell.modelData.sel ? 1 : 0
                        border.color: Kirigami.Theme.highlightColor
                        QQC2.Label {
                            anchors.centerIn: parent
                            text: cell.modelData.n
                            font.bold: cell.modelData.today || cell.modelData.sel
                            color: cell.modelData.today ? Kirigami.Theme.highlightedTextColor
                                 : cell.modelData.inMonth ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                        }
                    }
                    Rectangle {
                        visible: cell.modelData.dot !== ""
                        width: 5; height: 5; radius: 2.5
                        color: cell.modelData.dot
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 0
                    }
                }
            }
        }
    }
}
