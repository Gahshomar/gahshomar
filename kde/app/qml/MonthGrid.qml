// The month: weekday names over ruled whole weeks. Today's number is filled with the accent
// colour, the selected day's box is tinted and framed. A day's event (orange) or cultural
// occasion (purple) is named in its box, on one line; a box with no room for names shows a dot,
// and the side column always has the whole name. Days never turn red. Click to select; arrow
// keys move the selection, the mouse wheel changes the month.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: grid
    objectName: "c-grid"
    // The height the grid may take; the boxes get lower rather than take more (0: no limit).
    property real room: 0
    readonly property var v: root.v
    readonly property int rows: v.days.length / 7
    FontMetrics { id: numM; font: Kirigami.Theme.defaultFont }
    FontMetrics { id: nameM; font: Kirigami.Theme.smallFont }
    readonly property real pad: Kirigami.Units.smallSpacing
    readonly property real numH: numM.height + 4
    readonly property real chipH: nameM.height + 3
    readonly property bool wideBoxes: width / 7 >= Kirigami.Units.gridUnit * 4.4
    // On the scrolling page of a narrow window the boxes are lower, with dots and no names.
    readonly property real tall: room === 0 ? Math.max(low, Kirigami.Units.gridUnit * 2.4)
                               : Math.max(numH + chipH + pad * 2, Kirigami.Units.gridUnit * (rows > 5 ? 2.8 : 3.2))
    readonly property real low: numH + pad + 6
    readonly property real cellH: Math.floor(Math.max(low, Math.min(tall, room > 0 ? (room - head.height) / rows : tall)))
    readonly property bool names: room > 0 && wideBoxes && cellH >= numH + chipH + pad
    implicitHeight: head.height + rows * cellH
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
        readonly property string headForm: ["long", "short", "narrow"].find(k => grid.v.weekdays.every(w => metrics.advanceWidth(w[k]) <= width / 7 - Kirigami.Units.smallSpacing * 2 - 4)) || "narrow"
        width: parent.width
        Repeater {
            model: grid.v.weekdays
            QQC2.Label {
                required property var modelData
                width: head.width / 7
                horizontalAlignment: Text.AlignLeft // mirrored to the right in Persian
                leftPadding: root.v.rtl ? 2 : Kirigami.Units.smallSpacing * 2
                rightPadding: root.v.rtl ? Kirigami.Units.smallSpacing * 2 : 2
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
        width: head.width
        columns: 7
        Repeater {
            model: grid.v.days
            delegate: QQC2.AbstractButton {
                id: cell
                required property var modelData
                required property int index
                objectName: "day-" + modelData.iso
                width: cells.width / 7
                height: grid.cellH
                hoverEnabled: true
                focusPolicy: Qt.NoFocus
                Accessible.name: modelData.label
                onClicked: { grid.forceActiveFocus(); root.act("select", modelData.iso) }
                onDoubleClicked: root.act("togglePin", modelData.iso)
                contentItem: Item {}
                leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                background: Rectangle {
                    color: cell.modelData.sel ? Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(Kirigami.Theme.highlightColor, 0.18))
                         : cell.hovered ? Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(Kirigami.Theme.highlightColor, 0.12))
                         : cell.modelData.inMonth ? Kirigami.Theme.backgroundColor : Kirigami.Theme.alternateBackgroundColor
                    // The rules: above every week, and between the days.
                    Kirigami.Separator { anchors.top: parent.top; width: parent.width }
                    Kirigami.Separator { anchors.right: parent.right; height: parent.height; visible: cell.index % 7 < 6 }
                    Rectangle {
                        anchors.fill: parent
                        visible: cell.modelData.sel
                        color: "transparent"
                        border.width: 2
                        border.color: Kirigami.Theme.highlightColor
                    }
                    Rectangle {
                        id: num
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: grid.pad
                        width: Math.max(height, n.implicitWidth + Kirigami.Units.smallSpacing * 2)
                        height: grid.numH
                        radius: Kirigami.Units.cornerRadius
                        color: cell.modelData.today ? Kirigami.Theme.highlightColor : "transparent"
                        QQC2.Label {
                            id: n
                            anchors.centerIn: parent
                            text: cell.modelData.n
                            font.bold: cell.modelData.today || cell.modelData.sel
                            color: cell.modelData.today ? Kirigami.Theme.highlightedTextColor
                                 : cell.modelData.inMonth ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                        }
                    }
                    // How many more events the day has than the one named.
                    QQC2.Label {
                        visible: grid.names && cell.modelData.more !== ""
                        anchors.right: parent.right
                        anchors.rightMargin: grid.pad * 2
                        anchors.verticalCenter: num.verticalCenter
                        text: cell.modelData.more
                        font: Kirigami.Theme.smallFont
                        color: Kirigami.Theme.disabledTextColor
                    }
                    Rectangle {
                        visible: grid.names && cell.modelData.ev !== ""
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: grid.pad
                        height: grid.chipH
                        radius: 3
                        color: cell.modelData.dot === "" ? "transparent" : Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(cell.modelData.dot, 0.18))
                        Rectangle { id: edge; anchors.left: parent.left; width: 3; height: parent.height; radius: 1; color: cell.modelData.dot || "transparent" }
                        QQC2.Label {
                            objectName: "dayEv"
                            anchors.left: edge.right
                            anchors.right: parent.right
                            anchors.leftMargin: grid.pad
                            anchors.rightMargin: 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: cell.modelData.ev
                            font: Kirigami.Theme.smallFont
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideRight
                        }
                    }
                    Rectangle {
                        visible: !grid.names && cell.modelData.dot !== ""
                        width: 6; height: 6; radius: 3
                        color: cell.modelData.dot || "transparent"
                        anchors.right: parent.right
                        anchors.rightMargin: grid.pad * 2
                        anchors.verticalCenter: num.verticalCenter
                    }
                }
            }
        }
    }
    Kirigami.Separator { anchors.bottom: parent.bottom; width: parent.width }
}
