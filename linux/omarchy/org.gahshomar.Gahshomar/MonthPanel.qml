import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons // Qt 6.12 has a Color of its own
import qs.Ui

// The month behind the date: Persian or Gregorian, the picked day's Persian date on top,
// what is coming up, and the way to the app. All dates and words come from the app.
Panel {
  id: root
  moduleName: "org.gahshomar.Gahshomar"
  ipcTarget: "org.gahshomar.Gahshomar"

  property var service: null
  property var today: null
  property var words: null
  property Item anchorItem: null
  // The bar knows the widget in its slot, not this panel inside it.
  property var hostWidget: null

  readonly property int comingDays: 60
  readonly property int comingShown: 4

  property string calendar: "persian"
  property var picked: null // the picked day
  property var month: null // the month on screen
  property var cells: []
  property var coming: []
  // The answer to an older question must not replace a newer one's.
  property int asked: 0

  readonly property bool rtl: words ? words.rtl === true : false
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  // Fainter by opacity: a darker shade would stand out more, not less, in a light theme.
  readonly property color quiet: Util.alpha(foreground, 0.62)
  readonly property color faint: Util.alpha(foreground, 0.42)
  property color eventColor: Commons.Color.accent
  property color occasionColor: Commons.Color.urgent

  readonly property int cellWidth: Style.space(52)
  readonly property int cellHeight: Style.space(34)
  readonly property int cellSpacing: Style.space(2)
  readonly property int gridWidth: cellWidth * 7 + cellSpacing * 6

  function word(key) { return words && words[key] ? words[key] : "" }

  function open() {
    if (!today) return
    reset()
    controller.show()
  }

  function close() {
    monthPicker.close()
    yearPicker.close()
    controller.hide()
  }

  function switchPanel(direction) {
    return bar && typeof bar.switchPanelFrom === "function" ? bar.switchPanelFrom(hostWidget, direction) : false
  }

  // Back to today's Persian month: the panel opens on the Persian date.
  function reset() {
    calendar = "persian"
    goTo(today.iso)
  }

  // A new day, or new events or settings.
  function refresh() {
    if (opened && picked) goTo(picked.iso)
    else reset()
  }

  // Picks a day and shows its month.
  function goTo(iso) {
    service.ask("Day", [iso, "persian", ""], function(day) {
      picked = day
      show(day[calendar].y, day[calendar].m, 0)
    })
  }

  // Shows a month; with `day`, picks that day of it, or its last.
  function show(year, number, day) {
    var question = ++asked
    service.ask("MonthGrid", [calendar, year, number, ""], function(shown) {
      // Always six weeks, so the panel keeps its height: the rest is from the next month.
      var next = number === 12 ? [year + 1, 1] : [year, number + 1]
      var draw = function(more) {
        if (question !== asked) return
        var last = shown.days[shown.days.length - 1].iso
        var after = more.filter(function(d) { return d.iso > last }).map(function(d) {
          return { iso: d.iso, label: d.label, inMonth: false, today: d.today, events: d.events, occasions: d.occasions }
        })
        month = shown
        cells = shown.days.concat(after).slice(0, 42)
        if (day > 0) pickInMonth(day)
      }
      service.ask("MonthGrid", [calendar, next[0], next[1], ""], function(m) { draw(m.days) }, function() { draw([]) })
    })
    service.ask("ComingUp", [comingDays, ""], function(items) { coming = items.slice(0, comingShown) })
  }

  function pickInMonth(day) {
    var days = month.days.filter(function(d) { return d.inMonth })
    pick(days[Math.min(day, days.length) - 1].iso)
  }

  function pick(iso) {
    service.ask("Day", [iso, "persian", ""], function(day) { picked = day })
  }

  function setCalendar(name) {
    calendar = name
    goTo(picked.iso)
  }

  function stepMonth(by) {
    if (!month) return
    var months = month.year * 12 + month.month - 1 + by
    show(Math.floor(months / 12), months % 12 + 1, 0)
  }

  function stepDay(by) {
    if (!picked) return
    var day = new Date(picked.iso + "T00:00:00Z")
    day.setUTCDate(day.getUTCDate() + by)
    goTo(day.toISOString().slice(0, 10))
  }

  function openApp(what) {
    close()
    Quickshell.execDetached(["gahshomar", "open", what])
  }

  // The theme's orange and magenta, which the shell's own palette leaves out.
  FileView {
    id: themeFile
    path: Commons.Color.currentThemePath + "/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var of = function(name, otherwise) {
        var found = text().match(new RegExp("^" + name + "\\s*=\\s*\"(#[0-9A-Fa-f]{6})\"", "m"))
        return found ? found[1] : otherwise
      }
      root.eventColor = of("orange", Commons.Color.accent)
      root.occasionColor = of("magenta", Commons.Color.urgent)
    }
  }
  // A theme change replaces the folder, which the file's own watch can miss.
  Connections {
    target: Commons.Color
    function onBackgroundChanged() { themeFile.reload() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: keys
    contentWidth: panel.fittedContentWidth(root.gridWidth + panel.padding * 2 + Border.left(panel.borderSpec) + Border.right(panel.borderSpec))
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      // The arrows follow our language, not Omarchy's.
      LayoutMirroring.enabled: false
      blocked: monthPicker.popupOpen || yearPicker.popupOpen
      onMoveRequested: function(dx, dy) { root.stepDay((root.rtl ? -dx : dx) + dy * 7) }
      onReturnRequested: root.openApp(root.picked.iso)
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(key) {
        if (key === "[") root.stepMonth(-1)
        else if (key === "]") root.stepMonth(1)
        else if (key === "{") root.stepMonth(-12)
        else if (key === "}") root.stepMonth(12)
        else if (key === "t") root.goTo(root.today.iso)
        else if (key === "c") root.setCalendar(root.calendar === "persian" ? "gregorian" : "persian")
      }

      Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: interactive // else it would cut a hairline off a border at the edge
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: content
          width: parent.width
          spacing: Style.space(8)
          LayoutMirroring.enabled: root.rtl
          LayoutMirroring.childrenInherit: true

          Column {
            width: parent.width

            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: !root.picked || !root.today ? "" : root.picked.iso === root.today.iso ? root.word("today") : root.picked.other
              color: root.quiet
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
              text: root.picked ? root.picked.weekday + " " + root.picked.long : ""
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.displayLarge
              font.bold: true
            }
          }

          Item {
            width: parent.width
            height: calendars.height

            ButtonGroup {
              id: calendars
              anchors.left: parent.left
              focusable: false
              options: [{ value: "persian", label: root.word("persian") }, { value: "gregorian", label: root.word("gregorian") }]
              value: root.calendar
              foreground: root.foreground
              fontFamily: root.fontFamily
              onChanged: function(value) { root.setCalendar(value) }
            }

            Button {
              anchors.right: parent.right
              text: root.word("today")
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.goTo(root.today.iso)
            }
          }

          Item {
            width: parent.width
            height: monthPicker.height

            PanelActionButton {
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              iconText: root.rtl ? "󰅂" : "󰅁"
              tooltipText: root.word("previousMonth")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.stepMonth(-1)
            }

            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(8)

              Picker {
                id: monthPicker
                options: root.month ? root.month.months : []
                current: root.month ? root.month.month - 1 : 0
                columns: 3
                mirrored: root.rtl
                foreground: root.foreground
                fontFamily: root.fontFamily
                onPopupOpenChanged: if (!popupOpen) keys.forceActiveFocus()
                onPicked: function(index) { root.show(root.month.year, index + 1, root.picked[root.calendar].d) }
              }

              Picker {
                id: yearPicker
                readonly property int first: root.month ? root.month.year - 60 : 0
                width: Style.space(100)
                optionWidth: Style.space(90)
                options: root.month ? Array.from({ length: 121 }, function(_, i) { return root.digits(yearPicker.first + i) }) : []
                current: 60
                mirrored: root.rtl
                foreground: root.foreground
                fontFamily: root.fontFamily
                onPopupOpenChanged: if (!popupOpen) keys.forceActiveFocus()
                onPicked: function(index) { root.show(first + index, root.month.month, root.picked[root.calendar].d) }
              }
            }

            PanelActionButton {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              iconText: root.rtl ? "󰅁" : "󰅂"
              tooltipText: root.word("nextMonth")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.stepMonth(1)
            }
          }

          Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.space(3)

            WheelHandler {
              onWheel: function(event) {
                if (event.angleDelta.y !== 0) root.stepMonth(event.angleDelta.y > 0 ? -1 : 1)
              }
            }

            Row {
              spacing: root.cellSpacing

              Repeater {
                model: root.month ? (root.rtl ? root.month.weekdaysNarrow : root.month.weekdays) : []

                Text {
                  required property string modelData
                  width: root.cellWidth
                  height: Style.space(16)
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  text: modelData.toUpperCase()
                  color: root.quiet
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.letterSpacing: root.rtl ? 0 : 1
                  font.bold: true
                }
              }
            }

            Grid {
              columns: 7
              columnSpacing: root.cellSpacing
              rowSpacing: Style.space(3)
              // Six weeks, also before the first month is there.
              height: root.cellHeight * 6 + rowSpacing * 5

              Repeater {
                model: root.cells

                Rectangle {
                  id: cell
                  required property var modelData
                  readonly property bool isPicked: root.picked !== null && modelData.iso === root.picked.iso

                  width: root.cellWidth
                  height: root.cellHeight
                  radius: Style.cornerRadius
                  color: isPicked ? Style.selectedFillFor(root.foreground, Commons.Color.accent)
                    : over.containsMouse ? Style.hoverFillFor(root.foreground, Commons.Color.accent) : "transparent"
                  // Today is outlined, as in Omarchy's own calendar.
                  border.width: modelData.today ? Style.spacing.hairline : 0
                  border.color: Style.normalBorderFor(root.foreground, Commons.Color.accent)

                  Text {
                    anchors.centerIn: parent
                    text: cell.modelData.label
                    color: cell.modelData.inMonth ? root.foreground : root.faint
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: cell.modelData.today
                  }

                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Style.space(4)
                    spacing: Style.space(2)

                    Dot { visible: cell.modelData.events > 0; size: Style.space(4); color: root.eventColor }
                    Dot { visible: cell.modelData.occasions > 0; size: Style.space(4); color: root.occasionColor }
                  }

                  MouseArea {
                    id: over
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pick(cell.modelData.iso)
                  }
                }
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          Text {
            anchors.left: parent.left
            text: root.word(root.coming.length > 0 ? "comingUp" : "nothingComingUp")
            color: root.quiet
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          Column {
            width: parent.width
            visible: root.coming.length > 0

            Repeater {
              model: root.coming

              Item {
                id: entry
                required property var modelData
                width: parent.width
                height: Math.max(Style.space(24), title.implicitHeight + Style.space(8))

                Dot {
                  id: dot
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  size: Style.space(6)
                  color: entry.modelData.kind === "occasion" ? root.occasionColor : root.eventColor
                }

                // A long name goes on over more lines.
                Text {
                  id: title
                  anchors.left: dot.right
                  anchors.right: when.left
                  anchors.leftMargin: Style.space(8)
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  horizontalAlignment: Text.AlignLeft
                  text: entry.modelData.title
                  textFormat: Text.PlainText
                  wrapMode: Text.Wrap
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }

                Text {
                  id: when
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  text: entry.modelData.inDays === 0 ? entry.modelData.inText
                    : entry.modelData.date + root.word("separator") + entry.modelData.inText
                  color: root.quiet
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          Column {
            width: parent.width

            Button {
              width: parent.width
              leftAlign: true
              text: root.word("openApp")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.openApp(root.picked.iso)
            }

            Button {
              width: parent.width
              leftAlign: true
              text: root.word("newEvent")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.openApp("--new")
            }
          }
        }
      }
    }
  }

  component Dot: Rectangle {
    property real size
    width: size
    height: size
    radius: size / 2
  }

  function digits(number) {
    return rtl ? String(number).replace(/\d/g, function(d) { return String.fromCharCode(0x06F0 + Number(d)) }) : String(number)
  }
}
