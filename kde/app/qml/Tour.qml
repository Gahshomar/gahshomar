// The guided tour: a strip under the toolbar (KDE's own message for a page's header), one control
// or idea per step. It covers nothing; TourFrame outlines exactly the control its text names.
// Shown once on the first run, and again from the menu or Settings.
import QtQuick
import org.kde.kirigami as Kirigami

Kirigami.InlineMessage {
    id: tour
    objectName: "tour"
    property bool running: false
    property int i: 0
    // Steps whose control is on screen in this layout.
    readonly property var steps: root.tourSteps.filter(s => { const t = root.targets[s.id]; return t && t.visible && t.width > 0 })
    readonly property var step: steps[Math.min(i, steps.length - 1)]
    readonly property var target: step ? root.targets[step.id] : null
    function begin() { i = 0; running = true }
    function end() { running = false; root.act("toured") }
    function go(d) { const n = i + d; if (n >= steps.length) end(); else if (n >= 0) i = n }

    visible: running
    position: Kirigami.InlineMessage.Position.Header
    type: Kirigami.MessageType.Information
    showCloseButton: false
    text: step ? "<b>" + step.title + "</b> &nbsp;" + step.body + " &nbsp;(" + step.count + ")" : ""
    actions: [
        Kirigami.Action { objectName: "tourSkip"; text: root.t("tourSkip"); displayHint: Kirigami.DisplayHint.KeepVisible; onTriggered: tour.end() },
        Kirigami.Action { objectName: "tourPrev"; text: root.t("tourPrev"); enabled: tour.i > 0; displayHint: Kirigami.DisplayHint.KeepVisible; onTriggered: tour.go(-1) },
        Kirigami.Action { objectName: "tourNext"; text: tour.i + 1 >= tour.steps.length ? root.t("tourDone") : root.t("tourNext"); displayHint: Kirigami.DisplayHint.KeepVisible; onTriggered: tour.go(1) }
    ]
}
