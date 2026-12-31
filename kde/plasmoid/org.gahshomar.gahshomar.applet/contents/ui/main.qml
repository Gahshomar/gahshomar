// Gahshomar's Plasma applet. On the panel: today's Persian month over its day.
// Opened (or on the desktop): the selected day in both calendars, a month that switches between the Persian
// and Gregorian calendars, and what is coming up (FullView.qml). Dates come from Service.qml.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root

    Service {
        id: svc
        onOpened: root.expanded = false
    }
    onExpandedChanged: function() { if (root.expanded) svc.refresh() }

    Plasmoid.icon: "org.gahshomar.Gahshomar"
    Plasmoid.title: svc.rtl ? "گاه‌شمار" : "Gahshomar"
    toolTipMainText: svc.today ? svc.today.long : Plasmoid.title
    toolTipSubText: ""
    switchWidth: Kirigami.Units.gridUnit * 14
    switchHeight: Kirigami.Units.gridUnit * 14

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: svc.t("openApp")
            icon.name: "org.gahshomar.Gahshomar"
            onTriggered: svc.openApp("")
        },
        PlasmaCore.Action {
            text: svc.t("newEv")
            icon.name: "list-add"
            onTriggered: svc.openApp("--new")
        }
    ]

    compactRepresentation: PanelDate {
        month: svc.today ? svc.today.month : ""
        day: svc.today ? svc.today.day : ""
        vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        onClicked: root.expanded = !root.expanded
    }

    fullRepresentation: FullView {
        applet: svc
        onDesktop: Plasmoid.formFactor === PlasmaCore.Types.Planar
    }
}
