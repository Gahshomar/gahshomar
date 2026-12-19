// Shows the applet's views without a Plasma shell, for the app's UI test driver
// (GAHSHOMAR_DRIVE=plasmoid:<out>:<this folder's parent>): the date page at the sizes panels
// ask for, and the opened view in a frame the size of the panel popup or a desktop widget.
// Dates come from the real D-Bus service, as in Plasma.
import QtQuick
import org.kde.kirigami as Kirigami
import "../org.gahshomar.gahshomar.applet/contents/ui"

Rectangle {
    id: harness
    objectName: "harness"
    property alias svc: svc
    property alias view: view
    property alias pages: pages
    property alias frame: frame
    color: Kirigami.Theme.backgroundColor

    Service { id: svc }

    // A panel strip with the date page at 16, 22, 24, 32 and 48 px.
    Rectangle {
        id: pages
        objectName: "pages"
        x: 8; y: 8
        width: row.width + 16; height: 64
        color: Kirigami.Theme.alternateBackgroundColor
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 14
            Repeater {
                model: [16, 22, 24, 32, 48]
                DatePage {
                    required property int modelData
                    objectName: "page-" + modelData
                    width: modelData; height: modelData
                    anchors.verticalCenter: parent.verticalCenter
                    month: svc.todayMonth
                    day: svc.todayLabel
                }
            }
        }
    }

    // The popup (or desktop widget) frame.
    Rectangle {
        id: frame
        objectName: "frame"
        x: 8; y: pages.y + pages.height + 8
        width: Kirigami.Units.gridUnit * 34
        height: Kirigami.Units.gridUnit * 23
        color: Kirigami.Theme.backgroundColor
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.25)
        radius: Kirigami.Units.cornerRadius
        FullView {
            id: view
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            applet: svc
        }
    }
}
