// The applet's Open, New Event and Settings when the app is a Flatpak: no `gahshomar` or
// `gahshomar-kde` on PATH. tests/applet-open.sh runs this with qmltestrunner on a private
// session bus, where a stand-in for the app writes how it was started to a file and then stops
// the D-Bus service, so that the next press finds nothing of the app running.
import QtCore
import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.dbus as DBus
import "../org.gahshomar.gahshomar.applet/contents/ui"

Item {
    width: Kirigami.Units.gridUnit * 34
    height: Kirigami.Units.gridUnit * 28

    Service { id: svc }
    FullView { id: view; anchors.fill: parent; applet: svc }
    SignalSpy { id: closed; target: svc; signalName: "opened" }

    TestCase {
        name: "open"
        when: windowShown

        readonly property string note: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/applet-starts"
        property bool serviceRuns: true

        // The lines the stand-in has written so far.
        function starts() {
            const r = new XMLHttpRequest()
            r.open("GET", note, false)
            r.send()
            return r.responseText.split("\n").filter(l => l)
        }
        function serviceStopped() {
            serviceRuns = true
            tryVerify(() => {
                DBus.SessionBus.asyncCall({ service: "org.freedesktop.DBus", path: "/org/freedesktop/DBus", iface: "org.freedesktop.DBus",
                                            member: "NameHasOwner", arguments: [svc.service] },
                    reply => serviceRuns = Boolean(reply.value), () => {})
                return !serviceRuns
            }, 5000, "the service is not running")
        }
        function press(button, expected) {
            const n = starts().length
            closed.clear()
            mouseClick(findChild(view, button))
            tryVerify(() => starts().length > n, 10000, button + " starts the app")
            compare(starts()[n], expected, button)
            compare(closed.count, 1, button + " closes the popup")
        }

        function test_open() {
            tryVerify(() => view.grid !== null && svc.today !== null, 10000, "D-Bus starts the service for the dates")
            tryVerify(() => view.coming.length > 0, 10000, "what is coming up is there")
            // The cells just made get their places with the next layout: until then a click meets another day.
            verify(waitForPolish(view.Window.window), "the month is laid out")
            mouseClick(findChild(view, "day-2026-12-21"))
            tryVerify(() => view.day !== null, 5000, "a day is picked")
            compare(view.day.iso, "2026-12-21", "the day clicked is the one picked")
            press("openBtn", "2026-12-21")
            serviceStopped()
            press("newBtn", "--new=2026-12-21")
            serviceStopped()
            press("openBtn", "2026-12-21")
            serviceStopped()
            press("settingsBtn", "--settings")
            serviceStopped()
            svc.openApp("") // the applet's right-click menu
            tryVerify(() => starts().length === 5, 10000, "Open in the menu starts the app")
            compare(starts()[4], "(today)")
            serviceStopped()
            svc.openApp("--new")
            tryVerify(() => starts().length === 6, 10000, "New Event in the menu starts the app")
            compare(starts()[5], "--new")
        }
    }
}
