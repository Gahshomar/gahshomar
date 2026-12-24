// The month and the year on show, as the page's heading. The month opens a 3×4 grid of
// months, the year a list of years.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: head
    readonly property var v: root.v
    implicitHeight: nav.height + Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
    Rectangle { anchors.fill: parent; color: Kirigami.Theme.backgroundColor }
    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false

    // One heading that opens something: large text with a small arrow after it.
    component Pick: QQC2.ToolButton {
        id: pick
        property bool strong: false
        property string label: ""
        padding: Kirigami.Units.smallSpacing
        implicitWidth: line.implicitWidth + 2 * Kirigami.Units.largeSpacing
        implicitHeight: line.implicitHeight + 2 * Kirigami.Units.smallSpacing
        contentItem: Item {
            Row {
                id: line
                anchors.centerIn: parent
                spacing: Kirigami.Units.smallSpacing
                QQC2.Label { objectName: "headText"; text: pick.label; font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.65; font.weight: pick.strong ? Font.DemiBold : Font.Normal }
                Kirigami.Icon { source: "arrow-down"; width: Kirigami.Units.iconSizes.small; height: width; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    Row {
        id: nav
        objectName: "c-nav"
        anchors.left: parent.left
        anchors.leftMargin: Kirigami.Units.smallSpacing
        anchors.bottom: parent.bottom
        Component.onCompleted: root.register("month", nav)
        Pick {
            id: monthBtn
            objectName: "monthBtn"
            strong: true
            label: head.v.month.name
            down: monthPopup.opened || pressed
            Accessible.name: root.t("month") + " " + label
            onClicked: monthPopup.opened ? monthPopup.close() : monthPopup.open()
            MonthPopup { id: monthPopup; onPicked: m => root.act("setMonth", m); x: root.v.rtl ? monthBtn.width - width : 0; y: monthBtn.height; Component.onCompleted: root.register("monthPopup", monthPopup) }
        }
        Pick {
            id: yearBox
            objectName: "yearBox"
            label: head.v.month.yearText
            down: years.opened || pressed
            Accessible.name: root.t("year") + " " + label
            onClicked: years.opened ? years.close() : years.open()
            readonly property alias popup: years
            Component.onCompleted: root.register("yearBox", yearBox)
            QQC2.Popup {
                id: years
                x: root.v.rtl ? yearBox.width - width : 0
                y: yearBox.height
                padding: 1
                margins: Kirigami.Units.smallSpacing
                width: Math.max(yearBox.width, Kirigami.Units.gridUnit * 6)
                height: Math.min(Kirigami.Units.gridUnit * 18, root.height - 2 * margins)
                onAboutToShow: list.currentIndex = head.v.years.findIndex(y => y.text === yearBox.label)
                onOpened: { list.positionViewAtIndex(list.currentIndex, ListView.Center); list.forceActiveFocus() }
                contentItem: QQC2.ScrollView {
                    LayoutMirroring.enabled: root.v.rtl
                    LayoutMirroring.childrenInherit: true
                    ListView {
                        id: list
                        Component.onCompleted: root.register("yearList", list)
                        clip: true
                        model: head.v.years
                        keyNavigationEnabled: true
                        Keys.onReturnPressed: currentItem.click()
                        delegate: QQC2.ItemDelegate {
                            required property var modelData
                            required property int index
                            objectName: "year-" + modelData.y
                            width: ListView.view.width
                            text: modelData.text
                            highlighted: ListView.isCurrentItem
                            onClicked: { years.close(); root.act("setYear", modelData.y) }
                        }
                    }
                }
            }
        }
    }
}
