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
    // On a phone with large text the longest name may not fit a third of the window: then the
    // grid uses the small font rather than cutting a name.
    FontMetrics { id: fm; font: Kirigami.Theme.defaultFont }
    readonly property real widest: { let x = 0; for (const n of names) x = Math.max(x, fm.advanceWidth(n)); return x }
    readonly property bool small: (width - leftPadding - rightPadding - 2 * Kirigami.Units.smallSpacing) / 3 < widest + Kirigami.Units.gridUnit * 2 + 4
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
                font: pop.small ? Kirigami.Theme.smallFont : Kirigami.Theme.defaultFont
                flat: !checked
                checkable: true
                checked: pop.current === index + 1
                Layout.fillWidth: true
                Layout.preferredWidth: Math.max(Kirigami.Units.gridUnit * 6, implicitWidth)
                Layout.minimumWidth: 0
                // little side padding, so the longest names fit three across a phone with large text
                leftPadding: Kirigami.Units.smallSpacing
                rightPadding: Kirigami.Units.smallSpacing
                onClicked: { pop.picked(index + 1); pop.close() }
            }
        }
    }
}
