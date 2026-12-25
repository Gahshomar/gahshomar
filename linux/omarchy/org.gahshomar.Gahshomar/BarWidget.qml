import QtQuick
import qs.Commons
import qs.Ui

// Today's Persian date on Omarchy's bar, as text; a click opens the month (MonthPanel.qml).
// Built like Omarchy's own clock (shell/plugins/panels/clock).
BarWidget {
  id: root
  moduleName: "org.gahshomar.Gahshomar"

  property var today: null
  property var words: null

  readonly property string text: today ? today.text : service.missing ? "Gahshomar" : ""
  // On a bar at the left or right: the day, the month and the year under each other.
  readonly property var lines: text.split(" ")

  // What Omarchy asks of a widget with a panel (Bar.qml: findPanelWidget, requestPopout).
  readonly property bool opened: panel.opened
  readonly property bool popoutSwitchClosing: panel.popoutSwitchClosing
  readonly property real openPanelIndicatorWidth: button.labelWidth
  readonly property real openPanelIndicatorHeight: Math.max(Style.space(10), Math.round(Style.bar.iconSlot * 0.55))
  // On a side bar the mark goes beside the day: the month's name needs the whole width.
  readonly property Item openPanelIndicatorItem: vertical && opened ? dayLine : null
  property Item dayLine: null
  function open() { panel.open() }
  function close() { panel.close() }
  function toggle() { panel.toggle() }
  function closeForPopoutSwitch() { panel.closeForPopoutSwitch() }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Service {
    id: service
    onChanged: {
      ask("Labels", [""], function(words) { root.words = words })
      ask("Today", [""], function(today) {
        root.today = today
        panel.refresh()
      })
    }
  }

  MonthPanel {
    id: panel
    bar: root.bar
    settings: root.settings
    anchorItem: button
    hostWidget: root
    service: service
    today: root.today
    words: root.words
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.vertical ? "" : root.text
    labelVisible: !root.vertical
    hasVisualContent: root.text !== ""
    fixedHeight: root.vertical ? stack.implicitHeight : -1
    horizontalMargin: 8.75
    tooltipText: root.today ? root.today.long : service.missing ? "Install the Gahshomar app: gahshomar.org" : ""
    onPressed: root.toggle()

    Column {
      id: stack
      visible: root.vertical
      anchors.horizontalCenter: parent.horizontalCenter

      Repeater {
        model: root.lines

        Item {
          id: line
          required property string modelData
          required property int index
          Component.onCompleted: if (index === 0) root.dayLine = line
          // A name wider than the bar turns sideways; nothing is cut.
          readonly property bool sideways: word.implicitWidth > button.barSize - Style.space(1)

          width: button.barSize
          height: sideways ? word.implicitWidth + Style.space(8) : Style.bar.iconSlot

          Text {
            id: word
            anchors.centerIn: parent
            rotation: line.sideways ? 90 : 0
            text: line.modelData
            color: button.foreground
            font.family: button.fontFamily
            font.pixelSize: line.modelData.length > 3 ? button.fontSize * 0.9 : button.fontSize
            renderType: line.sideways ? Text.QtRendering : Text.NativeRendering
          }
        }
      }
    }
  }
}
