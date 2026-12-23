// The quick date controls, one tap each: Persian | Gregorian, the month (a 3×4 grid of months),
// the year, previous and next month, and Today. A Flow, so a narrow window wraps the controls
// onto a second row instead of squeezing them.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.ToolBar {
    id: bar
    property bool showToday: true
    // Three panes: the calendar switch and Today on top, month navigation on a row of its own.
    property bool stackNav: false
    readonly property var v: root.v

    position: QQC2.ToolBar.Header
    contentItem: Flow {
        spacing: Kirigami.Units.smallSpacing
        // The calendar switch: two checkable buttons, side by side.
        Row {
            id: seg
            objectName: "c-calSeg"
            spacing: 0
            Component.onCompleted: root.register("calendar", seg)
            Repeater {
                model: ["persian", "gregorian"]
                QQC2.Button {
                    required property string modelData
                    objectName: "cal-" + modelData
                    text: bar.v.calNames[modelData]
                    checkable: true
                    checked: bar.v.cal === modelData
                    icon.name: checked ? "checkmark" : ""
                    onClicked: root.act("setCal", modelData)
                }
            }
        }
        Item {
            visible: !bar.stackNav
            width: Kirigami.Units.smallSpacing * 2 + 1
            height: seg.height
            Kirigami.Separator { anchors.centerIn: parent; height: parent.height * 0.7 }
        }
        Item { width: bar.stackNav ? Math.max(0, bar.availableWidth - seg.width - todayBtn.width - 2 * Kirigami.Units.smallSpacing - 1) : 0; height: 1; visible: bar.stackNav }
        QQC2.ToolButton {
            id: todayBtn
            objectName: "c-today"
            visible: bar.stackNav
            text: root.t("today")
            icon.name: "go-jump-today"
            height: Math.max(implicitHeight, monthBtn.height)
            enabled: !(bar.v.sel.isToday && bar.v.month.isToday)
            onClicked: root.act("today")
        }
        Row {
            id: nav
            objectName: "c-nav"
            spacing: Kirigami.Units.smallSpacing
            Component.onCompleted: root.register("month", nav)
            QQC2.Button {
                id: monthBtn
                objectName: "monthBtn"
                text: bar.v.month.name
                width: Math.max(implicitWidth, Kirigami.Units.gridUnit * 6)
                font.bold: true
                icon.name: "arrow-down"
                down: monthPopup.opened || pressed
                Accessible.name: root.t("month") + " " + text
                onClicked: monthPopup.opened ? monthPopup.close() : monthPopup.open()
                MonthPopup { id: monthPopup; onPicked: m => root.act("setMonth", m); x: root.v.rtl ? monthBtn.width - width : 0; y: monthBtn.height + Kirigami.Units.smallSpacing; Component.onCompleted: root.register("monthPopup", monthPopup) }
            }
            QQC2.ComboBox {
                id: yearBox
                objectName: "yearBox"
                model: bar.v.years
                textRole: "text"
                valueRole: "y"
                currentIndex: 60
                height: Math.max(implicitHeight, monthBtn.height)
                width: Math.max(implicitWidth, Kirigami.Units.gridUnit * 5)
                Accessible.name: root.t("year")
                onActivated: root.act("setYear", currentValue)
                Component.onCompleted: root.register("yearBox", yearBox)
                // keep the list centred on the shown year
                Connections { target: root; function onVChanged() { yearBox.currentIndex = 60 } }
            }
        }
        Row {
            id: arrows
            objectName: "c-arrows"
            spacing: 0
            Component.onCompleted: root.register("arrows", arrows)
            QQC2.ToolButton {
                objectName: "prevBtn"
                icon.name: root.v.rtl ? "go-next" : "go-previous"
                display: QQC2.AbstractButton.IconOnly
                height: Math.max(implicitHeight, monthBtn.height)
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
                height: Math.max(implicitHeight, monthBtn.height)
                text: root.t("nextMonth")
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: root.act("next")
            }
        }
        // Pushes Today to the end of the row when everything fits on one row.
        Item {
            readonly property real used: seg.width + nav.width + arrows.width + todayEnd.width + Kirigami.Units.smallSpacing * 7 + 1
            visible: !bar.stackNav && bar.showToday
            width: used <= bar.availableWidth ? bar.availableWidth - used : 0
            height: 1
        }
        QQC2.ToolButton {
            id: todayEnd
            objectName: "c-todayEnd"
            visible: bar.showToday && !bar.stackNav
            text: root.t("today")
            icon.name: "go-jump-today"
            height: Math.max(implicitHeight, monthBtn.height)
            enabled: !(bar.v.sel.isToday && bar.v.month.isToday)
            onClicked: root.act("today")
        }
    }
    Component.onCompleted: root.register("today", stackNav ? todayBtn : todayEnd)
}
