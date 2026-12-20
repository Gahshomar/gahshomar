// Picking a month: always a 3×4 grid of the twelve months, never a long list.
// The main window's month button uses it as is; the event editor passes its own months.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.Popup {
    id: pop
    objectName: "monthPopup"
    property var names: root.v.monthNames
    property int current: root.v.month.num // 1 to 12
    property string prefix: "month-"
    signal picked(int m)
    padding: Kirigami.Units.smallSpacing
    // Kept inside the window, and narrower buttons in a narrow window.
    margins: Kirigami.Units.smallSpacing
    width: Math.min(implicitWidth, (parent && parent.Window.window ? parent.Window.window.width : implicitWidth) - 2 * margins)
    focus: true
    contentItem: GridLayout {
        columns: 3
        rowSpacing: Kirigami.Units.smallSpacing
        columnSpacing: Kirigami.Units.smallSpacing
        Repeater {
            model: pop.names
            QQC2.Button {
                required property string modelData
                required property int index
                objectName: pop.prefix + (index + 1)
                text: modelData
                flat: !checked
                checkable: true
                checked: pop.current === index + 1
                Layout.fillWidth: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                Layout.minimumWidth: 0
                onClicked: { pop.picked(index + 1); pop.close() }
            }
        }
    }
}
