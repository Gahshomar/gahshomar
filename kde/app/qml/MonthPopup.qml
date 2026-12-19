// Picking a month: always a 3×4 grid of the twelve months, never a long list.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.Popup {
    id: pop
    objectName: "monthPopup"
    padding: Kirigami.Units.smallSpacing
    focus: true
    contentItem: GridLayout {
        columns: 3
        rowSpacing: Kirigami.Units.smallSpacing
        columnSpacing: Kirigami.Units.smallSpacing
        Repeater {
            model: root.v.monthNames
            QQC2.Button {
                required property string modelData
                required property int index
                objectName: "month-" + (index + 1)
                text: modelData
                flat: !checked
                checkable: true
                checked: root.v.month.num === index + 1
                Layout.fillWidth: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                onClicked: { root.act("setMonth", index + 1); pop.close() }
            }
        }
    }
}
