// The selected day: its weekday, its date in the calendar on show, the same day in the other
// calendar (click it to switch calendars) and Pin. Then one list: this day's events, then
// what comes in the next 60 days, counted in days from this day. Then the two actions.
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
    implicitHeight: embedded ? body.implicitHeight + 2 * Kirigami.Units.largeSpacing + header.implicitHeight + footer.implicitHeight : 0

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    background: Rectangle { color: Kirigami.Theme.backgroundColor }

    header: QQC2.ToolBar {
        position: QQC2.ToolBar.Header
        contentItem: RowLayout {
            Kirigami.Heading {
                level: 5
                text: root.t("selDay")
                Layout.fillWidth: true
                elide: Text.ElideRight
                Layout.leftMargin: Kirigami.Units.smallSpacing
            }
            QQC2.ToolButton {
                id: menuBtn
                objectName: "menuBtn"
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

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            ColumnLayout {
                id: dayBox
                objectName: "c-day"
                Layout.fillWidth: true
                spacing: 0
                Component.onCompleted: root.register("day", dayBox)
                QQC2.Label {
                    objectName: "selWday"
                    text: col.v.sel.wday
                    color: Kirigami.Theme.disabledTextColor
                    font: Kirigami.Theme.smallFont
                }
                Kirigami.Heading {
                    objectName: "selLong"
                    level: 2
                    text: col.v.sel.long
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                }
            }
            QQC2.Button {
                id: pinBtn
                objectName: "pinBtn"
                Layout.alignment: Qt.AlignTop
                icon.name: col.v.sel.pinned ? "window-unpin" : "window-pin"
                text: col.v.sel.pinned ? root.t("unpin") : root.t("pin")
                onClicked: root.act("togglePin", col.v.sel.iso)
                Component.onCompleted: root.register("pin", pinBtn)
            }
        }
        // The same day in the other calendar: a link that switches the month to it.
        QQC2.AbstractButton {
            id: altDate
            objectName: "altDate"
            Layout.fillWidth: true
            hoverEnabled: true
            Accessible.name: col.v.sel.otherName + " " + col.v.sel.otherLong
            onClicked: root.act("setCal", col.v.sel.otherCal)
            Component.onCompleted: root.register("other", altDate)
            contentItem: QQC2.Label {
                text: col.v.sel.otherName + (root.v.lang === "fa" ? ": " : ": ") + col.v.sel.otherLong
                color: altDate.hovered ? Kirigami.Theme.linkColor : Kirigami.Theme.disabledTextColor
                font.underline: altDate.hovered
                wrapMode: Text.Wrap
            }
        }

        Kirigami.Heading {
            level: 5
            text: root.t("coming")
            color: Kirigami.Theme.disabledTextColor
            Layout.topMargin: Kirigami.Units.largeSpacing
        }
        Kirigami.Separator { Layout.fillWidth: true }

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
            Kirigami.PlaceholderMessage {
                id: nothing
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: list.count === 0
                text: root.t("noUp")
            }
            // The rows leave room for the scroll bar, which is on the left in Persian.
            delegate: Item {
                id: slot
                required property var modelData
                readonly property real bar: list.QQC2.ScrollBar.vertical.visible ? list.QQC2.ScrollBar.vertical.width : 0
                width: ListView.view.width
                implicitHeight: row.implicitHeight
                QQC2.ItemDelegate {
                    id: row
                    readonly property var modelData: slot.modelData
                    anchors.fill: parent
                    anchors.rightMargin: slot.bar // mirrored to the left in Persian
                    leftPadding: Kirigami.Units.smallSpacing
                    rightPadding: Kirigami.Units.smallSpacing
                    objectName: "ev-" + modelData.id
                    hoverEnabled: modelData.event
                    down: modelData.event && pressed
                    onClicked: if (modelData.event) root.editEvent(modelData.id)
                    Accessible.name: modelData.title + ", " + modelData.when
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Rectangle { width: 8; height: 8; radius: 4; color: row.modelData.color; Layout.alignment: Qt.AlignVCenter }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            // Names and dates wrap rather than being cut short.
                            QQC2.Label { objectName: "upTitle"; text: row.modelData.title; Layout.fillWidth: true; wrapMode: Text.Wrap; font.weight: Font.DemiBold }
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
                            text: row.modelData.when
                            font: Kirigami.Theme.smallFont
                            color: row.modelData.soon ? Kirigami.Theme.linkColor : Kirigami.Theme.disabledTextColor
                        }
                    }
                }
            }
        }

        Kirigami.InlineMessage {
            objectName: "sampleNote"
            Layout.fillWidth: true
            visible: col.v.hasSamples
            text: root.t("sample")
            actions: [ Kirigami.Action { text: root.t("rmSample"); icon.name: "edit-delete-remove"; onTriggered: root.act("removeSamples") } ]
        }
    }

    footer: QQC2.Pane {
        Kirigami.Theme.colorSet: Kirigami.Theme.View
        background: Item { Kirigami.Separator { width: parent.width; anchors.top: parent.top } }
        contentItem: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                id: newBtn
                objectName: "newBtn"
                Layout.fillWidth: true
                icon.name: "list-add"
                text: root.t("newEv")
                onClicked: root.newEvent()
                Component.onCompleted: root.register("new", newBtn)
            }
            QQC2.Button {
                id: expBtn
                objectName: "expBtn"
                Layout.fillWidth: true
                icon.name: "document-export"
                text: root.t("exp")
                onClicked: root.exportIcs()
                Component.onCompleted: root.register("export", expBtn)
            }
        }
    }
}
