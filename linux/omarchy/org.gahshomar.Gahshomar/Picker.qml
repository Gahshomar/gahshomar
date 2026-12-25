import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons // Qt 6.12 has a Color of its own
import qs.Ui

// Choices in rows, behind a control that looks like Omarchy's Dropdown. (Dropdown itself has
// one column, and slides from its first choice to the chosen one: seconds in a list of years.)
BorderSurface {
  id: root

  property var options: []
  property int current: 0
  property int columns: 1
  property int rowsShown: 8
  property int optionWidth: Style.space(96)
  property bool mirrored: false
  property color foreground: Commons.Color.popups.text
  property string fontFamily: Style.font.family
  readonly property bool popupOpen: popup.opened

  signal picked(int index)

  readonly property bool _hot: hover.hovered || popup.opened

  implicitWidth: Style.space(150)
  implicitHeight: Style.spacing.controlHeight
  radius: Style.cornerRadius
  color: Style.controlFill(false, _hot, foreground, Commons.Color.accent)
  borderSpec: Border.controlSpec(_hot ? "hover-cursor" : "normal", foreground, Commons.Color.accent)

  function close() { popup.close() }

  HoverHandler { id: hover }

  Text {
    anchors.left: parent.left
    anchors.right: chevron.left
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: root.borderLeft + Style.spacing.controlPaddingX
    anchors.rightMargin: Style.spacing.md
    text: root.options[root.current] ?? ""
    horizontalAlignment: Text.AlignLeft
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
  }

  Text {
    id: chevron
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.rightMargin: root.borderRight + Style.spacing.controlGap
    text: "󰅀"
    color: Util.alpha(root.foreground, 0.8)
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: popup.opened ? popup.close() : popup.open()
  }

  Popup {
    id: popup
    readonly property var frame: Border.localOrSurfaceSpec("popups", "border", Commons.Color.popups.border, Commons.Color.popups.border, Style.normalBorderWidth)
    readonly property int inset: Style.spacing.labelGap

    // A grid wider than the control hangs over a little at its start.
    x: width <= root.width ? 0 : root.mirrored ? root.width - width + Style.space(20) : -Style.space(20)
    y: root.height + Style.spacing.xxs
    topPadding: Border.top(frame) + inset
    bottomPadding: Border.bottom(frame) + inset
    leftPadding: Border.left(frame) + inset
    rightPadding: Border.right(frame) + inset
    focus: true
    onOpened: {
      grid.currentIndex = root.current
      grid.positionViewAtIndex(root.current, GridView.Center)
      grid.forceActiveFocus()
    }

    background: BorderSurface {
      color: Commons.Color.popups.background
      borderSpec: popup.frame
      radius: Style.cornerRadius
    }

    contentItem: GridView {
      id: grid
      implicitWidth: cellWidth * root.columns
      implicitHeight: cellHeight * Math.min(root.rowsShown, Math.ceil(count / root.columns))
      cellWidth: root.optionWidth + Style.spacing.labelGap
      cellHeight: Style.space(34) + Style.spacing.labelGap
      layoutDirection: root.mirrored ? Qt.RightToLeft : Qt.LeftToRight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      highlightMoveDuration: 0
      model: root.options

      function pick(index) {
        popup.close()
        root.picked(index)
      }

      // The arrows are the grid's own; these are Omarchy's other keys.
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_J) moveCurrentIndexDown()
        else if (event.key === Qt.Key_K) moveCurrentIndexUp()
        else if (event.key === Qt.Key_H) moveCurrentIndexLeft()
        else if (event.key === Qt.Key_L) moveCurrentIndexRight()
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) pick(currentIndex)
        else return
        event.accepted = true
      }

      delegate: Button {
        required property string modelData
        required property int index
        width: root.optionWidth
        height: Style.space(34)
        text: modelData
        selected: index === root.current
        hasCursor: grid.activeFocus && grid.currentIndex === index && !selected
        foreground: root.foreground
        fontFamily: root.fontFamily
        onClicked: grid.pick(index)
      }
    }
  }
}
