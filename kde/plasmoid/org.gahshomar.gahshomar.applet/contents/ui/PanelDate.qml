// Today's Persian date on the panel: the month over the day, in the panel's text colour. As wide
// as its text on a panel along the top or bottom; on one at the side a long month gets smaller.
// Where the month would be too small to read, the day stands alone, larger.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

MouseArea {
    id: slot
    property string month: ""
    property string day: ""
    property bool vertical: false // a panel at the side of the screen

    readonly property real thick: vertical ? width : height
    readonly property real fitted: vertical && wide.advanceWidth > thick - 4 ? (thick - 4) / wide.advanceWidth : 1
    readonly property int monthPx: Math.floor(thick * 0.25 * fitted)
    readonly property bool showMonth: day !== "" && monthPx >= 8
    readonly property real textW: Math.max(showMonth ? monthText.implicitWidth : 0, dayText.implicitWidth)
    // Room for the text and a little air, never narrower than an icon.
    readonly property real along: vertical ? thick * 0.9 : Math.max(thick, Math.ceil(textW) + Kirigami.Units.smallSpacing * 2)

    Layout.minimumWidth: vertical ? -1 : along
    Layout.maximumWidth: vertical ? Infinity : along
    Layout.minimumHeight: vertical ? along : -1
    Layout.maximumHeight: vertical ? along : Infinity
    hoverEnabled: true
    Accessible.name: day + " " + month
    Accessible.role: Accessible.Button

    Kirigami.Icon { // until the service answers
        anchors.fill: parent
        visible: slot.day === ""
        source: "org.gahshomar.Gahshomar"
        fallback: "view-calendar"
        active: slot.containsMouse
    }

    // The month at its full size.
    TextMetrics { id: wide; font.family: monthText.font.family; font.weight: monthText.font.weight; font.pixelSize: Math.max(1, slot.thick * 0.25); text: slot.month }

    // The two lines stand on their baselines, so no font's line height moves them.
    Text {
        id: monthText
        objectName: "panelMonth"
        visible: slot.showMonth
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(slot.height / 2 - slot.thick * 0.15) - baselineOffset
        text: slot.month
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.weight: Font.Medium
        font.pixelSize: Math.max(8, slot.monthPx)
    }
    Text {
        id: dayText
        objectName: "panelDay"
        anchors.horizontalCenter: parent.horizontalCenter
        // Alone, the digits stand in the middle: they are about 0.72 of the font's size high.
        y: Math.round(slot.height / 2 + (slot.showMonth ? slot.thick * 0.35 : font.pixelSize * 0.36)) - baselineOffset
        text: slot.day
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.weight: Font.DemiBold
        font.pixelSize: Math.max(8, Math.round(slot.thick * (slot.showMonth ? 0.5 : 0.7)))
    }
}
