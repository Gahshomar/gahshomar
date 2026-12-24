// The outline around the control the tour is on. On a narrow window the page scrolls to it first.
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: layer
    required property var tour
    readonly property var target: tour.running ? tour.target : null
    property rect box: Qt.rect(0, 0, 0, 0)

    // The scrolling page a control sits in, if any (not the control's own list).
    function pageOf(it) {
        for (let p = it.parent; p; p = p.parent)
            if (p.contentY !== undefined && p.contentHeight > p.height + 1) return p
        return null
    }
    function reveal() {
        const f = target ? pageOf(target) : null
        if (!f) return
        const y = target.mapToItem(f.contentItem, 0, 0).y, m = Kirigami.Units.gridUnit
        if (y - m < f.contentY || y + target.height + m > f.contentY + f.height)
            f.contentY = Math.max(0, Math.min(f.contentHeight - f.height, y - m))
    }
    function place() {
        if (!target) return
        const p = target.mapToItem(layer, 0, 0)
        // A list that is taller than its rows: only the rows.
        const h = target.contentHeight > 0 ? Math.min(target.height, target.contentHeight) : target.height
        let top = p.y - 3, bottom = p.y + h + 3
        const f = pageOf(target)
        if (f) { // only the part of it that is on screen
            const y = f.mapToItem(layer, 0, 0).y
            top = Math.max(top, y); bottom = Math.min(bottom, y + f.height)
        }
        const pad = target.contentHeight > 0 ? 8 : 3, left = Math.max(1, p.x - pad) // rows reach the list's very edge
        box = Qt.rect(left, top, Math.min(width - 1, p.x + target.width + pad) - left, Math.min(height - 1, bottom) - top)
    }
    onTargetChanged: { Qt.callLater(reveal); Qt.callLater(place) }
    // Follows it while the strip opens, the window is resized or the page scrolls.
    Timer { interval: 50; repeat: true; running: layer.target !== null; onTriggered: layer.place() }

    Rectangle {
        objectName: "tourFrame"
        visible: layer.target !== null && layer.box.height > 0
        x: layer.box.x; y: layer.box.y
        width: layer.box.width; height: layer.box.height
        color: "transparent"
        border.color: Kirigami.Theme.focusColor
        border.width: 2
        radius: Kirigami.Units.cornerRadius
    }
}
