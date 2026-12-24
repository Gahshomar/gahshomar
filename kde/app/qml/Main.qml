// The main window: quick date controls and the month on top, pinned dates under the month,
// the selected day with its events in a column at the end. Very wide windows get three panes
// (month | pinned dates | selected day); narrow ones stack everything in one scrolling column.
// The panes are split by SplitView handles; their widths are remembered.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.gahshomar.kde

Kirigami.ApplicationWindow {
    id: root

    // Everything on screen comes from the model as one JSON object.
    readonly property var v: JSON.parse(Backend.view)
    readonly property var tourSteps: JSON.parse(Backend.tour)
    function t(k) { return v.t[k] !== undefined ? v.t[k] : k }
    function act(name, arg) { return JSON.parse(Backend.act(name, JSON.stringify(arg === undefined ? null : arg))) }

    // Layout breakpoints, in pixels at the current scale (Kirigami gridUnit is 18 px at 1x).
    readonly property bool three: width >= Kirigami.Units.gridUnit * 80
    readonly property bool narrow: width < Kirigami.Units.gridUnit * 42

    // Items the tour and the UI tests point at, by name.
    property var targets: ({})
    // A new object each time, so what depends on it (the tour's steps) follows a new layout.
    function register(name, item) { const m = Object.assign({}, targets); m[name] = item; targets = m }

    title: t("app")
    // The same name for dialogs and the task manager; Qt adds a differing one to every title.
    Binding { target: Qt.application; property: "displayName"; value: root.title }
    width: Kirigami.Units.gridUnit * 62
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 18
    minimumHeight: Kirigami.Units.gridUnit * 22
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.initialPage: Kirigami.Page {
        id: page
        padding: 0
        globalToolBarStyle: Kirigami.ApplicationHeaderStyle.None
        Loader {
            anchors.fill: parent
            LayoutMirroring.enabled: root.v.rtl
            LayoutMirroring.childrenInherit: true
            sourceComponent: root.narrow ? stacked : root.three ? threePanes : twoPanes
        }
    }

    // Midnight, resume, time zone changes, and edits made by the GTK app.
    Timer { interval: 5000; running: true; repeat: true; onTriggered: Backend.tick() }

    function newEvent() { eventDialog.openFor("") }
    // From the command line or the Plasma applet: a day to show, "--new" for the editor on
    // the selected day, or "--new=YYYY-MM-DD" for the editor on that day.
    function activate(arg) {
        const day = /^--new=(\d{4}-\d{2}-\d{2})$/.exec(arg)
        if (day) { act("select", day[1]); newEvent() }
        else if (arg === "--new") newEvent()
        else if (arg === "--settings") settings()
        else if (/^\d{4}-\d{2}-\d{2}$/.test(arg)) act("select", arg)
        root.raise()
        root.requestActivate()
    }
    function editEvent(id) { eventDialog.openFor(id) }
    function exportIcs() { exportDialog.openDialog() }
    function settings() { settingsDialog.openDialog() }
    // Closes open menus and popups (the test driver uses it between pictures).
    function closePopups() {
        for (const k of ["monthPopup", "yearBox"]) {
            const p = targets[k]
            if (p && p.popup) p.popup.close(); else if (p && p.close) p.close()
        }
    }
    function notify(msg) { if (msg) showPassiveNotification(msg) }

    // Keyboard: Page Up/Down change the month, Ctrl+T goes to today, Ctrl+N adds an event.
    Shortcut { sequence: StandardKey.MoveToPreviousPage; onActivated: root.act("prev") }
    Shortcut { sequence: StandardKey.MoveToNextPage; onActivated: root.act("next") }
    Shortcut { sequence: "Ctrl+T"; onActivated: root.act("today") }
    Shortcut { sequence: StandardKey.New; onActivated: root.newEvent() }
    Shortcut { sequence: StandardKey.Preferences; onActivated: root.settings() }

    // Split views do not mirror: in Persian the panes are put in the opposite order, so the
    // month stays at the start (right) and the selected day at the end (left).
    function orderPanes(split, panes) {
        const want = v.rtl ? panes.slice().reverse() : panes
        for (let i = 0; i < want.length; i++)
            for (let j = i + 1; j < split.count; j++)
                if (split.itemAt(j) === want[i]) split.moveItem(j, i)
    }

    // Two panes: the month with pinned dates under it, and the selected day at the end.
    Component {
        id: twoPanes
        QQC2.SplitView {
            id: split
            orientation: Qt.Horizontal
            readonly property bool rtl: root.v.rtl
            onRtlChanged: root.orderPanes(split, [main2, side2])
            Component.onCompleted: root.orderPanes(split, [main2, side2])
            ColumnLayout {
                id: main2
                QQC2.SplitView.fillWidth: true
                QQC2.SplitView.minimumWidth: Kirigami.Units.gridUnit * 22
                spacing: 0
                QuickControls { Layout.fillWidth: true; showToday: true }
                MonthGrid { Layout.fillWidth: true; compact: true }
                Kirigami.Separator { Layout.fillWidth: true }
                PinsTable { Layout.fillWidth: true; Layout.fillHeight: true }
            }
            DayColumn {
                id: side2
                QQC2.SplitView.preferredWidth: root.v.state.side > 0 ? root.v.state.side : Kirigami.Units.gridUnit * 20
                QQC2.SplitView.minimumWidth: Kirigami.Units.gridUnit * 16
                QQC2.SplitView.maximumWidth: Kirigami.Units.gridUnit * 40
            }
            onResizingChanged: if (!resizing) root.act("setWidths", { side: side2.width })
        }
    }

    // Three panes on very wide windows: month | pinned dates | selected day.
    Component {
        id: threePanes
        QQC2.SplitView {
            id: split3
            orientation: Qt.Horizontal
            readonly property bool rtl: root.v.rtl
            onRtlChanged: root.orderPanes(split3, [monthPane, pins3, side3])
            Component.onCompleted: root.orderPanes(split3, [monthPane, pins3, side3])
            ColumnLayout {
                id: monthPane
                QQC2.SplitView.preferredWidth: root.v.state.month3 > 0 ? root.v.state.month3 : Kirigami.Units.gridUnit * 21
                QQC2.SplitView.minimumWidth: Kirigami.Units.gridUnit * 18
                spacing: 0
                QuickControls { Layout.fillWidth: true; showToday: false; stackNav: true }
                MonthGrid { Layout.fillWidth: true; compact: true }
                Item { Layout.fillHeight: true }
            }
            PinsTable {
                id: pins3
                pane: true
                QQC2.SplitView.fillWidth: true
                QQC2.SplitView.minimumWidth: Kirigami.Units.gridUnit * 34
            }
            DayColumn {
                id: side3
                QQC2.SplitView.preferredWidth: root.v.state.side3 > 0 ? root.v.state.side3 : Kirigami.Units.gridUnit * 20
                QQC2.SplitView.minimumWidth: Kirigami.Units.gridUnit * 16
                QQC2.SplitView.maximumWidth: Kirigami.Units.gridUnit * 36
            }
            onResizingChanged: if (!resizing) root.act("setWidths", { month3: monthPane.width, side3: side3.width })
        }
    }

    // Narrow windows: one scrolling column.
    Component {
        id: stacked
        Flickable {
            id: sv
            readonly property real availableWidth: width - (vbar.visible ? vbar.width : 0)
            contentWidth: availableWidth
            contentHeight: stack.implicitHeight
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            QQC2.ScrollBar.vertical: QQC2.ScrollBar { id: vbar }
            ColumnLayout {
                id: stack
                width: sv.availableWidth
                x: root.v.rtl && vbar.visible ? vbar.width : 0 // the scroll bar is on the left in Persian
                spacing: 0
                QuickControls { Layout.fillWidth: true; showToday: true }
                MonthGrid { Layout.fillWidth: true; compact: true }
                Kirigami.Separator { Layout.fillWidth: true }
                DayColumn { Layout.fillWidth: true; embedded: true }
                Kirigami.Separator { Layout.fillWidth: true }
                PinsTable { Layout.fillWidth: true; embedded: true }
            }
        }
    }

    EventDialog { id: eventDialog }
    ExportDialog { id: exportDialog }
    SettingsDialog { id: settingsDialog }
    Tour { id: tour }
    Driver { id: driver }

    Component.onCompleted: {
        if (Backend.drive_script() !== "") driver.start(Backend.drive_script())
        else if (!v.state.toured) Qt.callLater(tour.begin)
    }
}
