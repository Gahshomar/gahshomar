// The applet's link to Gahshomar: the D-Bus service for dates (`gahshomar service`, which
// D-Bus starts on demand and which reads the same events and settings as the app), and the
// app itself (`gahshomar-kde`) for buttons. Kept apart from main.qml so tests can run the
// views without a Plasma shell.
import QtQuick
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.workspace.dbus as DBus

Item {
    id: root
    // Set by main.qml: openApp() closes the popup through it.
    signal opened()

    readonly property string service: "org.gahshomar.Gahshomar.Service"
    readonly property string objectPath: "/org/gahshomar/Gahshomar/Service"
    readonly property string iface: "org.gahshomar.Gahshomar.Service1"

    // "fa" or "en": the language saved in Gahshomar's settings.
    property string lang: Qt.locale().name.startsWith("fa") || Qt.locale().name.startsWith("prs") ? "fa" : "en"
    readonly property bool rtl: lang === "fa"
    property var today: null          // the service's Today answer
    property string todayMonth: ""    // today's Persian month name
    property string todayLabel: ""    // today's Persian day number, in the language's digits
    property bool reachable: true     // false when the service cannot be reached

    readonly property var strings: ({
        en: { persian: "Persian", gregorian: "Gregorian", today: "Today", coming: "Coming up",
              noUp: "Nothing coming up.", newEv: "New Yearly Event", openApp: "Open Gahshomar",
              settings: "Settings", prev: "Previous month", next: "Next month", month: "Month", year: "Year",
              missing: "Gahshomar is not installed", missingSub: "This widget shows dates from the Gahshomar app. Install it from your distribution or from gahshomar.org." },
        fa: { persian: "شمسی", gregorian: "میلادی", today: "امروز", coming: "پیش رو",
              noUp: "چیزی در پیش نیست.", newEv: "رویداد سالانهٔ تازه", openApp: "باز کردن گاه‌شمار",
              settings: "تنظیمات", prev: "ماه قبل", next: "ماه بعد", month: "ماه", year: "سال",
              missing: "گاه‌شمار نصب نیست", missingSub: "این ابزارک تاریخ‌ها را از برنامهٔ گاه‌شمار می‌گیرد. آن را از توزیع خود یا gahshomar.org نصب کنید." }
    })
    function t(key) { return strings[lang][key] }

    // One call to the service; `done` gets the parsed JSON answer.
    function call(member, args, done) {
        DBus.SessionBus.asyncCall({ service: service, path: objectPath, iface: iface, member: member, arguments: args },
            reply => { reachable = true; if (done) done(JSON.parse(reply.value)) },
            error => { reachable = false; console.warn("gahshomar:", member, error && error.message ? error.message : error) })
    }

    function refresh() {
        DBus.SessionBus.asyncCall({ service: service, path: objectPath, iface: "org.freedesktop.DBus.Properties",
                                    member: "Get", arguments: [iface, "Lang"] },
            reply => {
                const l = String(reply.value)
                if (l === "fa" || l === "en") lang = l
                call("Today", [lang], d => {
                    today = d
                    call("MonthGrid", ["persian", d.persian.y, d.persian.m, lang], m => {
                        todayMonth = m.monthName
                        const cell = m.days.find(c => c.today)
                        todayLabel = cell ? cell.label : ""
                    })
                    dateChanged()
                })
            },
            () => { reachable = false })
    }
    // The opened view resets to today and reloads.
    signal dateChanged()

    // Shows the app: on a day (YYYY-MM-DD), with "--new" or "--new=YYYY-MM-DD" for the
    // event editor, or with "--settings". A running app is asked over D-Bus; otherwise it is started with the argument.
    // (While a started app runs, its command stays connected below, so asking again by the same
    // command would do nothing.)
    function openApp(arg) {
        DBus.SessionBus.asyncCall({ service: "org.gahshomar.Gahshomar.Kde", path: "/org/gahshomar/Gahshomar/Kde",
                                    iface: "org.gahshomar.Gahshomar.Kde1", member: "Activate", arguments: [arg] },
            () => {},
            () => runner.connectSource("gahshomar-kde" + (arg ? " " + arg : "")))
        root.opened()
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }

    // The service says when the day turns (midnight, resume, time zone) and when events or
    // settings change; a slow timer covers a service that was restarted in between.
    DBus.SignalWatcher {
        busType: DBus.BusType.Session
        service: root.service
        path: root.objectPath
        iface: root.iface
        function dbusDayChanged(iso) { root.refresh() }
        function dbusEventsChanged() { root.refresh() }
    }
    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: refresh()

}
