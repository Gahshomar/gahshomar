// Today's Persian date as a small page from a desk calendar: the month on the band at the
// top and the day under it, in the panel's text colour (like Breeze's calendar icons).
// Below 32 px the band is too small to read, so it is left empty.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

MouseArea {
    id: page
    property string month: ""
    property string day: ""

    readonly property real side: Math.min(width, height)
    readonly property bool showMonth: side >= 32
    readonly property color ink: Kirigami.Theme.textColor

    Layout.minimumWidth: height
    Layout.minimumHeight: width
    hoverEnabled: true
    Accessible.name: day + " " + month
    Accessible.role: Accessible.Button

    Kirigami.Icon {
        anchors.fill: parent
        visible: page.day === ""
        source: "org.gahshomar.Gahshomar"
        fallback: "view-calendar"
        active: page.containsMouse
    }

    Item {
        id: sheet
        objectName: "datePage"
        visible: page.day !== ""
        width: Math.round(page.side * 0.86)
        height: width
        anchors.centerIn: parent

        Rectangle {
            anchors.fill: parent
            radius: Math.max(2, width * 0.12)
            color: "transparent"
            border.color: page.ink
            border.width: Math.max(1, Math.round(width / 16))
            opacity: page.containsMouse ? 1 : 0.9
        }
        Rectangle {
            id: band
            width: parent.width
            height: Math.round(parent.height * 0.3)
            radius: Math.max(2, parent.width * 0.12)
            color: page.ink
            Rectangle { // square off the band's lower corners
                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.radius
                color: parent.color
            }
            Text {
                anchors.fill: parent
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                visible: page.showMonth
                text: page.month
                color: Kirigami.Theme.backgroundColor
                font.pixelSize: Math.max(6, parent.height * 0.78)
                font.bold: true
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 5
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
        Text {
            objectName: "datePageDay"
            anchors.top: band.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            text: page.day
            color: page.ink
            font.pixelSize: Math.max(7, height * 0.82)
            font.bold: true
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 6
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
