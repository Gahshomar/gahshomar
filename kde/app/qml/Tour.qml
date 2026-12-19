// The guided tour: one control or idea per step; each step frames exactly the control its
// text names and shows its card beside it (a Kirigami InlineMessage). Shown once on the first
// run, and again from the menu or Settings.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: tour
    objectName: "tour"
    parent: QQC2.Overlay.overlay
    anchors.fill: parent
    visible: running
    z: 1000
    property bool running: false
    property int i: 0
    // Steps whose control is on screen in this layout.
    readonly property var steps: root.tourSteps.filter(s => { const t = root.targets[s.id]; return t && t.visible && t.width > 0 })
    readonly property var step: steps[Math.min(i, steps.length - 1)]
    readonly property var target: step ? root.targets[step.id] : null
    property rect box: Qt.rect(0, 0, 0, 0)

    function place() {
        if (!target) return
        const p = target.mapToItem(tour, 0, 0)
        box = Qt.rect(p.x, p.y, target.width, target.height)
    }
    function begin() { i = 0; running = true; Qt.callLater(place) }
    function end() { running = false; root.act("toured") }
    function go(d) { const n = i + d; if (n >= steps.length) end(); else if (n >= 0) { i = n; Qt.callLater(place) } }
    onTargetChanged: place()
    Connections { target: root; function onWidthChanged() { tour.place() } function onHeightChanged() { tour.place() } }
    Timer { interval: 250; repeat: true; running: tour.running; onTriggered: tour.place() }

    // Clicks outside the card do nothing while the tour runs.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }

    // The frame around the control the step is about.
    Rectangle {
        objectName: "tourFrame"
        x: tour.box.x - 3; y: tour.box.y - 3
        width: tour.box.width + 6; height: tour.box.height + 6
        color: Qt.alpha(Kirigami.Theme.highlightColor, 0.12)
        border.color: Kirigami.Theme.highlightColor
        border.width: 2
        radius: Kirigami.Units.cornerRadius + 2
    }

    Kirigami.InlineMessage {
        id: card
        objectName: "tourCard"
        LayoutMirroring.enabled: root.v.rtl
        LayoutMirroring.childrenInherit: true
        readonly property real gap: Kirigami.Units.largeSpacing
        width: Math.min(Kirigami.Units.gridUnit * 22, tour.width - 2 * gap)
        // Below the control when there is room, else above it, else beside it.
        readonly property bool below: tour.box.y + tour.box.height + gap + height <= tour.height
        readonly property bool above: tour.box.y - gap - height >= 0
        x: Math.max(gap, Math.min(tour.width - width - gap, tour.box.x + tour.box.width / 2 - width / 2))
        y: below ? tour.box.y + tour.box.height + gap
         : above ? tour.box.y - gap - height
         : Math.max(gap, Math.min(tour.height - height - gap, tour.box.y))
        visible: true
        type: Kirigami.MessageType.Information
        showCloseButton: false
        text: tour.step ? "<b>" + tour.step.title + "</b> &nbsp;<small>" + tour.step.count + "</small><br>" + tour.step.body : ""
        actions: [
            Kirigami.Action { text: root.t("tourSkip"); icon.name: "dialog-close"; displayHint: Kirigami.DisplayHint.KeepVisible; onTriggered: tour.end() },
            Kirigami.Action { text: root.t("tourPrev"); icon.name: root.v.rtl ? "go-next" : "go-previous"; enabled: tour.i > 0; displayHint: Kirigami.DisplayHint.KeepVisible; onTriggered: tour.go(-1) },
            Kirigami.Action {
                text: tour.i + 1 >= tour.steps.length ? root.t("tourDone") : root.t("tourNext")
                icon.name: root.v.rtl ? "go-previous" : "go-next"
                displayHint: Kirigami.DisplayHint.KeepVisible
                onTriggered: tour.go(1)
            }
        ]
        Rectangle { anchors.fill: parent; z: -1; radius: Kirigami.Units.cornerRadius; color: Kirigami.Theme.backgroundColor }
    }
}
