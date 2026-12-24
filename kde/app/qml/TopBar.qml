// The one toolbar across the window: previous, next and Today at the start, the calendar switch
// in the middle, New Yearly Event and the menu at the end. Where it gets tight the buttons keep
// only their icons, and on the narrowest windows the switch gets a row of its own.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.components as Components

QQC2.ToolBar {
    id: bar
    objectName: "c-bar"
    position: QQC2.ToolBar.Header
    readonly property var v: root.v
    readonly property real gap: Kirigami.Units.largeSpacing * 2
    // What the row needs with every text, then without New Yearly Event's, then without Today's.
    FontMetrics { id: fm; font: bar.font }
    readonly property real iconW: menuBtn.implicitWidth
    readonly property real todayW: iconW + fm.advanceWidth(root.t("today")) + Kirigami.Units.largeSpacing
    readonly property real newW: iconW + fm.advanceWidth(root.t("newEv")) + Kirigami.Units.largeSpacing
    function fits(today, add) { return 2 * iconW + today + seg.implicitWidth + add + iconW + 2 * gap <= availableWidth }
    readonly property bool newText: fits(todayW, newW)
    readonly property bool todayText: newText || fits(todayW, iconW)
    readonly property bool twoRows: !fits(iconW, iconW)
    readonly property real rowH: Math.max(seg.implicitHeight, menuBtn.implicitHeight)

    contentItem: Item {
        implicitHeight: bar.twoRows ? bar.rowH * 2 + Kirigami.Units.smallSpacing : bar.rowH
        Row {
            id: start
            objectName: "c-start"
            anchors.left: parent.left
            height: bar.rowH
            Row {
                id: arrows
                objectName: "c-arrows"
                height: parent.height
                Component.onCompleted: root.register("arrows", arrows)
                QQC2.ToolButton {
                    objectName: "prevBtn"
                    icon.name: root.v.rtl ? "go-next" : "go-previous"
                    display: QQC2.AbstractButton.IconOnly
                    height: parent.height
                    text: root.t("prevMonth")
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    onClicked: root.act("prev")
                }
                QQC2.ToolButton {
                    objectName: "nextBtn"
                    icon.name: root.v.rtl ? "go-previous" : "go-next"
                    display: QQC2.AbstractButton.IconOnly
                    height: parent.height
                    text: root.t("nextMonth")
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    onClicked: root.act("next")
                }
            }
            QQC2.ToolButton {
                id: todayBtn
                objectName: "c-today"
                height: parent.height
                text: root.t("today")
                icon.name: "go-jump-today"
                display: bar.todayText ? QQC2.AbstractButton.TextBesideIcon : QQC2.AbstractButton.IconOnly
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered && !bar.todayText
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                enabled: !(bar.v.sel.isToday && bar.v.month.isToday)
                onClicked: root.act("today")
                Component.onCompleted: root.register("today", todayBtn)
            }
        }
        // In the middle of the window, or as near to it as the buttons beside it allow.
        Components.SegmentedButton {
            id: seg
            objectName: "c-calSeg"
            readonly property real from: root.v.rtl ? end.width : start.width
            readonly property real to: parent.width - (root.v.rtl ? start.width : end.width)
            x: bar.twoRows ? (parent.width - width) / 2
                           : Math.max(from + bar.gap / 2, Math.min(to - bar.gap / 2 - width, (parent.width - width) / 2))
            y: bar.twoRows ? bar.rowH + Kirigami.Units.smallSpacing : (bar.rowH - height) / 2
            actions: [
                Kirigami.Action { objectName: "cal-persian"; text: bar.v.calNames.persian; checkable: true; checked: bar.v.cal === "persian"; onTriggered: bar.pick("persian") },
                Kirigami.Action { objectName: "cal-gregorian"; text: bar.v.calNames.gregorian; checkable: true; checked: bar.v.cal === "gregorian"; onTriggered: bar.pick("gregorian") }
            ]
            Component.onCompleted: {
                // KDE's segments hug their text; a switch this prominent gets more air.
                for (const b of children) if (b.leftPadding !== undefined) b.leftPadding = b.rightPadding = Kirigami.Units.largeSpacing * 1.5
                root.register("calendar", seg)
            }
        }
        Row {
            id: end
            objectName: "c-end"
            anchors.right: parent.right
            height: bar.rowH
            QQC2.ToolButton {
                id: newBtn
                objectName: "newBtn"
                height: parent.height
                icon.name: "list-add"
                text: root.t("newEv")
                display: bar.newText ? QQC2.AbstractButton.TextBesideIcon : QQC2.AbstractButton.IconOnly
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered && !bar.newText
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: root.newEvent()
                Component.onCompleted: root.register("new", newBtn)
            }
            QQC2.ToolButton {
                id: menuBtn
                objectName: "menuBtn"
                height: parent.height
                icon.name: "application-menu"
                display: QQC2.AbstractButton.IconOnly
                text: root.t("menu")
                down: menu.opened || pressed
                onClicked: menu.opened ? menu.close() : menu.popup(menuBtn, 0, menuBtn.height)
                Component.onCompleted: root.register("settings", menuBtn)
                QQC2.Menu {
                    id: menu
                    QQC2.MenuItem { text: root.t("configure"); icon.name: "configure"; onTriggered: root.settings() }
                    QQC2.MenuItem { text: root.t("tourAgain"); icon.name: "help-hint"; onTriggered: tour.begin() }
                }
            }
        }
    }
    // Pressing the calendar already shown keeps it: the switch always has one side chosen.
    function pick(cal) {
        root.act("setCal", cal)
        for (const a of seg.actions) a.checked = Qt.binding(() => bar.v.cal === a.objectName.slice(4))
    }
}
