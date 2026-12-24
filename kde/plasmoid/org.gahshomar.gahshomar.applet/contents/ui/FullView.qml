// The opened applet: the Persian date of today (or of the day tapped), the month with the
// Persian/Gregorian switch, a 3×4 month picker, the year, ‹ › and Today, then what is
// coming up. Wide enough, the list sits beside the month (as in the panel popup); narrower,
// under it (as on the desktop).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.extras as PlasmaExtras

PlasmaExtras.Representation {
    id: view
    required property var applet

    readonly property bool rtl: applet.rtl
    function t(k) { return applet.t(k) }

    property string calendar: "persian"
    property int year: 0
    property int month: 0
    property var grid: null       // MonthGrid answer
    property var day: null        // Day answer for the tapped day, null for today
    property var coming: []

    readonly property bool wide: width >= Kirigami.Units.gridUnit * 30
    readonly property string heading: day ? day.weekday + " " + day.long : (applet.today ? applet.today.long : "")

    // The footer's two buttons must fit side by side (large text makes them wider).
    readonly property real minWidth: Math.max(Kirigami.Units.gridUnit * 18, footerRow.implicitWidth + Kirigami.Units.largeSpacing * 2)
    // On the desktop the view is usually narrow and stacked: the month and a few coming days
    // must both show. (Not from `wide`: a minimum that follows the width would loop.)
    property bool onDesktop: false
    // Larger text needs more room: the grid unit does not follow the font size.
    FontMetrics { id: textFont; font: Kirigami.Theme.defaultFont }
    readonly property real textScale: Math.max(1, textFont.height / Kirigami.Units.gridUnit)
    readonly property real minHeight: Kirigami.Units.gridUnit * ((onDesktop ? 31 : 26) + 14 * (textScale - 1))
    Layout.minimumWidth: minWidth
    Layout.minimumHeight: minHeight
    Layout.preferredWidth: Kirigami.Units.gridUnit * 34
    Layout.preferredHeight: minHeight
    collapseMarginsHint: true

    LayoutMirroring.enabled: rtl
    LayoutMirroring.childrenInherit: true

    function digits(n) {
        const s = String(n)
        return applet.lang === "fa" ? s.replace(/[0-9]/g, c => "۰۱۲۳۴۵۶۷۸۹"[c]) : s
    }
    function load() {
        if (year === 0) return
        applet.call("MonthGrid", [calendar, year, month, applet.lang], g => grid = g)
    }
    function show(cal, y, m) {
        calendar = cal; year = y; month = m
        load()
    }
    function goToday() {
        const d = applet.today
        if (!d) return
        day = null
        show(calendar, d[calendar].y, d[calendar].m)
    }
    function step(n) {
        let m = month + n, y = year
        if (m < 1) { m = 12; y -= 1 }
        if (m > 12) { m = 1; y += 1 }
        show(calendar, y, m)
    }
    function setCalendar(cal) {
        if (cal === calendar || !applet.today) return
        calendar = cal
        locate(day ? day.iso : applet.today.iso)
    }
    // Shows the month that holds `iso` in the current calendar: a guess from today's month,
    // corrected by one month when the day falls just outside it.
    function locate(iso) {
        const d = applet.today[calendar]
        const days = Math.round((new Date(iso + "T12:00:00") - new Date(applet.today.iso + "T12:00:00")) / 86400000)
        let m = d.m + Math.floor((d.d - 1 + days) / 30.44), y = d.y
        y += Math.floor((m - 1) / 12); m = ((m - 1) % 12 + 12) % 12 + 1
        year = y; month = m
        applet.call("MonthGrid", [calendar, y, m, applet.lang], g => {
            const inside = g.days.filter(c => c.inMonth)
            if (iso < inside[0].iso) step(-1)
            else if (iso > inside[inside.length - 1].iso) step(1)
            else grid = g
        })
    }
    function select(iso) {
        if (applet.today && iso === applet.today.iso) { day = null; return }
        applet.call("Day", [iso, "persian", applet.lang], d => day = d)
    }

    Connections {
        target: view.applet
        function onDateChanged() {
            view.goToday()
            view.applet.call("ComingUp", [60, view.applet.lang], c => view.coming = c.slice(0, 6))
        }
    }
    Component.onCompleted: {
        goToday()
        applet.call("ComingUp", [60, applet.lang], c => coming = c.slice(0, 6))
    }

    header: PlasmaExtras.PlasmoidHeading {
        RowLayout {
            anchors.fill: parent
            Kirigami.Heading {
                objectName: "heading"
                Layout.fillWidth: true
                level: 2
                text: view.heading
                elide: Text.ElideRight
            }
            PC3.ToolButton {
                objectName: "settingsBtn"
                icon.name: "configure"
                display: QQC2.AbstractButton.IconOnly
                text: view.t("settings")
                onClicked: view.applet.openApp("--settings")
                PC3.ToolTip.text: text
                PC3.ToolTip.visible: hovered
            }
        }
    }

    footer: PlasmaExtras.PlasmoidHeading {
        position: PC3.ToolBar.Footer
        visible: view.applet.reachable
        RowLayout {
            id: footerRow
            anchors.fill: parent
            Item { Layout.fillWidth: true }
            PC3.Button {
                objectName: "newBtn"
                icon.name: "list-add"
                text: view.t("newEv")
                readonly property var shown: view.day || view.applet.today // the heading's day
                onClicked: view.applet.openApp("--new" + (shown ? "=" + shown.iso : ""))
            }
            PC3.Button {
                objectName: "openBtn"
                text: view.t("openApp")
                onClicked: view.applet.openApp(view.day ? view.day.iso : "")
            }
        }
    }

    PlasmaExtras.PlaceholderMessage {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.gridUnit * 2
        visible: !view.applet.reachable
        iconName: "org.gahshomar.Gahshomar"
        text: view.t("missing")
        explanation: view.t("missingSub")
    }

    GridLayout {
        anchors.fill: parent
        visible: view.applet.reachable
        columns: view.wide ? 3 : 1
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing

        // The month.
        ColumnLayout {
            Layout.fillWidth: !view.wide
            Layout.preferredWidth: view.wide ? Kirigami.Units.gridUnit * 18 : -1
            Layout.alignment: Qt.AlignTop
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: ["persian", "gregorian"]
                    PC3.Button {
                        required property string modelData
                        objectName: "cal-" + modelData
                        Layout.fillWidth: true
                        checkable: true
                        checked: view.calendar === modelData
                        text: view.t(modelData)
                        onClicked: view.setCalendar(modelData)
                    }
                }
                Item { implicitWidth: Kirigami.Units.smallSpacing }
                PC3.ToolButton {
                    objectName: "todayBtn"
                    text: view.t("today")
                    onClicked: view.goToday()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                PC3.Button {
                    id: monthBtn
                    objectName: "monthBtn"
                    Layout.fillWidth: true
                    text: view.grid ? view.grid.monthName : ""
                    // The name at the start and the arrow at the end, like a combo box.
                    contentItem: RowLayout {
                        PC3.Label {
                            Layout.fillWidth: true
                            text: monthBtn.text
                            font.bold: true
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignLeft
                        }
                        Kirigami.Icon {
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: implicitWidth
                            source: monthPopup.visible ? "arrow-up" : "arrow-down"
                        }
                    }
                    Accessible.name: view.t("month") + " " + text
                    onClicked: monthPopup.visible ? monthPopup.close() : monthPopup.open()

                    QQC2.Popup {
                        id: monthPopup
                        objectName: "monthPopup"
                        y: monthBtn.height
                        x: view.rtl ? monthBtn.width - width : 0
                        padding: Kirigami.Units.smallSpacing
                        margins: Kirigami.Units.smallSpacing
                        // Twelve equal buttons, as wide as the longest name needs.
                        FontMetrics { id: monthFont; font: Kirigami.Theme.defaultFont }
                        readonly property real cellW: {
                            let x = 0
                            for (const n of view.grid ? view.grid.months : []) x = Math.max(x, monthFont.advanceWidth(n))
                            return Math.max(Kirigami.Units.gridUnit * 5, Math.ceil(x) + Kirigami.Units.smallSpacing * 2 + 4)
                        }
                        GridLayout {
                            columns: 3
                            LayoutMirroring.enabled: view.rtl
                            LayoutMirroring.childrenInherit: true
                            columnSpacing: Kirigami.Units.smallSpacing
                            rowSpacing: Kirigami.Units.smallSpacing
                            Repeater {
                                model: view.grid ? view.grid.months : []
                                PC3.ToolButton {
                                    required property string modelData
                                    required property int index
                                    objectName: "month-" + (index + 1)
                                    Layout.preferredWidth: monthPopup.cellW
                                    leftPadding: Kirigami.Units.smallSpacing
                                    rightPadding: Kirigami.Units.smallSpacing
                                    text: modelData
                                    checkable: true
                                    checked: view.month === index + 1
                                    onClicked: { monthPopup.close(); view.show(view.calendar, view.year, index + 1) }
                                }
                            }
                        }
                    }
                }
                PC3.ComboBox {
                    objectName: "yearBox"
                    // a fixed size: sizing to the 121 years' text loops in the Plasma style
                    implicitWidth: Kirigami.Units.gridUnit * 5
                    implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset, Kirigami.Units.gridUnit * 1.6)
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 5
                    Accessible.name: view.t("year")
                    // The years around the shown one; the shown year is the middle entry.
                    model: {
                        const out = []
                        for (let y = view.year - 60; y <= view.year + 60; y++) out.push(view.digits(y))
                        return out
                    }
                    currentIndex: 60
                    onModelChanged: currentIndex = 60
                    onActivated: index => view.show(view.calendar, view.year - 60 + index, view.month)
                }
                PC3.ToolButton {
                    objectName: "prevBtn"
                    icon.name: view.rtl ? "go-next" : "go-previous"
                    display: QQC2.AbstractButton.IconOnly
                    text: view.t("prev")
                    onClicked: view.step(-1)
                }
                PC3.ToolButton {
                    objectName: "nextBtn"
                    icon.name: view.rtl ? "go-previous" : "go-next"
                    display: QQC2.AbstractButton.IconOnly
                    text: view.t("next")
                    onClicked: view.step(1)
                }
            }

            // Weekday headings: the short names, or the narrow ones when those don't fit.
            FontMetrics { id: fm }
            Grid {
                id: cells
                objectName: "monthGrid"
                Layout.fillWidth: true
                columns: 7
                readonly property real cellW: width / 7
                readonly property real cellH: Kirigami.Units.gridUnit * 1.7
                readonly property bool narrowHeads: view.grid ? view.grid.weekdays.some(w => fm.advanceWidth(w) > cellW - 4) : false
                Repeater {
                    model: view.grid ? (cells.narrowHeads ? view.grid.weekdaysNarrow : view.grid.weekdays) : []
                    PC3.Label {
                        required property string modelData
                        width: cells.cellW
                        height: cells.cellH
                        text: modelData
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
                Repeater {
                    model: view.grid ? view.grid.days : []
                    PC3.AbstractButton {
                        id: cell
                        required property var modelData
                        objectName: "day-" + modelData.iso
                        readonly property bool picked: view.day ? view.day.iso === modelData.iso : false
                        width: cells.cellW
                        height: cells.cellH
                        hoverEnabled: true
                        Accessible.name: modelData.label + " " + modelData.other
                        onClicked: view.select(modelData.iso)
                        onDoubleClicked: view.applet.openApp(modelData.iso)
                        background: Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(parent.width, parent.height) - 2
                            height: width
                            radius: width / 2
                            color: cell.modelData.today ? Kirigami.Theme.highlightColor
                                 : cell.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.2) : "transparent"
                            border.width: cell.picked ? 2 : 0
                            border.color: Kirigami.Theme.highlightColor
                        }
                        contentItem: Item {
                            PC3.Label {
                                anchors.centerIn: parent
                                text: cell.modelData.label
                                color: cell.modelData.today ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                                opacity: cell.modelData.inMonth ? 1 : 0.45
                                font.bold: cell.modelData.today
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                spacing: 2
                                Rectangle { visible: cell.modelData.events > 0; width: 4; height: 4; radius: 2; color: "#e66100" }
                                Rectangle { visible: cell.modelData.occasions > 0; width: 4; height: 4; radius: 2; color: "#9141ac" }
                            }
                        }
                    }
                }
            }
        }

        Kirigami.Separator {
            visible: view.wide
            Layout.fillHeight: true
        }

        // What is coming up.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Heading {
                level: 4
                text: view.t("coming")
                visible: view.wide
            }
            PC3.Label {
                visible: view.coming.length === 0
                text: view.t("noUp")
                opacity: 0.7
            }
            ListView {
                id: list
                objectName: "comingList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: Kirigami.Units.gridUnit * 4
                clip: true
                interactive: contentHeight > height
                PC3.ScrollBar.vertical: PC3.ScrollBar {}
                model: view.coming
                // The rows leave room for the scroll bar, which is on the left in Persian.
                delegate: Item {
                    id: slot
                    required property var modelData
                    readonly property real bar: list.PC3.ScrollBar.vertical.visible ? list.PC3.ScrollBar.vertical.width : 0
                    width: ListView.view.width
                    implicitHeight: row.implicitHeight
                    // Only whole rows: one that does not fit yet appears once scrolled into view.
                    opacity: y - list.contentY > -2 && y + height - list.contentY < list.height + 2 ? 1 : 0
                    enabled: opacity > 0
                    PC3.ItemDelegate {
                        id: row
                        readonly property var modelData: slot.modelData
                        anchors.fill: parent
                        anchors.rightMargin: slot.bar // mirrored to the left in Persian
                        onClicked: view.applet.openApp(modelData.iso)
                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing
                            Rectangle {
                                Layout.alignment: Qt.AlignTop
                                Layout.topMargin: Kirigami.Units.smallSpacing
                                width: 3
                                Layout.preferredHeight: titleCol.height - Kirigami.Units.smallSpacing
                                radius: 1
                                color: row.modelData.color
                            }
                            ColumnLayout {
                                id: titleCol
                                Layout.fillWidth: true
                                spacing: 0
                                // names and dates wrap rather than being cut short
                                PC3.Label {
                                    objectName: "upTitle"
                                    Layout.fillWidth: true
                                    text: row.modelData.title
                                    wrapMode: Text.Wrap
                                }
                                PC3.Label {
                                    objectName: "upSub"
                                    Layout.fillWidth: true
                                    text: row.modelData.date + (view.applet.lang === "fa" ? "، " : " · ") + row.modelData.inText
                                    wrapMode: Text.Wrap
                                    opacity: 0.7
                                    font: Kirigami.Theme.smallFont
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
