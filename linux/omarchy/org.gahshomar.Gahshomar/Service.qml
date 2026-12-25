import QtQuick
import Quickshell.Io

// Gahshomar's D-Bus service, through `gahshomar applet` (linux/cli/src/applet.rs): the shell
// can start programs but not call D-Bus itself. While it runs, the app's own tray icon
// steps aside. It ends with the widget.
Item {
  id: root

  // Without the app there is nothing to show; asked again every half minute.
  property bool missing: false
  property var waiting: ({})
  property int lastId: 0

  // The date, the events, the settings or the language may be new.
  signal changed()

  function ask(call, args, done, failed) {
    if (!helper.running) return
    var id = ++lastId
    waiting[id] = { done: done, failed: failed }
    helper.write(JSON.stringify({ id: id, call: call, args: args }) + "\n")
  }

  function hear(line) {
    var answer
    try { answer = JSON.parse(line) } catch (e) { return }
    if (answer.changed) {
      root.changed()
      return
    }
    var asked = waiting[answer.id]
    delete waiting[answer.id]
    if (!asked) return
    if (answer.error === undefined) asked.done(answer.data)
    else if (asked.failed) asked.failed(answer.error)
  }

  Process {
    id: helper
    command: ["gahshomar", "applet"]
    running: true
    stdinEnabled: true
    stdout: SplitParser { onRead: function(line) { root.hear(line) } }
    onStarted: {
      root.missing = false
      root.changed()
    }
    // Also when it could not be started at all.
    onRunningChanged: {
      if (running) return
      root.waiting = ({})
      again.restart()
    }
  }

  // An update of the app ends it; it is back within seconds. If not, the app is not there.
  Timer {
    id: again
    interval: root.missing ? 30000 : 2000
    onTriggered: {
      root.missing = true
      helper.running = true
    }
  }
}
