// The selected day: its weekday, its date in the calendar on show, the same day in the other
// calendar (click it to switch calendars) and Pin. Then one list: this day's events, then
// what comes in the next 60 days, counted in days from this day. At the bottom, the export.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.Page {
    id: col
    objectName: "c-side"
    // In the narrow layout the column is part of one long scrolling page.
    property bool embedded: false
    readonly property var v: root.v
    readonly property real side: Kirigami.Units.largeSpacing * 2
    implicitHeight: embedded ? body.implicitHeight + 2 * side + footer.implicitHeight : 0

    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false
    background: Rectangle { color: Kirigami.Theme.backgroundColor }

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: col.side
        anchors.bottomMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        ColumnLayout {
            objectName: "c-day"
            Layout.fillWidth: true
            spacing: 0
            // Pin sits beside the weekday, so the date below has the whole width.
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    objectName: "selWday"
                    Layout.fillWidth: true
                    text: col.v.sel.wday
                    color: Kirigami.Theme.disabledTextColor
                }
                QQC2.ToolButton {
                    id: pinBtn
                    objectName: "pinBtn"
                    Layout.topMargin: -Kirigami.Units.smallSpacing
                    Layout.rightMargin: -Kirigami.Units.smallSpacing // layouts mirror it in Persian
                    icon.name: col.v.sel.pinned ? "window-unpin" : "window-pin"
                    text: col.v.sel.pinned ? root.t("unpin") : root.t("pin")
                    onClicked: root.act("togglePin", col.v.sel.iso)
                    Component.onCompleted: root.register("pin", pinBtn)
                }
            }
            Kirigami.Heading {
                id: longDate
                objectName: "selLong"
                level: 1
                font.weight: Font.DemiBold
                text: col.v.sel.long
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                Component.onCompleted: root.register("day", longDate)
            }
        }
        // The same day in the other calendar: a link that switches the month to it.
        QQC2.AbstractButton {
            id: altDate
            padding: 0
            Layout.topMargin: -Kirigami.Units.smallSpacing
            objectName: "altDate"
            Layout.fillWidth: true
            hoverEnabled: true
            Accessible.name: col.v.sel.otherName + " " + col.v.sel.otherLong
            onClicked: root.act("setCal", col.v.sel.otherCal)
            Component.onCompleted: root.register("other", altDate)
            contentItem: QQC2.Label {
                text: col.v.sel.otherLong
                color: altDate.hovered ? Kirigami.Theme.linkColor : Kirigami.Theme.disabledTextColor
                font.underline: altDate.hovered
                wrapMode: Text.Wrap
            }
        }

        Kirigami.Heading {
            level: 4
            font.weight: Font.DemiBold
            text: root.t("coming")
            Layout.topMargin: Kirigami.Units.largeSpacing * 2
        }

        ListView {
            id: list
            objectName: "c-events"
            Layout.fillWidth: true
            Layout.fillHeight: !col.embedded
            // On narrow windows the whole page scrolls, so the list shows every row.
            interactive: !col.embedded
            cacheBuffer: col.embedded ? 100000 : 320 // every row made, so contentHeight is exact
            Layout.preferredHeight: col.embedded ? (count ? contentHeight : nothing.implicitHeight + Kirigami.Units.gridUnit * 2) : -1
            clip: true
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            model: col.v.list
            reuseItems: true
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            Component.onCompleted: root.register("events", list)
            Connections { target: root; function onVChanged() { if (list.lastSel !== root.v.sel.iso) { list.lastSel = root.v.sel.iso; list.positionViewAtBeginning() } } }
            property string lastSel: ""
            QQC2.Label {
                id: nothing
                width: parent.width
                visible: list.count === 0
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
                text: root.t("noUp")
            }
            // The rows leave room for the scroll bar, which is on the left in Persian.
            delegate: Item {
                id: slot
                required property var modelData
                readonly property real bar: list.QQC2.ScrollBar.vertical.visible ? list.QQC2.ScrollBar.vertical.width + Kirigami.Units.smallSpacing : 0
                width: ListView.view.width
                implicitHeight: row.implicitHeight
                QQC2.ItemDelegate {
                    id: row
                    readonly property var modelData: slot.modelData
                    anchors.fill: parent
                    anchors.rightMargin: slot.bar // mirrored to the left in Persian
                    leftPadding: 0
                    rightPadding: 0
                    objectName: "ev-" + modelData.id
                    hoverEnabled: modelData.event
                    down: modelData.event && pressed
                    onClicked: if (modelData.event) root.editEvent(modelData.id)
                    Accessible.name: modelData.title + ", " + modelData.when
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Rectangle { width: 8; height: 8; radius: 4; color: row.modelData.color; Layout.alignment: Qt.AlignTop; Layout.topMargin: (title.height / Math.max(1, title.lineCount) - height) / 2 }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            // Names and dates wrap rather than being cut short.
                            QQC2.Label { id: title; objectName: "upTitle"; text: row.modelData.title; Layout.fillWidth: true; wrapMode: Text.Wrap; font.weight: Font.DemiBold }
                            QQC2.Label {
                                objectName: "upSub"
                                visible: text !== ""
                                text: row.modelData.sub
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                font: Kirigami.Theme.smallFont
                                color: Kirigami.Theme.disabledTextColor
                            }
                        }
                        QQC2.Label {
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredHeight: title.height / Math.max(1, title.lineCount)
                            verticalAlignment: Text.AlignVCenter
                            text: row.modelData.when
                            font: Kirigami.Theme.smallFont
                            color: row.modelData.soon ? Kirigami.Theme.linkColor : Kirigami.Theme.disabledTextColor
                        }
                    }
                }
            }
        }

        // What the example event is for, until it is removed.
        ColumnLayout {
            objectName: "sampleNote"
            Layout.fillWidth: true
            visible: col.v.hasSamples
            spacing: 0
            QQC2.Label { text: root.t("sample"); Layout.fillWidth: true; wrapMode: Text.Wrap; color: Kirigami.Theme.disabledTextColor; font: Kirigami.Theme.smallFont }
            QQC2.ToolButton { objectName: "rmSample"; text: root.t("rmSample"); Layout.leftMargin: -Kirigami.Units.smallSpacing; onClicked: root.act("removeSamples") }
        }

        // Before 1304 a document of the time may differ by a day: the core's note for the selected day.
        QQC2.Label {
            objectName: "dateNote"
            Layout.fillWidth: true
            visible: text.length > 0
            text: col.v.sel.note || ""
            wrapMode: Text.Wrap
            color: Kirigami.Theme.disabledTextColor
            font: Kirigami.Theme.smallFont
        }
    }

    footer: Item {
        implicitHeight: expBtn.implicitHeight + 2 * Kirigami.Units.largeSpacing
        QQC2.ToolButton {
            id: expBtn
            objectName: "expBtn"
            anchors.left: parent.left
            anchors.leftMargin: col.side - Kirigami.Units.largeSpacing
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - 2 * anchors.leftMargin)
            icon.name: "document-export"
            text: root.t("exp")
            onClicked: root.exportIcs()
            Component.onCompleted: root.register("export", expBtn)
        }
    }
}
